import 'package:logging/logging.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/features/household_sync/data/household_api.dart';
import 'package:opennutritracker/features/household_sync/data/sync_source.dart';
import 'package:opennutritracker/features/household_sync/data/sync_state_store.dart';
import 'package:opennutritracker/features/household_sync/domain/row_merge.dart';

/// Many shared rows vanished from this phone at once. More likely a storage
/// accident than a decision, so it is confirmed before the other phones
/// lose them too.
class MassDeletionException implements Exception {
  /// Ids of the rows gone, by kind.
  final Map<String, List<String>> rows;

  const MassDeletionException(this.rows);

  int get count => rows.values.fold(0, (n, ids) => n + ids.length);
}

/// Brings this phone and the household server to the same rows.
///
/// The phone remembers, for each row, the version it last agreed on with
/// the server ([SyncedRow]). What differs from it now was changed here, and
/// is sent along with the revision it was based on. The server refuses it
/// when another phone wrote in between; the phone then receives that other
/// version, merges the two against the one they both come from, and sends
/// the result. Phones can therefore stay offline for as long as they like,
/// and their clocks only break ties.
class HouseholdSyncEngine {
  static const _changesPerRequest = 50;
  static const _maxRequests = 500;

  /// Vanished rows of one kind that ask for a confirmation: this many, and
  /// at least half of them.
  static const _massDeletion = 5;

  final _log = Logger('HouseholdSync');
  final HouseholdApi _api;
  final SyncStateStore _state;
  final Map<String, SyncSource> _sources;
  final PhotoStore? _photos;

  /// Called on a phone joining, for each recipe received. See
  /// `RecipeSyncSource.findTwin`.
  final Future<void> Function(String kind, String id, RowData data)?
  _onFirstReceived;

  /// The agreed rows in this app version's own form, by the object they
  /// were computed from.
  final Expando<RowData> _normalized = Expando();

  HouseholdSyncEngine({
    required HouseholdApi api,
    required SyncStateStore state,
    required List<SyncSource> sources,
    PhotoStore? photos,
    Future<void> Function(String kind, String id, RowData data)?
    onFirstReceived,
  }) : _api = api,
       _state = state,
       _sources = {for (final s in sources) s.kind: s},
       _photos = photos,
       _onFirstReceived = onFirstReceived;

  /// Syncs until both sides agree. Returns the kinds of rows that changed
  /// on this phone. Throws [HouseholdException] or [MassDeletionException];
  /// stopping halfway loses nothing, the next call resumes.
  Future<Set<String>> sync({
    bool allowMassDeletion = false,
    bool lookForChanges = true,
  }) async {
    final received = <String>{};
    await _rereadIfNewKinds();

    for (var request = 0; request < _maxRequests; request++) {
      final progress = _state.progress;
      final changes = progress.caughtUp && lookForChanges
          ? await _nextChanges(allowMassDeletion: allowMassDeletion)
          : const <OutgoingChange>[];
      if (request > 0 && changes.isEmpty && progress.caughtUp) break;

      await _sendPhotos(changes);
      final response = await _signedIn(
        (account) =>
            _api.sync(account, since: progress.cursor, changes: changes),
      );
      if (response.rev < progress.cursor) {
        // The server went back in time: a backup was restored. Everything
        // is compared again, and the latest version of each row wins.
        _log.warning('Server is behind this phone, starting over');
        await _state.forgetEverythingAgreed();
        lookForChanges = true;
        continue;
      }
      await _applyResults(changes, response.results);
      for (final row in response.rows) {
        final outcome = await _receive(row, joining: !progress.caughtUp);
        if (outcome.changedHere) received.add(row.kind);
        if (outcome.toSendBack) lookForChanges = true;
      }
      if (!progress.caughtUp && !response.more) lookForChanges = true;
      await _state.saveProgress(
        progress.copyWith(
          cursor: response.cursor,
          caughtUp: progress.caughtUp || !response.more,
          kinds: _sources.keys.toSet(),
          lastSync: DateTime.now(),
        ),
      );
    }
    return received;
  }

  /// Whether something on this phone hasn't been sent yet.
  Future<bool> hasLocalChanges() async =>
      (await _nextChanges(allowMassDeletion: true, save: false)).isNotEmpty;

  /// Undoes a mass deletion: the rows come back from the server.
  Future<void> restore(MassDeletionException deletion) async {
    for (final MapEntry(key: kind, value: ids) in deletion.rows.entries) {
      await _state.forgetRows(kind, ids);
    }
    await _state.saveProgress(_state.progress.copyWith(cursor: 0));
  }

