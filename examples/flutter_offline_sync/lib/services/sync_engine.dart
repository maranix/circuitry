import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_offline_sync/services/connectivity.dart';
import 'package:flutter_offline_sync/services/local_store.dart';
import 'package:flutter_offline_sync/services/remote_api.dart';

/// Exclusive UI banner state describing the latest sync activity.
sealed class const SyncBannerState() {
  /// Idle state with [pendingCount] notes awaiting upload.
  const factory idle({required int pendingCount}) = SyncIdle;

  /// Upload is currently in flight for [pendingCount] notes.
  const factory syncing({required int pendingCount}) = SyncInProgress;

  /// Last upload completed and synced [syncedCount] notes.
  const factory synced({required int syncedCount}) = SyncSucceeded;

  /// Device is offline with [pendingCount] notes queued locally.
  const factory offline({required int pendingCount}) = SyncOffline;

  /// Upload attempt failed with [message].
  const factory failed(String message) = SyncFailed;
}

/// No upload is running; [pendingCount] notes remain queued.
final class const SyncIdle({required final int pendingCount})
    extends SyncBannerState;

/// Upload is currently running for [pendingCount] notes.
final class const SyncInProgress({required final int pendingCount})
    extends SyncBannerState;

/// Most recent upload synced [syncedCount] notes.
final class const SyncSucceeded({required final int syncedCount})
    extends SyncBannerState;

/// Offline queue holds [pendingCount] pending notes until reconnect.
final class const SyncOffline({required final int pendingCount})
    extends SyncBannerState;

/// Most recent sync attempt failed with [message].
final class const SyncFailed(final String message) extends SyncBannerState;

/// Wave 2 coordinator bridging local storage, remote sync, and connectivity events.
///
/// Exposes reactive [ValueNotifier]s so the UI listens directly instead of
/// expecting `CircuitBuilder` to rebuild on internal state changes.
final class SyncEngine(
  final ConnectivityMonitor _connectivity,
  final LocalNoteStore _localStore,
  final RemoteSyncApi _remoteApi,
) {
  /// Reactive snapshot of all local field notes.
  final ValueNotifier<List<NoteRecord>> notes = .new(const []);

  /// Reactive status banner describing the current sync state.
  final ValueNotifier<SyncBannerState> banner = .new(
    const .idle(pendingCount: 0),
  );

  StreamSubscription<ConnectivityStatus>? _subscription;
  int _nextId = 1;
  bool _isDisposed = false;

  this {
    notes.value = _localStore.allNotes;
    banner.value = _idleOrOfflineBanner();
    _subscription = _connectivity.status.listen(_onConnectivityChanged);
  }

  /// Whether [dispose] has been invoked on this engine.
  bool get isDisposed => _isDisposed;

  /// Whether the engine still holds an active connectivity subscription.
  bool get hasActiveSubscription => _subscription != null;

  /// Number of notes currently queued with [NoteSyncState.pending].
  int get pendingCount => _localStore.pendingNotes.length;

  /// Saves a note locally in the pending queue without requiring connectivity.
  NoteRecord saveNoteOffline(String title) {
    _ensureActive();
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(
        title,
        'title',
        'Note title must not be empty.',
      );
    }
    final record = NoteRecord(
      id: 'note-${_nextId++}',
      title: trimmed,
      createdAt: DateTime.now(),
    );
    _localStore.save(record);
    notes.value = _localStore.allNotes;
    banner.value = _idleOrOfflineBanner();
    return record;
  }

  /// Flushes pending local notes to [RemoteSyncApi] when connectivity is online.
  Future<int> syncPending() async {
    if (_isDisposed) return 0;
    final pending = _localStore.pendingNotes;
    if (pending.isEmpty) {
      banner.value = const .idle(pendingCount: 0);
      return 0;
    }
    if (_connectivity.current == .offline) {
      banner.value = .offline(pendingCount: pending.length);
      return 0;
    }

    banner.value = .syncing(pendingCount: pending.length);
    try {
      final count = await _remoteApi.pushNotes(pending);
      // Guard against disposal occurring while the upload future was in flight.
      if (_isDisposed) return 0;
      _localStore.markSynced({for (final note in pending) note.id});
      notes.value = _localStore.allNotes;
      banner.value = .synced(syncedCount: count);
      return count;
    } catch (error) {
      if (!_isDisposed) {
        banner.value = .failed('$error');
      }
      return 0;
    }
  }

  /// Toggles network reachability via the Wave 0 [ConnectivityMonitor].
  void toggleOnline() {
    _ensureActive();
    _connectivity.toggle();
  }

  /// Cancels the connectivity subscription and disposes reactive notifiers.
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
    notes.dispose();
    banner.dispose();
  }

  void _onConnectivityChanged(ConnectivityStatus status) {
    if (_isDisposed) return;
    if (status == .online && _localStore.pendingNotes.isNotEmpty) {
      unawaited(syncPending());
    } else {
      banner.value = _idleOrOfflineBanner();
    }
  }

  SyncBannerState _idleOrOfflineBanner() {
    final count = _localStore.pendingNotes.length;
    return _connectivity.current == .offline
        ? .offline(pendingCount: count)
        : .idle(pendingCount: count);
  }

  void _ensureActive() {
    if (_isDisposed) {
      throw StateError('SyncEngine has been disposed.');
    }
  }
}
