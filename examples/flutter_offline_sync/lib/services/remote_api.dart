import 'package:flutter_offline_sync/services/connectivity.dart';
import 'package:flutter_offline_sync/services/local_store.dart';

/// Wave 1 remote sync client initialized concurrently with [LocalNoteStore].
final class RemoteSyncApi._(final ConnectivityMonitor _connectivity) {
  /// Establishes the remote sync client after Wave 0 connectivity is ready.
  static Future<RemoteSyncApi> connect(
    ConnectivityMonitor connectivity, {
    Duration latency = const Duration(milliseconds: 150),
  }) async {
    if (latency > .zero) {
      await Future<void>.delayed(latency);
    }
    return RemoteSyncApi._(connectivity);
  }

  final List<NoteRecord> _uploaded = [];
  bool _isConnected = true;

  /// Whether this API client is still active.
  bool get isConnected => _isConnected;

  /// Unmodifiable snapshot of notes uploaded to the server.
  List<NoteRecord> get uploadedNotes => .unmodifiable(_uploaded);

  /// Uploads [notes] when online and connected, deduplicating by note id.
  Future<int> pushNotes(List<NoteRecord> notes) async {
    if (!_isConnected) {
      throw StateError('RemoteSyncApi is closed.');
    }
    if (_connectivity.current == .offline) {
      throw StateError('Cannot sync while offline.');
    }
    var uploadedCount = 0;
    for (final note in notes) {
      final exists = _uploaded.any((existing) => existing.id == note.id);
      if (!exists) {
        _uploaded.add(note.copyWith(syncState: .synced));
        uploadedCount++;
      }
    }
    return uploadedCount;
  }

  /// Idempotently closes the API client.
  Future<void> close() async {
    _isConnected = false;
  }
}
