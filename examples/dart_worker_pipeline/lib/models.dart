/// Identifies an upstream ingestion channel in the worker pipeline.
enum SourceChannel { events, billing }

/// Static configuration for a batch worker execution.
final class const PipelineConfig({
  final String workerId = 'etl-worker-1',
  final String outputTarget = 'warehouse.events',
  final bool dropEmptyPayloads = true,
});

/// An untransformed record fetched from a [SourceChannel].
final class const RawRecord({
  required final SourceChannel channel,
  required final String id,
  required final String payload,
  required final int timestampMs,
});

/// A cleaned record ready to be buffered and flushed to a sink.
final class const NormalizedRecord({
  required final String source,
  required final String id,
  required final String payload,
  required final int timestampMs,
});

/// Summary returned after processing a single ETL batch.
final class const BatchReport({
  required final int eventsRead,
  required final int billingRead,
  required final int recordsWritten,
  required final int recordsDropped,
  required final List<NormalizedRecord> records,
});
