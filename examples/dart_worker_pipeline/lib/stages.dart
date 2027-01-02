import 'package:dart_worker_pipeline/models.dart';

/// Shared runtime session owned by Wave 0 and released last during shutdown.
abstract interface class WorkerSession {
  String get workerId;
  bool get isOpen;
  Future<void> close();
}

/// Default in-memory [WorkerSession] implementation.
final class ManagedWorkerSession(@override final String workerId)
    implements WorkerSession {
  bool _isOpen = true;

  @override
  bool get isOpen => _isOpen;

  /// Opens a managed session for [config].
  static Future<WorkerSession> open(PipelineConfig config) async =>
      ManagedWorkerSession(config.workerId);

  @override
  Future<void> close() async {
    _isOpen = false;
  }
}

/// Contract for a tagged upstream batch source.
abstract interface class DataSource {
  SourceChannel get channel;
  bool get isClosed;
  Future<List<RawRecord>> readBatch();
  Future<void> close();
}

/// In-memory [DataSource] backed by a fixed record list.
final class InMemoryDataSource(
  @override final SourceChannel channel,
  final WorkerSession session,
  final List<RawRecord> _records,
) implements DataSource {
  bool _isClosed = false;

  @override
  bool get isClosed => _isClosed;

  /// Opens a source bound to [session] for [channel].
  static Future<DataSource> open(
    SourceChannel channel,
    WorkerSession session,
    List<RawRecord> records,
  ) async {
    if (!session.isOpen) {
      throw StateError('WorkerSession ${session.workerId} is not open.');
    }
    return InMemoryDataSource(channel, session, records);
  }

  @override
  Future<List<RawRecord>> readBatch() async {
    if (_isClosed) {
      throw StateError('DataSource ${channel.name} is already closed.');
    }
    if (!session.isOpen) {
      throw StateError('WorkerSession ${session.workerId} is closed.');
    }
    return .unmodifiable(_records);
  }

  @override
  Future<void> close() async {
    _isClosed = true;
  }
}

/// Normalizes [RawRecord] entries according to [PipelineConfig].
final class RecordTransformer(final PipelineConfig config) {
  List<NormalizedRecord> transform(List<RawRecord> records) {
    final output = <NormalizedRecord>[];
    for (final record in records) {
      final trimmed = record.payload.trim();
      if (config.dropEmptyPayloads && trimmed.isEmpty) {
        continue;
      }
      output.add(
        NormalizedRecord(
          source: record.channel.name.toUpperCase(),
          id: record.id,
          payload: trimmed,
          timestampMs: record.timestampMs,
        ),
      );
    }
    return .unmodifiable(output);
  }
}

/// Contract for a buffered output sink flushed during circuit disposal.
abstract interface class BufferedSink {
  List<SourceChannel> get registeredChannels;
  List<NormalizedRecord> get flushedRecords;
  bool get isClosed;
  Future<void> writeAll(List<NormalizedRecord> records);
  Future<void> flushAndClose();
}

/// In-memory [BufferedSink] that buffers records until [flushAndClose] runs.
final class InMemoryBufferedSink(
  final WorkerSession session,
  @override final List<SourceChannel> registeredChannels,
) implements BufferedSink {
  final List<NormalizedRecord> _buffer = [];
  final List<NormalizedRecord> _flushed = [];
  bool _isClosed = false;

  @override
  List<NormalizedRecord> get flushedRecords => .unmodifiable(_flushed);

  @override
  bool get isClosed => _isClosed;

  /// Opens a sink registered for both upstream sources.
  static Future<BufferedSink> open(
    WorkerSession session,
    DataSource events,
    DataSource billing,
  ) async {
    if (!session.isOpen) {
      throw StateError('WorkerSession ${session.workerId} is not open.');
    }
    return InMemoryBufferedSink(
      session,
      .unmodifiable([events.channel, billing.channel]),
    );
  }

  @override
  Future<void> writeAll(List<NormalizedRecord> records) async {
    if (_isClosed) {
      throw StateError('BufferedSink is already closed.');
    }
    if (!session.isOpen) {
      throw StateError('WorkerSession ${session.workerId} is closed.');
    }
    _buffer.addAll(records);
  }

  @override
  Future<void> flushAndClose() async {
    if (_isClosed) return;
    if (!session.isOpen) {
      throw StateError('WorkerSession ${session.workerId} closed before sink.');
    }
    _flushed.addAll(_buffer);
    _buffer.clear();
    _isClosed = true;
  }
}
