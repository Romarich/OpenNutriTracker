import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:opennutritracker/features/household_sync/domain/household_invite.dart';

/// A household server for one test run.
abstract class TestServer {
  http.Client newClient();

  /// An invitation that opens a new household.
  Future<HouseholdInvite> firstInvite();

  Future<void> stop();
}

/// The real server: `HOUSEHOLD_SERVER_BIN` is the path of a PocketBase
/// binary, run with `household_server/`.
class RealServer implements TestServer {
  static final binary = Platform.environment['HOUSEHOLD_SERVER_BIN'];

  final Process _process;
  final Directory _data;
  final Uri _url;

  RealServer._(this._process, this._data, this._url);

  static List<String> _args(Directory data) => [
    '--dir=${data.path}/pb_data',
    '--hooksDir=household_server/pb_hooks',
    '--migrationsDir=household_server/pb_migrations',
    '--dev=false',
  ];

  static Future<RealServer> start() async {
    final data = await Directory.systemTemp.createTemp('household');
    final socket = await ServerSocket.bind('127.0.0.1', 0);
    final port = socket.port;
    await socket.close();
    final process = await Process.start(binary!, [
      'serve',
      '--http=127.0.0.1:$port',
      ..._args(data),
    ]);
    process.stdout.drain<void>();
    process.stderr.drain<void>();
    final url = Uri.parse('http://127.0.0.1:$port');
    for (var i = 0; ; i++) {
      try {
        await http.get(url.resolve('/api/household/info'));
        break;
      } catch (_) {
        if (i > 100) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    return RealServer._(process, data, url);
  }

  @override
  http.Client newClient() => http.Client();

  @override
  Future<HouseholdInvite> firstInvite() async {
    final result = await Process.run(binary!, [
      'first-invite',
      ..._args(_data),
    ]);
    final code = RegExp(
      r'[A-Z2-9]{10}',
    ).firstMatch('${result.stdout}${result.stderr}')![0]!;
    return HouseholdInvite(server: _url, code: code);
  }

  @override
  Future<void> stop() async {
    _process.kill();
    await _process.exitCode;
    await _data.delete(recursive: true);
  }
}

/// The same protocol in memory, for runs without a PocketBase binary (CI).
class FakeServer implements TestServer {
  final _invites = <String, _Household?>{};
  final _users = <String, _User>{};
  var _count = 0;

  @override
  http.Client newClient() => MockClient(_handle);

  @override
  Future<HouseholdInvite> firstInvite() async => _invite(null);

  HouseholdInvite _invite(_Household? household) {
    final code = 'CODE${_count++}';
    _invites[code] = household;
    return HouseholdInvite(server: Uri.parse('http://127.0.0.1'), code: code);
  }

  @override
  Future<void> stop() async {}

  Future<http.Response> _handle(http.Request request) async {
    http.Response json(Object body, [int status = 200]) =>
        http.Response.bytes(utf8.encode(jsonEncode(body)), status);
    final path = request.url.path.replaceFirst('/api/household/', '');
    Map<String, dynamic> body() =>
        jsonDecode(request.body) as Map<String, dynamic>;

    if (path == 'info') return json({'app': 'ont-household', 'version': 1});
    if (path == 'join') {
      final code = body()['code'] as String;
      if (!_invites.containsKey(code)) {
        return json({'message': 'Invite_invalid.'}, 400);
      }
      final token = 'user${_count++}';
      _users[token] = _User(
        body()['name'] as String,
        _invites.remove(code) ?? _Household(),
      );
      return json({'token': token, 'login': token});
    }
    if (path.endsWith('auth-with-password')) {
      final login = body()['identity'];
      return _users.containsKey(login) ? json({'token': login}) : json({}, 400);
    }

    final user = _users[request.headers['Authorization']];
    if (user == null) return json({}, 401);
    final household = user.household;
    if (path == 'sync') return json(household.sync(body()));
    if (path == 'invites') return json({'code': _invite(household).code});
    if (path == 'members') {
      return json({
        'members': [
          for (final MapEntry(:key, :value) in _users.entries)
            if (value.household == household)
              {'id': key, 'name': value.name, 'me': value == user},
        ],
      });
    }
    final last = path.split('/').last;
    if (path.startsWith('members/')) {
      _users.remove(last);
      return json({});
    }
    if (request.method == 'PUT') {
      household.photos[last] = request.bodyBytes;
      return json({});
    }
    final photo = household.photos[last];
    return photo == null ? json({}, 404) : http.Response.bytes(photo, 200);
  }
}

class _User {
  final String name;
  final _Household household;

  _User(this.name, this.household);
}

class _Household {
  final photos = <String, List<int>>{};
  final _rows = <String, Map<String, dynamic>>{};
  final _writes = <String, List<String>>{};
  var _rev = 0;

  Map<String, dynamic> sync(Map<String, dynamic> body) {
    final results = [
      for (final change in (body['changes'] as List).cast<Map>())
        {
          'kind': change['kind'],
          'id': change['id'],
          ..._apply('${change['kind']}/${change['id']}', change),
        },
    ];
    final since = body['since'] as int;
    final rows = _rows.values.where((r) => (r['rev'] as int) > since).toList()
      ..sort((a, b) => (a['rev'] as int).compareTo(b['rev'] as int));
    final more = rows.length > 200;
    final page = rows.take(200).toList();
    return {
      'results': results,
      'rows': page,
      'cursor': more ? page.last['rev'] : _rev,
      'rev': _rev,
      'more': more,
    };
  }

  Map<String, dynamic> _apply(String key, Map change) {
    final row = _rows[key];
    final writes = _writes.putIfAbsent(key, () => []);
    if (writes.contains(change['write'])) {
      final last = writes.last == change['write'];
      return {'accepted': true, 'rev': last ? row!['rev'] : 0};
    }
    if ((row?['rev'] ?? 0) != change['baseRev']) return {'accepted': false};
    writes.add(change['write'] as String);
    _rows[key] = {
      'kind': change['kind'],
      'id': change['id'],
      'data': change['deleted'] == true ? null : change['data'],
      'rev': ++_rev,
    };
    return {'accepted': true, 'rev': _rev};
  }
}