  /// After an app update that shares more kinds of rows, reads the
  /// household again: the rows of those kinds were skipped until now.
  Future<void> _rereadIfNewKinds() async {
    final progress = _state.progress;
    if (progress.cursor > 0 &&
        !progress.kinds.containsAll(_sources.keys.toSet())) {
      await _state.saveProgress(progress.copyWith(cursor: 0));
    }
  }

  Future<T> _signedIn<T>(Future<T> Function(HouseholdAccount account) call) =>
      withFreshSession(_api, _state, call);

  // --- Sending -------------------------------------------------------------

  Future<List<OutgoingChange>> _nextChanges({
    required bool allowMassDeletion,
    bool save = true,
  }) async {
    final unanswered = <OutgoingChange>[];
    final changes = <OutgoingChange>[];
    final vanished = <String, List<String>>{};

    for (final source in _sources.values) {
      final kind = source.kind;
      final agreed = _state.rows(kind);
      final locals = await source.readAll();

      // A write whose answer never came is sent again as it was. The server
      // recognizes it if it had gone through.
      for (final MapEntry(key: id, value: row) in agreed.entries) {
        final pending = row.pending;
        if (pending == null) continue;
        unanswered.add(
          OutgoingChange(
            kind: kind,
            id: id,
            data: pending.data,
            baseRev: row.rev,
            write: pending.write,
          ),
        );
      }

      void change(String id, SyncedRow? row, RowData? data) {
        if (row?.pending != null) return;
        changes.add(
          OutgoingChange(
            kind: kind,
            id: id,
            data: data,
            baseRev: row?.rev ?? 0,
            write: IdGenerator.getUniqueID(),
          ),
        );
      }

      for (final MapEntry(key: id, value: local) in locals.entries) {
        final row = agreed[id];
        if (row == null) {
          if (local != null) change(id, null, local);
          continue;
        }
        if (row.unreadable) continue;
        final base = _normalizedAgreed(source, row);
        if (sameRow(local, base)) continue;
        if (local != null && _cameBackFromABackup(source, row, local)) {
          if (save) await source.remove(id);
          continue;
        }
        change(id, row, local == null ? null : _outgoing(row, base, local));
      }

      final gone = [
        for (final MapEntry(key: id, value: row) in agreed.entries)
          if (!locals.containsKey(id) && row.data != null && !row.unreadable)
            id,
      ];
      final alive = agreed.values.where((r) => r.data != null).length;
      if (gone.length >= _massDeletion && gone.length * 2 >= alive) {
        vanished[kind] = gone;
      }
      for (final id in gone) {
        change(id, agreed[id], null);
      }
    }

    if (vanished.isNotEmpty && !allowMassDeletion) {
      throw MassDeletionException(vanished);
    }
    if (unanswered.isNotEmpty) {
      return unanswered.take(_changesPerRequest).toList();
    }
    final batch = changes.take(_changesPerRequest).toList();
    if (save) {
      await _state.saveRows({
        for (final c in batch)
          (c.kind, c.id): SyncedRow(
            data: _state.row(c.kind, c.id)?.data,
            rev: c.baseRev,
            pending: PendingWrite(c.write, c.data),
          ),
      });
    }
    return batch;
  }

  /// A row the household deleted, here again in a version older than the
  /// deletion: a backup was imported. Food eaten since must not reappear on
  /// every phone. A recipe may: getting one back is what a backup is for.
  bool _cameBackFromABackup(SyncSource source, SyncedRow row, RowData local) {
    final deletedAt = row.deletedAt;
    if (deletedAt == null || source.policy.editBeatsDelete) return false;
    final savedAt = DateTime.tryParse('${local['updatedAt']}');
    return savedAt == null || !savedAt.isAfter(deletedAt);
  }

  /// The agreed row with this phone's changes on top, so that a field only
  /// a newer app version knows survives an edit made here.
  RowData _outgoing(SyncedRow row, RowData? base, RowData local) => {
    ...?row.data,
    for (final key in local.keys)
      if (base == null || !sameJson(local[key], base[key])) key: local[key],
  };

  RowData? _normalizedAgreed(SyncSource source, SyncedRow row) {
    final data = row.data;
    if (data == null) return null;
    return _normalized[row] ??= source.normalize(data);
  }

