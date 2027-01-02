import 'package:circuitry/circuitry.dart';
import 'package:dart_worker_pipeline/models.dart';
import 'package:dart_worker_pipeline/stages.dart';

/// Reads both tagged sources concurrently, normalizes records, and writes to the sink.
final class ProcessBatchAction({
  required final DataSource events,
  required final DataSource billing,
  required final RecordTransformer transformer,
  required final BufferedSink sink,
}) implements CircuitAction {
  Future<BatchReport> call() async {
    final [eventRecords, billingRecords] = await Future.wait([
      events.readBatch(),
      billing.readBatch(),
    ]);
    final combined = [...eventRecords, ...billingRecords];
    final normalized = transformer.transform(combined);
    await sink.writeAll(normalized);
    return BatchReport(
      eventsRead: eventRecords.length,
      billingRead: billingRecords.length,
      recordsWritten: normalized.length,
      recordsDropped: combined.length - normalized.length,
      records: normalized,
    );
  }
}
