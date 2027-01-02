import 'package:flutter_offline_sync/services/connectivity.dart';

/// Persistence state for a locally recorded field note.
enum NoteSyncState { pending, synced }

/// Immutable field note stored locally and queued for upload.
final class const NoteRecord({
  required final String id,
  required final String title,
  required final DateTime createdAt,
  final NoteSyncState syncState = .pending,
}) {
  /// Returns a copy with an updated [syncState].
  NoteRecord copyWith({NoteSyncState? syncState}) => NoteRecord(
    id: id,
    title: title,
    createdAt: createdAt,
    syncState: syncState ?? this.syncState,
  );
}

/// Wave 1 local persistence store initialized asynchronously alongside the API client.
final class LocalNoteStore._(
  final ConnectivityMonitor _connectivity, {

  /// Connectivity status recorded when the store was opened.
  required final ConnectivityStatus openedWhile,
}) {
  /// Opens the local note store after Wave 0 connectivity is available.
  static Future<LocalNoteStore> open(
    ConnectivityMonitor connectivity, {
    Duration latency = const Duration(milliseconds: 120),
  }) async {
    if (latency > .zero) {
      await Future<void>.delayed(latency);
    }
    return LocalNoteStore._(connectivity, openedWhile: connectivity.current);
  }

  final List<NoteRecord> _notes = [];
  bool _isOpen = true;

  /// Whether this store is still open for reads and writes.
  bool get isOpen => _isOpen;

  /// Latest connectivity reported by the Wave 0 monitor.
  ConnectivityStatus get currentConnectivity => _connectivity.current;

  /// Unmodifiable snapshot of all stored notes.
  List<NoteRecord> get allNotes => .unmodifiable(_notes);

  /// Unmodifiable snapshot of notes still waiting to upload.
  List<NoteRecord> get pendingNotes => .unmodifiable([
    for (final note in _notes)
      if (note.syncState == .pending) note,
  ]);

  /// Inserts or replaces [note] in local storage.
  void save(NoteRecord note) {
    _ensureOpen();
    final index = _notes.indexWhere((existing) => existing.id == note.id);
    if (index >= 0) {
      _notes[index] = note;
    } else {
      _notes.add(note);
    }
  }

  /// Marks every note whose id is in [ids] as [NoteSyncState.synced].
  void markSynced(Set<String> ids) {
    _ensureOpen();
    for (var i = 0; i < _notes.length; i++) {
      final note = _notes[i];
      if (ids.contains(note.id) && note.syncState != .synced) {
        _notes[i] = note.copyWith(syncState: .synced);
      }
    }
  }

  /// Idempotently closes the store.
  Future<void> close() async {
    _isOpen = false;
  }

  void _ensureOpen() {
    if (!_isOpen) {
      throw StateError('LocalNoteStore is closed.');
    }
  }
}
