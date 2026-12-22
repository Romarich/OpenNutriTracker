import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/features/household_sync/data/household_api.dart';
import 'package:opennutritracker/features/household_sync/data/sync_source.dart';
import 'package:opennutritracker/features/household_sync/data/sync_state_store.dart';
import 'package:opennutritracker/features/household_sync/domain/household_invite.dart';
import 'package:opennutritracker/features/household_sync/domain/household_sync_engine.dart';

/// Decides when to sync, and tells the screens how it went.
///
/// While the app is in the foreground: shortly after each change made here,
/// and every [pollEvery] to pick up the other phone's. Nothing runs in the
/// background, coming back to the app syncs at once.
class HouseholdSyncController extends ChangeNotifier {
  static const pollEvery = Duration(seconds: 15);
  static const _afterChange = Duration(milliseconds: 1500);
  static const _longestWait = Duration(minutes: 5);

  final _log = Logger('HouseholdSyncController');
  final HouseholdApi _api;
  final SyncStateStore _state;
  final HouseholdSyncEngine _engine;
  final void Function(Set<String> kinds)? _onReceived;

  final List<StreamSubscription<void>> _subs = [];
  Timer? _timer;
  Future<void>? _running;
  bool _foreground = true;
  bool _changedHere = true;
  bool _disposed = false;
  bool _paused = false;
  int _failures = 0;

  HouseholdSyncController({
    required HouseholdApi api,
    required SyncStateStore state,
    required HouseholdSyncEngine engine,
    required List<SyncSource> sources,

    /// Called with the kinds of rows another phone changed.
    void Function(Set<String> kinds)? onReceived,
  }) : _api = api,
       _state = state,
       _engine = engine,
       _onReceived = onReceived {
    for (final source in sources) {
      _subs.add(source.watch().listen((_) => _onLocalWrite()));
    }
  }

  HouseholdAccount? get account => _state.account;
  bool get isConnected => account != null;
  bool get isSyncing => _running != null;
  DateTime? get lastSync => _state.progress.lastSync;

  /// Why the last sync failed, null when it went well.
  HouseholdException? get failure => _failure;
  HouseholdException? _failure;

  /// Set when the user must confirm that many rows are really gone.
  MassDeletionException? get massDeletion => _massDeletion;
  MassDeletionException? _massDeletion;

  void start() {
    if (isConnected) unawaited(syncNow());
  }

  void setForeground(bool foreground) {
    if (_foreground == foreground) return;
    _foreground = foreground;
    _timer?.cancel();
    // On the way out too: a change made a second ago should leave now, not
    // when the app is opened again.
    if (isConnected && (foreground || _changedHere)) unawaited(syncNow());
  }

  void _onLocalWrite() {
    _changedHere = true;
    if (isConnected && !_paused && _running == null && _failures == 0) {
      _schedule(_afterChange);
    }
  }

  void _schedule(Duration wait) {
    _timer?.cancel();
    if (_disposed || !_foreground || !isConnected) return;
    _timer = Timer(wait, () => unawaited(syncNow()));
  }

  /// Never throws: the outcome is in [failure] and [massDeletion].
  Future<void> syncNow() async {
    if (!_paused) await (_running ?? _run());
  }

  /// Runs [action] with no sync in the middle of it, then syncs what it
  /// changed.
  Future<T> whilePaused<T>(Future<T> Function() action) async {
    _paused = true;
    _timer?.cancel();
    try {
      await _running;
      return await action();
    } finally {
      _paused = false;
      _changedHere = true;
      if (isConnected) unawaited(syncNow());
    }
  }

  Future<void> _run({bool allowMassDeletion = false}) {
    final run = _running = _sync(allowMassDeletion: allowMassDeletion)
        .whenComplete(() {
          _running = null;
          _notify();
        });
    _notify();
    return run;
  }

  Future<void> _sync({bool allowMassDeletion = false}) async {
    if (!isConnected) return;
    _timer?.cancel();
    final lookForChanges = _changedHere;
    _changedHere = false;
    try {
      final received = await _engine.sync(
        allowMassDeletion: allowMassDeletion,
        lookForChanges: lookForChanges,
      );
      _failure = null;
      _massDeletion = null;
      _failures = 0;
      if (received.isNotEmpty) _onReceived?.call(received);
      _schedule(_changedHere ? _afterChange : pollEvery);
    } on MassDeletionException catch (e) {
      _changedHere = true;
      _massDeletion = e;
      _failure = null;
      // Waits for the user.
    } catch (e, stackTrace) {
      _changedHere = true;
      _failure = e is HouseholdException
          ? e
          : HouseholdException(HouseholdFailure.server, '$e');
      if (_failure!.failure != HouseholdFailure.offline) {
        _log.warning('Household sync failed', e, stackTrace);
      }
      if (_failure!.failure != HouseholdFailure.revoked) {
        final wait = pollEvery * pow(2, min(_failures, 10)).toInt();
        _failures++;
        _schedule(wait < _longestWait ? wait : _longestWait);
      }
    }
  }

  /// Creates this phone's account with [invite] and does the first sync.
  Future<void> join(HouseholdInvite invite, String name) async {
    final account = await _api.join(
      invite,
      name: name,
      password: _randomPassword(),
    );
    await _state.clear();
    await _state.saveAccount(account);
    _failure = null;
    _failures = 0;
    _changedHere = true;
    await syncNow();
  }

  Future<HouseholdInvite> invite() =>
      withFreshSession(_api, _state, _api.createInvite);

  Future<List<HouseholdMember>> members() =>
      withFreshSession(_api, _state, _api.members);

  Future<void> removeMember(String id) => withFreshSession(
    _api,
    _state,
    (account) => _api.removeMember(account, id),
  );

  /// The same server at another address, e.g. to reach it from outside.
  Future<void> changeServer(Uri server) async {
    await _api.checkServer(server);
    final moved = account!.copyWith(server: server);
    // The other server must know this account, or it is another household.
    final token = await _api.signIn(moved);
    await _running;
    await _state.saveAccount(moved.copyWith(token: token));
    await syncNow();
  }

  /// Stops sharing. Everything stays on this phone.
  Future<void> leave() async {
    _timer?.cancel();
    await _running;
    try {
      final me = (await members()).firstWhere((m) => m.isMe);
      await removeMember(me.id);
    } on HouseholdException catch (e) {
      // Out of reach: the other phone can still remove this account.
      _log.info('Left without telling the server: $e');
    }
    await _state.clear();
    _failure = null;
    _massDeletion = null;
    _notify();
  }

  Future<void> confirmMassDeletion() async {
    await _running;
    _massDeletion = null;
    await _run(allowMassDeletion: true);
  }

  Future<void> undoMassDeletion() async {
    final deletion = _massDeletion;
    if (deletion == null) return;
    await _running;
    await _engine.restore(deletion);
    _massDeletion = null;
    await syncNow();
  }

  static String _randomPassword() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random.secure();
    return [
      for (var i = 0; i < 40; i++) chars[random.nextInt(chars.length)],
    ].join();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    _api.close();
    super.dispose();
  }
}