  Future<void> _applyResults(
    List<OutgoingChange> sent,
    List<ChangeResult> results,
  ) => _state.saveRows({
    for (final (i, result) in results.indexed)
      (result.kind, result.id): result.accepted
          ? SyncedRow(
              data: sent[i].data,
              rev: result.rev,
              deletedAt: sent[i].data == null ? DateTime.now() : null,
            )
          : SyncedRow(
              data: _state.row(result.kind, result.id)?.data,
              rev: sent[i].baseRev,
            ),
  });

  Future<void> _sendPhotos(List<OutgoingChange> changes) async {
    final photos = _photos;
    if (photos == null) return;
    for (final change in changes) {
      final hash = change.data?['photo'] as String?;
      if (hash == null ||
          hash == _state.row(change.kind, change.id)?.data?['photo']) {
        continue;
      }
      final bytes = await photos.readPhoto(hash);
      if (bytes == null) continue;
      await _signedIn((account) => _api.uploadPhoto(account, hash, bytes));
    }
  }

  // --- Receiving -----------------------------------------------------------

  static const _nothingDone = (changedHere: false, toSendBack: false);

  /// Merges one row of the server into this phone. Tells whether the
  /// phone's own row changed, and whether the result differs from what the
  /// server has.
  Future<({bool changedHere, bool toSendBack})> _receive(
    RemoteRow remote, {
    required bool joining,
  }) async {
    final (:kind, :id, :data, :rev) = remote;
    final source = _sources[kind];
    if (source == null) return _nothingDone;
    final agreed = _state.row(kind, id);
    if (agreed != null && agreed.rev >= rev) return _nothingDone;

    var incoming = data;
    final RowData? theirs;
    try {
      theirs = incoming == null ? null : source.normalize(incoming);
    } catch (e) {
      _log.warning('Skipping a $kind row this version cannot read', e);
      await _state.saveRow(
        kind,
        id,
        SyncedRow(data: incoming, rev: rev, unreadable: true),
      );
      return _nothingDone;
    }
    if (incoming != null && !await _receivePhoto(incoming)) {
      incoming = {...incoming, 'photo': null};
      theirs!['photo'] = null;
    }

    final neverAgreed =
        agreed == null ||
        agreed.unreadable ||
        (agreed.rev == 0 && agreed.data == null);
    if (neverAgreed && joining && theirs != null) {
      await _onFirstReceived?.call(kind, id, theirs);
    }

    // Read last, so an edit made while the photo was loading counts.
    final mine = await source.read(id);
    final merged = neverAgreed
        ? _firstMerge(source, id, mine, theirs)
        : source.policy.merge(_normalizedAgreed(source, agreed), mine, theirs);

    final changed = !sameRow(merged, mine);
    if (changed) {
      merged == null ? await source.remove(id) : await source.write(id, merged);
    }
    await _state.saveRow(
      kind,
      id,
      SyncedRow(
        data: incoming,
        rev: rev,
        deletedAt: incoming == null ? DateTime.now() : null,
      ),
    );
    return (changedHere: changed, toSendBack: !sameRow(merged, theirs));
  }

  RowData? _firstMerge(
    SyncSource source,
    String id,
    RowData? mine,
    RowData? theirs,
  ) {
    if (mine != null) {
      return theirs == null ? null : MergePolicy.newest(mine, theirs);
    }
    if (theirs == null) return null;
    final deletedAt = source.deletedAt(id);
    if (deletedAt == null) return theirs;
    final savedAt = DateTime.tryParse('${theirs['updatedAt']}');
    return savedAt != null && deletedAt.isAfter(savedAt) ? null : theirs;
  }

  /// False when the row names a photo that nobody has any more.
  Future<bool> _receivePhoto(RowData data) async {
    final photos = _photos;
    final hash = data['photo'] as String?;
    if (photos == null || hash == null) return true;
    if (await photos.readPhoto(hash) != null) return true;
    final bytes = await _signedIn(
      (account) => _api.downloadPhoto(account, hash),
    );
    if (bytes == null) return false;
    await photos.savePhoto(hash, bytes);
    return true;
  }
}

/// Runs [call], signing in again once if the session has expired.
Future<T> withFreshSession<T>(
  HouseholdApi api,
  SyncStateStore state,
  Future<T> Function(HouseholdAccount account) call,
) async {
  final account = state.account!;
  try {
    return await call(account);
  } on HouseholdException catch (e) {
    if (!e.isUnauthorized) rethrow;
    final renewed = account.copyWith(token: await api.signIn(account));
    await state.saveAccount(renewed);
    return call(renewed);
  }
}
