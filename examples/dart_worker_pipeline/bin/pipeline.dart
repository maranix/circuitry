import 'dart:io';

import 'package:circuitry/circuitry.dart';
import 'package:dart_worker_pipeline/actions.dart';
import 'package:dart_worker_pipeline/circuit.dart';
import 'package:dart_worker_pipeline/models.dart';
import 'package:dart_worker_pipeline/stages.dart';

Future<void> main() async {
  assert(() {
    CircuitRegistry.instance.registerVmServiceExtensions();
    return true;
  }());

  final circuit = await Circuit.build(
    buildPipelineWires(),
    debugTag: 'worker_pipeline',
  );

  final sink = circuit.get<BufferedSink>();
  try {
    final processBatch = circuit.get<ProcessBatchAction>();
    final report = await processBatch();
    stdout.writeln(
      'Batch complete: events=${report.eventsRead}, '
      'billing=${report.billingRead}, '
      'written=${report.recordsWritten}, '
      'dropped=${report.recordsDropped}',
    );

    final inspection = circuit.inspect();
    stdout.writeln('\nTopological order:');
    for (final key in inspection.topologicalOrder) {
      stdout.writeln('  - ${key.format()}');
    }

    final eventDependents = inspection.dependentsOf((
      DataSource,
      SourceChannel.events,
    ), transitive: true);
    stdout.writeln('\nTransitive dependents of DataSource#events:');
    for (final key in eventDependents) {
      stdout.writeln('  - ${key.format()}');
    }

    stdout.writeln('\nMermaid DAG:');
    stdout.writeln(inspection.toMermaid());
  } finally {
    await circuit.dispose();
  }

  stdout.writeln('\nFlushed ${sink.flushedRecords.length} records on dispose.');
}
