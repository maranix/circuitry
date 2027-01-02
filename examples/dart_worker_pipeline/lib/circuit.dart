import 'package:circuitry/circuitry.dart';
import 'package:dart_worker_pipeline/actions.dart';
import 'package:dart_worker_pipeline/models.dart';
import 'package:dart_worker_pipeline/stages.dart';

typedef SessionFactory = Future<WorkerSession> Function(PipelineConfig config);
typedef SourceFactory = Future<DataSource> Function(WorkerSession session);
typedef SinkFactory = Future<BufferedSink> Function(
  WorkerSession session,
  DataSource events,
  DataSource billing,
);

/// Sample event records used by the runnable pipeline demo.
const List<RawRecord> defaultEventRecords = [
  RawRecord(
    channel: .events,
    id: 'evt-1',
    payload: '  user.signed_up  ',
    timestampMs: 1_000,
  ),
  RawRecord(channel: .events, id: 'evt-2', payload: '   ', timestampMs: 1_010),
  RawRecord(
    channel: .events,
    id: 'evt-3',
    payload: 'order.placed',
    timestampMs: 1_020,
  ),
];

/// Sample billing records used by the runnable pipeline demo.
const List<RawRecord> defaultBillingRecords = [
  RawRecord(
    channel: .billing,
    id: 'bil-1',
    payload: 'invoice.paid:4900',
    timestampMs: 1_005,
  ),
  RawRecord(
    channel: .billing,
    id: 'bil-2',
    payload: '  payout.settled:3200 ',
    timestampMs: 1_030,
  ),
];

/// Builds the ETL worker DAG with optional seam overrides for testing.
///
/// Wave layout:
/// - Wave 0: `PipelineConfig`
/// - Wave 1: `WorkerSession`, `RecordTransformer`
/// - Wave 2: `DataSource#events`, `DataSource#billing` (parallel)
/// - Wave 3: `BufferedSink` (flushes before Wave 2 sources close)
/// - Wave 4: `ProcessBatchAction`
List<CircuitWire> buildPipelineWires({
  PipelineConfig config = const PipelineConfig(),
  SessionFactory? sessionFactory,
  SourceFactory? eventsSourceFactory,
  SourceFactory? billingSourceFactory,
  SinkFactory? sinkFactory,
}) {
  final openSession = sessionFactory ?? ManagedWorkerSession.open;
  final openSink = sinkFactory ?? InMemoryBufferedSink.open;

  return [
    Wire(() => config),
    AsyncWire.takes<PipelineConfig>().to(
      openSession,
      onDispose: (session) => session.close(),
    ),
    AsyncWire.takes<WorkerSession>().to<DataSource>(
      eventsSourceFactory ??
          (session) =>
              InMemoryDataSource.open(.events, session, defaultEventRecords),
      tag: SourceChannel.events,
      onDispose: (source) => source.close(),
    ),
    AsyncWire.takes<WorkerSession>().to<DataSource>(
      billingSourceFactory ??
          (session) =>
              InMemoryDataSource.open(.billing, session, defaultBillingRecords),
      tag: SourceChannel.billing,
      onDispose: (source) => source.close(),
    ),
    Wire.takes<PipelineConfig>().to(RecordTransformer.new),
    AsyncWire.takes<WorkerSession>()
        .takesTagged<DataSource, SourceChannel>(.events)
        .takesTagged<DataSource, SourceChannel>(.billing)
        .to(
          (deps) => openSink(deps.$1.$1, deps.$1.$2, deps.$2),
          onDispose: (sink) => sink.flushAndClose(),
        ),
    TriggerWire.takesTagged<DataSource, SourceChannel>(.events)
        .takesTagged<DataSource, SourceChannel>(.billing)
        .takes<RecordTransformer>()
        .takes<BufferedSink>()
        .to(
          (deps) => ProcessBatchAction(
            events: deps.$1.$1.$1,
            billing: deps.$1.$1.$2,
            transformer: deps.$1.$2,
            sink: deps.$2,
          ),
        ),
  ];
}
