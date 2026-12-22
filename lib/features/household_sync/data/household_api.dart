import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:opennutritracker/core/utils/plaintext_destination_guard.dart';
import 'package:opennutritracker/features/household_sync/data/sync_state_store.dart';
import 'package:opennutritracker/features/household_sync/domain/household_invite.dart';
import 'package:opennutritracker/features/household_sync/domain/row_merge.dart';

enum HouseholdFailure {
  /// The server can't be reached: away from home, Pi switched off.
  offline,

  /// Plain http to a public address.
  insecureAddress,

  /// The code is wrong, expired or already used.
  invalidInvite,

  /// This phone's account was removed from the household.
  revoked,

  /// Something answers at this address, but not a household server.
  notAHousehold,

  /// The server refused or failed.
  server,
}

class HouseholdException implements Exception {
  final HouseholdFailure failure;
  final String? detail;

  const HouseholdException(this.failure, [this.detail]);

  @override
  String toString() =>
      'HouseholdException(${failure.name}${detail == null ? '' : ', $detail'})';
}

class OutgoingChange {
  final String kind;
  final String id;
  final RowData? data;
  final int baseRev;

  /// Names this attempt, so that sending it twice applies it once.
  final String write;

  const OutgoingChange({
    required this.kind,
    required this.id,
    required this.data,
    required this.baseRev,
    required this.write,
  });

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'id': id,
    if (data == null) 'deleted': true else 'data': jsonEncode(data),
    'baseRev': baseRev,
    'write': write,
  };
}

typedef ChangeResult = ({String kind, String id, bool accepted, int rev});
typedef RemoteRow = ({String kind, String id, RowData? data, int rev});
typedef HouseholdMember = ({String id, String name, bool isMe});

class SyncResponse {
  final List<ChangeResult> results;
  final List<RemoteRow> rows;
  final int cursor;
  final int rev;
  final bool more;

  const SyncResponse({
    required this.results,
    required this.rows,
    required this.cursor,
    required this.rev,
    required this.more,
  });

  factory SyncResponse.fromJson(Map<String, dynamic> json) => SyncResponse(
    results: [
      for (final r in json['results'] as List)
        (
          kind: r['kind'] as String,
          id: r['id'] as String,
          accepted: r['accepted'] as bool,
          rev: (r['rev'] as num?)?.toInt() ?? 0,
        ),
    ],
    rows: [
      for (final r in json['rows'] as List)
        (
          kind: r['kind'] as String,
          id: r['id'] as String,
          data: r['data'] == null
              ? null
              : jsonDecode(r['data'] as String) as RowData,
          rev: (r['rev'] as num).toInt(),
        ),
    ],
    cursor: (json['cursor'] as num).toInt(),
    rev: (json['rev'] as num).toInt(),
    more: json['more'] as bool,
  );
}

/// Talks to the household server (`household_server/`, a PocketBase with a
/// few routes of its own).
class HouseholdApi {
  final http.Client _client;
  final Duration timeout;

  HouseholdApi({
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  }) : _client = client ?? _defaultClient();

  /// Plain http stays on the home network; a public address needs https.
  static http.Client _defaultClient() => GuardedPlaintextClient(
    IOClient(HttpClient()..connectionTimeout = const Duration(seconds: 6)),
  );

  /// Opens an account on the server [invite] points at.
  Future<HouseholdAccount> join(
    HouseholdInvite invite, {
    required String name,
    required String password,
  }) async {
    await checkServer(invite.server);
    final json = await _json(
      'POST',
      invite.server,
      '/api/household/join',
      body: {'code': invite.code, 'name': name, 'password': password},
    );
    return HouseholdAccount(
      server: invite.server,
      login: json['login'] as String,
      password: password,
      token: json['token'] as String,
      name: name,
    );
  }

  /// Throws unless a household server answers at [server].
  Future<void> checkServer(Uri server) async {
    final Map<String, dynamic> info;
    try {
      info = await _json('GET', server, '/api/household/info');
    } on HouseholdException catch (e) {
      if (e.failure != HouseholdFailure.server) rethrow;
      throw const HouseholdException(HouseholdFailure.notAHousehold);
    }
    if (info['app'] != 'ont-household') {
      throw const HouseholdException(HouseholdFailure.notAHousehold);
    }
  }

