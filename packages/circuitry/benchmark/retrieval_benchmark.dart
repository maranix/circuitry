// ignore_for_file: avoid_print

import 'package:circuitry/circuitry.dart';

import '_harness.dart';

// Test service models for dependency injection benchmarks
class ConfigService(final String env);

class DatabaseService(final ConfigService config);

class UserService(final DatabaseService db);

class OrderService(final UserService users, final DatabaseService db);

class NotificationService(final OrderService orders);

enum AppScope { global, feature }

class TaggedService(final String label);

class CalculateTotalAction(final ConfigService config)
    implements CircuitAction {
  double call(double subtotal, double taxRate) => subtotal * (1 + taxRate);
}

void main() async {
  final circuit = await Circuit.build([
    Wire(() => ConfigService('prod')),
    Wire.takes<ConfigService>().to(DatabaseService.new),
    Wire.takes<DatabaseService>().to(UserService.new),
    Wire.takes<UserService>().takes<DatabaseService>().to(
      (deps) => OrderService(deps.$1, deps.$2),
    ),
    Wire.takes<OrderService>().to(NotificationService.new),
    Wire.tag(() => TaggedService('global-auth'), tag: AppScope.global),
    Wire.tag(() => TaggedService('feature-cart'), tag: AppScope.feature),
    TriggerWire.takes<ConfigService>().to(CalculateTotalAction.new),
  ]);

  // Pre-instantiate all singletons so benchmarks strictly measure cached hot-path retrieval.
  circuit.get<ConfigService>();
  circuit.get<DatabaseService>();
  circuit.get<UserService>();
  circuit.get<OrderService>();
  circuit.get<NotificationService>();
  circuit.getTagged<TaggedService, AppScope>(AppScope.global);
  circuit.getTagged<TaggedService, AppScope>(AppScope.feature);
  circuit.get<CalculateTotalAction>();

  print('================================================================');
  print('          CIRCUITRY HOT-PATH RETRIEVAL BENCHMARK SUITE          ');
  print('================================================================');

  const warmupIterations = 300000;
  const benchmarkIterations = 1000000;
  const sampleRounds = 7;

  // Step 1: Calibrate empty loop baseline overhead
  final loopOverheadMicros = calibrateLoopOverhead(
    iterations: benchmarkIterations,
    rounds: sampleRounds,
  );
  final loopNsPerOp = (loopOverheadMicros / benchmarkIterations) * 1000;
  print(
    '  [Baseline Loop Calibration]: ${loopOverheadMicros / 1000} ms '
    '(${loopNsPerOp.toStringAsFixed(2)} ns/empty-iter)\n',
  );

  // Benchmark 1: Monomorphic Untagged Root Singleton (ConfigService)
  runBenchmark(
    name: 'Monomorphic: circuit.get<ConfigService>() [Untagged Root]',
    warmup: () {
      for (var i = 0; i < warmupIterations; i++) {
        blackhole = circuit.get<ConfigService>();
      }
    },
    run: () {
      for (var i = 0; i < benchmarkIterations; i++) {
        blackhole = circuit.get<ConfigService>();
      }
    },
    iterations: benchmarkIterations,
    rounds: sampleRounds,
    loopOverheadMicros: loopOverheadMicros,
  );

  // Benchmark 2: Monomorphic Untagged Leaf Singleton (NotificationService - Depth 4)
  runBenchmark(
    name: 'Monomorphic: circuit.get<NotificationService>() [Untagged Leaf]',
    warmup: () {
      for (var i = 0; i < warmupIterations; i++) {
        blackhole = circuit.get<NotificationService>();
      }
    },
    run: () {
      for (var i = 0; i < benchmarkIterations; i++) {
        blackhole = circuit.get<NotificationService>();
      }
    },
    iterations: benchmarkIterations,
    rounds: sampleRounds,
    loopOverheadMicros: loopOverheadMicros,
  );

  // Benchmark 3: Polymorphic / Interleaved Multi-Service Retrieval (5 services round-robin)
  // Simulates real-world application code querying multiple distinct services in succession.
  runBenchmark(
    name: 'Interleaved: 5 distinct services in rotation [Polymorphic Cache]',
    warmup: () {
      for (var i = 0; i < warmupIterations ~/ 5; i++) {
        blackhole = circuit.get<ConfigService>();
        blackhole = circuit.get<DatabaseService>();
        blackhole = circuit.get<UserService>();
        blackhole = circuit.get<OrderService>();
        blackhole = circuit.get<NotificationService>();
      }
    },
    run: () {
      const rounds = benchmarkIterations ~/ 5;
      for (var i = 0; i < rounds; i++) {
        blackhole = circuit.get<ConfigService>();
        blackhole = circuit.get<DatabaseService>();
        blackhole = circuit.get<UserService>();
        blackhole = circuit.get<OrderService>();
        blackhole = circuit.get<NotificationService>();
      }
    },
    iterations: benchmarkIterations,
    rounds: sampleRounds,
    loopOverheadMicros: loopOverheadMicros,
  );

  // Benchmark 4: Tagged Singleton Retrieval (TaggedService with AppScope.global)
  runBenchmark(
    name: 'Tagged: circuit.getTagged<TaggedService, AppScope>(AppScope.global)',
    warmup: () {
      for (var i = 0; i < warmupIterations; i++) {
        blackhole = circuit.getTagged<TaggedService, AppScope>(AppScope.global);
      }
    },
    run: () {
      for (var i = 0; i < benchmarkIterations; i++) {
        blackhole = circuit.getTagged<TaggedService, AppScope>(AppScope.global);
      }
    },
    iterations: benchmarkIterations,
    rounds: sampleRounds,
    loopOverheadMicros: loopOverheadMicros,
  );

  // Benchmark 5: Action Singleton Retrieval (TriggerWire via fast-path)
  runBenchmark(
    name:
        'Action Wire: circuit.get<CalculateTotalAction>() [Retained Singleton]',
    warmup: () {
      for (var i = 0; i < warmupIterations; i++) {
        blackhole = circuit.get<CalculateTotalAction>();
      }
    },
    run: () {
      for (var i = 0; i < benchmarkIterations; i++) {
        blackhole = circuit.get<CalculateTotalAction>();
      }
    },
    iterations: benchmarkIterations,
    rounds: sampleRounds,
    loopOverheadMicros: loopOverheadMicros,
  );

  // Benchmark 6: Direct Callable Action Invocation (retained instance)
  final action = circuit.get<CalculateTotalAction>();
  runBenchmark(
    name:
        'Callable Action: action(100.0, 0.08) [Retained Instance Direct Call]',
    warmup: () {
      for (var i = 0; i < warmupIterations; i++) {
        blackhole = action(100.0, 0.08);
      }
    },
    run: () {
      for (var i = 0; i < benchmarkIterations; i++) {
        blackhole = action(100.0, 0.08);
      }
    },
    iterations: benchmarkIterations,
    rounds: sampleRounds,
    loopOverheadMicros: loopOverheadMicros,
  );

  // Benchmark 7: End-to-End Container Lookup + Callable Action Execution
  runBenchmark(
    name: 'End-to-End: circuit.get<CalculateTotalAction>()(100.0, 0.08) [Read + Call]',
    warmup: () {
      for (var i = 0; i < warmupIterations; i++) {
        blackhole = circuit.get<CalculateTotalAction>()(100.0, 0.08);
      }
    },
    run: () {
      for (var i = 0; i < benchmarkIterations; i++) {
        blackhole = circuit.get<CalculateTotalAction>()(100.0, 0.08);
      }
    },
    iterations: benchmarkIterations,
    rounds: sampleRounds,
    loopOverheadMicros: loopOverheadMicros,
  );

  // Benchmark 8: Transient Allocation Baseline (recreating action instance on every invocation)
  final config = circuit.get<ConfigService>();
  runBenchmark(
    name: 'Transient Baseline: CalculateTotalAction(config)(100.0, 0.08) [Transient Churn]',
    warmup: () {
      for (var i = 0; i < warmupIterations; i++) {
        blackhole = CalculateTotalAction(config)(100.0, 0.08);
      }
    },
    run: () {
      for (var i = 0; i < benchmarkIterations; i++) {
        blackhole = CalculateTotalAction(config)(100.0, 0.08);
      }
    },
    iterations: benchmarkIterations,
    rounds: sampleRounds,
    loopOverheadMicros: loopOverheadMicros,
  );

  // Blackhole sanity verification: ensure optimizer didn't discard assignments
  if (blackhole == null) {
    throw StateError(
      'Sanity check failed: blackhole sink was unexpectedly null.',
    );
  }

  print('\n================================================================');
  await circuit.dispose();
}
