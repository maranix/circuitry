# dart_worker_pipeline

Concurrent ETL worker pipeline built with `circuitry` showing parallel topological wave startup, tagged async sources, structured failure rollback, and disposal error aggregation.

## DAG Shape

- **Wave 0**: `PipelineConfig` (sync), `WorkerSession` (async, `onDispose: close`)
- **Wave 1**: `DataSource#events` and `DataSource#billing` (parallel async, `onDispose: close`), `RecordTransformer` (sync)
- **Wave 2**: `BufferedSink` (async, depends on session + both sources, `onDispose: flushAndClose`)
- **Wave 3**: `ProcessBatchAction` (`TriggerWire` action reading both sources, transforming, and writing to the sink)

Because `BufferedSink` depends on both `DataSource`s and `WorkerSession`, reverse-wave disposal always flushes and closes the sink before closing sources, and closes sources before closing the session.

## Run

```bash
cd examples/dart_worker_pipeline
dart run bin/pipeline.dart
dart test
```