  /// A fresh token for [account]. The phone kept its password, so an
  /// expired session never asks the user anything.
  Future<String> signIn(HouseholdAccount account) async {
    try {
      final json = await _json(
        'POST',
        account.server,
        '/api/collections/users/auth-with-password',
        body: {'identity': account.login, 'password': account.password},
      );
      return json['token'] as String;
    } on _StatusException catch (e) {
      if (e.status == 400) {
        throw const HouseholdException(HouseholdFailure.revoked);
      }
      rethrow;
    }
  }

  Future<SyncResponse> sync(
    HouseholdAccount account, {
    required int since,
    required List<OutgoingChange> changes,
  }) async => SyncResponse.fromJson(
    await _json(
      'POST',
      account.server,
      '/api/household/sync',
      token: account.token,
      body: {
        'since': since,
        'changes': [for (final c in changes) c.toJson()],
      },
    ),
  );

  Future<HouseholdInvite> createInvite(HouseholdAccount account) async {
    final json = await _json(
      'POST',
      account.server,
      '/api/household/invites',
      token: account.token,
    );
    return HouseholdInvite(
      server: account.server,
      code: json['code'] as String,
    );
  }

  Future<List<HouseholdMember>> members(HouseholdAccount account) async {
    final json = await _json(
      'GET',
      account.server,
      '/api/household/members',
      token: account.token,
    );
    return [
      for (final m in json['members'] as List)
        (
          id: m['id'] as String,
          name: m['name'] as String,
          isMe: m['me'] as bool,
        ),
    ];
  }

  Future<void> removeMember(HouseholdAccount account, String id) => _send(
    'DELETE',
    account.server,
    '/api/household/members/${Uri.encodeComponent(id)}',
    token: account.token,
  );

  Future<void> uploadPhoto(
    HouseholdAccount account,
    String hash,
    Uint8List bytes,
  ) => _send(
    'PUT',
    account.server,
    '/api/household/photos/$hash',
    token: account.token,
    bytes: bytes,
  );

  /// Null when the server doesn't have it.
  Future<Uint8List?> downloadPhoto(
    HouseholdAccount account,
    String hash,
  ) async {
    try {
      final response = await _send(
        'GET',
        account.server,
        '/api/household/photos/$hash',
        token: account.token,
      );
      return response.bodyBytes;
    } on _StatusException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  void close() => _client.close();

  Future<Map<String, dynamic>> _json(
    String method,
    Uri server,
    String path, {
    String? token,
    Map<String, dynamic>? body,
  }) async {
    final response = await _send(
      method,
      server,
      path,
      token: token,
      body: body,
    );
    try {
      return jsonDecode(utf8.decode(response.bodyBytes))
          as Map<String, dynamic>;
    } catch (_) {
      throw const HouseholdException(HouseholdFailure.notAHousehold);
    }
  }

  Future<http.Response> _send(
    String method,
    Uri server,
    String path, {
    String? token,
    Map<String, dynamic>? body,
    Uint8List? bytes,
  }) async {
    final request = http.Request(method, server.resolve(path));
    if (token != null) request.headers['Authorization'] = token;
    if (bytes != null) {
      request.headers['Content-Type'] = 'application/octet-stream';
      request.bodyBytes = bytes;
    } else if (method == 'POST') {
      request.headers['Content-Type'] = 'application/json';
      request.bodyBytes = utf8.encode(jsonEncode(body ?? const {}));
    }

    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
    } on InsecureDestinationException {
      throw const HouseholdException(HouseholdFailure.insecureAddress);
    } on IOException catch (e) {
      throw HouseholdException(HouseholdFailure.offline, '$e');
    } on http.ClientException catch (e) {
      throw HouseholdException(HouseholdFailure.offline, e.message);
    } on TimeoutException {
      throw const HouseholdException(HouseholdFailure.offline, 'timeout');
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }
    if (response.body.toLowerCase().contains('invite_invalid')) {
      throw const HouseholdException(HouseholdFailure.invalidInvite);
    }
    throw _StatusException(response.statusCode);
  }
}

class _StatusException extends HouseholdException {
  final int status;

  _StatusException(this.status) : super(HouseholdFailure.server, '$status');
}

extension HouseholdFailureStatus on HouseholdException {
  /// The session expired, or the account is gone: signing in tells which.
  bool get isUnauthorized {
    final self = this;
    return self is _StatusException && self.status == 401;
  }
}
