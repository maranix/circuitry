import 'dart:async';

import 'package:circuitry/circuitry.dart';
import 'package:dart_worker_pipeline/actions.dart';
import 'package:dart_worker_pipeline/circuit.dart';
import 'package:dart_worker_pipeline/models.dart';
import 'package:dart_worker_pipeline/stages.dart';
import 'package:test/test.dart';

final class _RecordingSession(
  @override final String workerId,
  final List<String> log, {
  final Object? closeError,
}) implements WorkerSession {
  bool _isOpen = true;

  @override
  bool get isOpen => _isOpen;

  @override
  Future<void> close() async {
    log.add('close:session');
    _isOpen = false;
    final error = closeError;
    if (error != null) {
      throw error;
    }
  }
}

final class _RecordingSource(
  @override final SourceChannel channel,
  final List<RawRecord> _records,
  final List<String> log,
) implements DataSource {
  bool _isClosed = false;

  @override
  bool get isClosed => _isClosed;

  @override
  Future<List<RawRecord>> readBatch() async => .unmodifiable(_records);

  @override
  Future<void> close() async {
    log.add('close:${channel.name}');
    _isClosed = true;
  }
}

final class _RecordingSink(
  @override final List<SourceChannel> registeredChannels,
  final List<String> log, {
  final Object? closeError,
}) implements BufferedSink {
  final List<NormalizedRecord> _buffer = [];
  final List<NormalizedRecord> _flushed = [];
  bool _isClosed = false;

  @override
  List<NormalizedRecord> get flushedRecords => .unmodifiable(_flushed);

  @override
  bool get isClosed => _isClosed;

  @override
  Future<void> writeAll(List<NormalizedRecord> records) async {
    _buffer.addAll(records);
  }

  @override
  Future<void> flushAndClose() async {
    log.add('close:sink');
    final error = closeError;
    if (error != null) {
      throw error;
    }
    _flushed.addAll(_buffer);
    _buffer.clear();
    _isClosed = true;
  }
}

