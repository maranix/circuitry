import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter_offline_sync/services/local_store.dart';
import 'package:flutter_offline_sync/services/sync_engine.dart';

/// Action singleton that persists a new note to the offline queue.
final class SaveNoteOfflineAction(final SyncEngine _engine)
    implements CircuitAction {
  /// Saves [title] locally with [NoteSyncState.pending].
  NoteRecord call(String title) => _engine.saveNoteOffline(title);
}

/// Action singleton that flushes pending local notes to the remote API.
final class SyncNowAction(final SyncEngine _engine) implements CircuitAction {
  /// Triggers an upload of all pending notes and returns the uploaded count.
  Future<int> call() => _engine.syncPending();
}

/// Action singleton that toggles simulated online/offline connectivity.
final class ToggleOnlineAction(final SyncEngine _engine)
    implements CircuitAction {
  /// Flips the active connectivity status.
  void call() => _engine.toggleOnline();
}
