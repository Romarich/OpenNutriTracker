import 'dart:convert';

import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/features/household_sync/domain/row_merge.dart';

/// This phone's account on the household server.
class HouseholdAccount {
  final Uri server;
  final String login;

  /// Random, made by the phone. Nobody ever types it.
  final String password;
  final String token;
  final String name;

  const HouseholdAccount({
    required this.server,
    required this.login,
    required this.password,
    required this.token,
    required this.name,
  });

  HouseholdAccount copyWith({Uri? server, String? token}) => HouseholdAccount(
    server: server ?? this.server,
    login: login,
    password: password,
    token: token ?? this.token,
    name: name,
  );

  factory HouseholdAccount.fromJson(Map<String, dynamic> json) =>
      HouseholdAccount(
        server: Uri.parse(json['server'] as String),
        login: json['login'] as String,
        password: json['password'] as String,
        token: json['token'] as String,
        name: json['name'] as String,
      );

  Map<String, dynamic> toJson() => {
    'server': '$server',
    'login': login,
    'password': password,
    'token': token,
    'name': name,
  };
}

/// How far this phone has read the household's changes.
class SyncProgress {
  /// Revision up to which every row was received.
  final int cursor;

  /// False until the household has been read once in full. Nothing is sent
  /// before that, so that a phone joining sees what already exists first.
  final bool caughtUp;

  /// The kinds of rows this app version knew when it read them.
  final Set<String> kinds;
  final DateTime? lastSync;

  const SyncProgress({
    this.cursor = 0,
    this.caughtUp = false,
    this.kinds = const {},
    this.lastSync,
  });

  SyncProgress copyWith({
    int? cursor,
    bool? caughtUp,
    Set<String>? kinds,
    DateTime? lastSync,
  }) => SyncProgress(
    cursor: cursor ?? this.cursor,
    caughtUp: caughtUp ?? this.caughtUp,
    kinds: kinds ?? this.kinds,
    lastSync: lastSync ?? this.lastSync,
  );

  factory SyncProgress.fromJson(Map<String, dynamic> json) => SyncProgress(
    cursor: json['cursor'] as int,
    caughtUp: json['caughtUp'] as bool,
    kinds: {...(json['kinds'] as List).cast<String>()},
    lastSync: DateTime.tryParse('${json['lastSync']}'),
  );

  Map<String, dynamic> toJson() => {
    'cursor': cursor,
    'caughtUp': caughtUp,
    'kinds': [...kinds],
    'lastSync': lastSync?.toIso8601String(),
  };
}

/// A write sent to the server whose answer hasn't come back yet.
class PendingWrite {
  final String write;
  final RowData? data;

  const PendingWrite(this.write, this.data);
}

/// The last version of a row this phone and the server agreed on. Comparing
/// it with the phone's row tells what changed here, without the rest of the
/// app having to flag anything.
class SyncedRow {
  /// As the server has it, unknown fields included. Null once deleted.
  final RowData? data;

  /// 0 when the server never had the row.
  final int rev;
  final PendingWrite? pending;

  /// Written by a newer app version in a way this one can't read. Left
  /// alone: it must neither show up nor count as deleted here.
  final bool unreadable;

  /// When this phone learned that the row was deleted, by its own clock.
  final DateTime? deletedAt;

  const SyncedRow({
    required this.data,
    required this.rev,
    this.pending,
    this.unreadable = false,
    this.deletedAt,
  });

  factory SyncedRow.fromJson(Map<String, dynamic> json) {
    final pending = json['pending'] as Map<String, dynamic>?;
    return SyncedRow(
      data: json['data'] as RowData?,
      rev: json['rev'] as int,
      pending: pending == null
          ? null
          : PendingWrite(
              pending['write'] as String,
              pending['data'] as RowData?,
            ),
      unreadable: json['unreadable'] as bool? ?? false,
      deletedAt: DateTime.tryParse('${json['deletedAt']}'),
    );
  }

  Map<String, dynamic> toJson() => {
    'data': data,
    'rev': rev,
    if (pending != null)
      'pending': {'write': pending!.write, 'data': pending!.data},
    if (unreadable) 'unreadable': true,
    if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
  };
}

/// Keeps the account and the sync bookkeeping in one encrypted Hive box of
/// JSON strings, so no Hive type id is needed.
class SyncStateStore {
  static const boxName = 'HouseholdSyncBox';
  static const _accountKey = '@account';
  static const _progressKey = '@progress';

  final Box<String> _box;
  final Map<String, Map<String, SyncedRow>> _rows = {};

  SyncStateStore(this._box) {
    for (final key in _box.keys.cast<String>()) {
      if (key.startsWith('@')) continue;
      final slash = key.indexOf('/');
      _kind(key.substring(0, slash))[key.substring(
        slash + 1,
      )] = SyncedRow.fromJson(
        jsonDecode(_box.get(key)!) as Map<String, dynamic>,
      );
    }
  }

  Map<String, SyncedRow> _kind(String kind) =>
      _rows.putIfAbsent(kind, () => {});

  HouseholdAccount? get account {
    final json = _box.get(_accountKey);
    return json == null
        ? null
        : HouseholdAccount.fromJson(jsonDecode(json) as Map<String, dynamic>);
  }

  Future<void> saveAccount(HouseholdAccount account) =>
      _box.put(_accountKey, jsonEncode(account.toJson()));

  SyncProgress get progress {
    final json = _box.get(_progressKey);
    return json == null
        ? const SyncProgress()
        : SyncProgress.fromJson(jsonDecode(json) as Map<String, dynamic>);
  }

  Future<void> saveProgress(SyncProgress progress) =>
      _box.put(_progressKey, jsonEncode(progress.toJson()));

  Map<String, SyncedRow> rows(String kind) => Map.unmodifiable(_kind(kind));

  SyncedRow? row(String kind, String id) => _kind(kind)[id];

  Future<void> saveRow(String kind, String id, SyncedRow row) {
    _kind(kind)[id] = row;
    return _box.put('$kind/$id', jsonEncode(row.toJson()));
  }

  Future<void> saveRows(Map<(String, String), SyncedRow> rows) {
    rows.forEach((key, row) => _kind(key.$1)[key.$2] = row);
    return _box.putAll({
      for (final MapEntry(key: (kind, id), value: row) in rows.entries)
        '$kind/$id': jsonEncode(row.toJson()),
    });
  }

  /// Forgets what was agreed, for the given rows, so they are read again
  /// from the server as if for the first time.
  Future<void> forgetRows(String kind, Iterable<String> ids) {
    final keys = ids.toList();
    keys.forEach(_kind(kind).remove);
    return _box.deleteAll([for (final id in keys) '$kind/$id']);
  }

  /// Starts over from an empty phone memory, keeping the account.
  Future<void> forgetEverythingAgreed() async {
    _rows.clear();
    await _box.deleteAll([
      for (final key in _box.keys.cast<String>())
        if (key != _accountKey) key,
    ]);
  }

  Future<void> clear() async {
    _rows.clear();
    await _box.clear();
  }
}