void main() {
  test(
    'processes batch and disposes sink before sources and session',
    () async {
      final log = <String>[];
      final circuit = await Circuit.build(
        buildPipelineWires(
          sessionFactory: (config) async =>
              _RecordingSession(config.workerId, log),
          eventsSourceFactory: (_) async =>
              _RecordingSource(.events, defaultEventRecords, log),
          billingSourceFactory: (_) async =>
              _RecordingSource(.billing, defaultBillingRecords, log),
          sinkFactory: (_, events, billing) async =>
              _RecordingSink([events.channel, billing.channel], log),
        ),
      );

      final sink = circuit.get<BufferedSink>();
      final report = await circuit.get<ProcessBatchAction>()();

      expect(report.eventsRead, equals(3));
      expect(report.billingRead, equals(2));
      expect(report.recordsWritten, equals(4));
      expect(report.recordsDropped, equals(1));
      expect(sink.flushedRecords, isEmpty);

      await circuit.dispose();

      expect(sink.isClosed, isTrue);
      expect(sink.flushedRecords, hasLength(4));
      expect(log.first, equals('close:sink'));
      expect(log.sublist(1, 3), containsAll(['close:events', 'close:billing']));
      expect(log.last, equals('close:session'));
    },
  );

  test(
    'collects concurrent Wave 1 failures and rolls back Wave 0 session',
    () async {
      final log = <String>[];
      final eventsGate = Completer<void>();
      final billingGate = Completer<void>();
      var started = 0;

      void markStarted() {
        started++;
        if (started == 2) {
          eventsGate.complete();
          billingGate.complete();
        }
      }

      try {
        await Circuit.build(
          buildPipelineWires(
            sessionFactory: (config) async =>
                _RecordingSession(config.workerId, log),
            eventsSourceFactory: (_) async {
              markStarted();
              await eventsGate.future;
              throw StateError('events unavailable');
            },
            billingSourceFactory: (_) async {
              markStarted();
              await billingGate.future;
              throw StateError('billing unavailable');
            },
          ),
        );
        fail('Expected AsyncInitializationException');
      } on AsyncInitializationException catch (error) {
        expect(error.waveLevel, equals(2));
        expect(
          error.keys,
          unorderedEquals([
            (DataSource, SourceChannel.events),
            (DataSource, SourceChannel.billing),
          ]),
        );
        expect(error.errors, hasLength(2));
        expect(error.stackTraces, hasLength(2));
        expect(error.rollbackErrors, isEmpty);
        expect(log, equals(['close:session']));
      }
    },
  );

  test(
    'records Wave 0 rollbackErrors on AsyncInitializationException',
    () async {
      final log = <String>[];
      final eventsGate = Completer<void>();
      final billingGate = Completer<void>();
      var started = 0;

      void markStarted() {
        started++;
        if (started == 2) {
          eventsGate.complete();
          billingGate.complete();
        }
      }

      try {
        await Circuit.build(
          buildPipelineWires(
            sessionFactory: (config) async => _RecordingSession(
              config.workerId,
              log,
              closeError: StateError('session close failed'),
            ),
            eventsSourceFactory: (_) async {
              markStarted();
              await eventsGate.future;
              throw StateError('events failed');
            },
            billingSourceFactory: (_) async {
              markStarted();
              await billingGate.future;
              throw StateError('billing failed');
            },
          ),
        );
        fail('Expected AsyncInitializationException');
      } on AsyncInitializationException catch (error) {
        expect(error.waveLevel, equals(2));
        expect(error.errors, hasLength(2));
        expect(error.rollbackErrors, hasLength(1));
        final rollback = error.rollbackErrors.single;
        expect(rollback.key, equals((WorkerSession, null)));
        expect(rollback.waveLevel, equals(1));
        expect(rollback.error, isA<StateError>());
        expect(log, equals(['close:session']));
      }
    },
  );

  test('aggregates DisposalException entries while still disposing remaining waves', () async {
    final log = <String>[];
    final circuit = await Circuit.build(
      buildPipelineWires(
        sessionFactory: (config) async =>
            _RecordingSession(config.workerId, log),
        eventsSourceFactory: (_) async =>
            _RecordingSource(.events, defaultEventRecords, log),
        billingSourceFactory: (_) async =>
            _RecordingSource(.billing, defaultBillingRecords, log),
        sinkFactory: (_, events, billing) async => _RecordingSink(
          [events.channel, billing.channel],
          log,
          closeError: StateError('sink flush failed'),
        ),
      ),
    );

    try {
      await circuit.dispose();
      fail('Expected DisposalException');
    } on DisposalException catch (error) {
      expect(error.entries, hasLength(1));
      final entry = error.entries.single;
      expect(entry.key, equals((BufferedSink, null)));
      expect(entry.waveLevel, equals(3));
      expect(entry.error, isA<StateError>());
    }

    expect(log.first, equals('close:sink'));
    expect(log.sublist(1, 3), containsAll(['close:events', 'close:billing']));
    expect(log.last, equals('close:session'));
  });

  test('computes topological levels and transitive graph queries', () async {
    final circuit = await Circuit.build(buildPipelineWires());
    addTearDown(circuit.dispose);

    final graph = circuit.graph;
    expect(graph.maxLevel, equals(4));
    expect(graph.levels[(PipelineConfig, null)], equals(0));
    expect(graph.levels[(WorkerSession, null)], equals(1));
    expect(graph.levels[(DataSource, SourceChannel.events)], equals(2));
    expect(graph.levels[(DataSource, SourceChannel.billing)], equals(2));
    expect(graph.levels[(BufferedSink, null)], equals(3));
    expect(graph.levels[(ProcessBatchAction, null)], equals(4));

    expect(
      graph.dependentsOf((DataSource, SourceChannel.events), transitive: true),
      equals({(BufferedSink, null), (ProcessBatchAction, null)}),
    );
    expect(
      graph.dependentsOf((WorkerSession, null)),
      equals({
        (DataSource, SourceChannel.events),
        (DataSource, SourceChannel.billing),
        (BufferedSink, null),
      }),
    );
    expect(
      graph.dependentsOf((WorkerSession, null), transitive: true),
      contains((ProcessBatchAction, null)),
    );
    expect(
      graph.dependenciesOf((ProcessBatchAction, null), transitive: true),
      containsAll([(WorkerSession, null), (PipelineConfig, null)]),
    );
    expect(
      graph.dependenciesOf((ProcessBatchAction, null)),
      isNot(contains((WorkerSession, null))),
    );
  });
}
