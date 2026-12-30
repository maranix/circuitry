// ignore_for_file: avoid_print

import 'package:circuitry/circuitry.dart';
import 'package:circuitry/src/graph.dart';

/// Global volatile blackhole sink to prevent Dead-Code Elimination (DCE).
@pragma('vm:entry-point')
Object? blackhole;

class _BenchmarkAction implements CircuitAction {
  final String dep;
  _BenchmarkAction(this.dep);
  String call() => dep;
}

// Helper to generate synthetic DAG of N nodes with multiple topological levels
List<CircuitWire> _generateDag(int size) {
  final wires = <CircuitWire>[];
  final stringTokens = [
    for (var i = 0; i < size; i++) WireToken<String>('t$i'),
  ];

  // Root wires (Level 0)
  final rootCount = (size * 0.2).clamp(2, 20).toInt();
  for (var i = 0; i < rootCount; i++) {
    wires.add(Wire(() => 'root_$i', token: stringTokens[i]));
  }

  // Dependent wires (Levels 1+). Each node depends on the immediately
  // preceding node, producing a genuine chain of depth `size - 1` so the
  // benchmark exercises multi-wave level bucketing rather than a single wave.
  for (var i = rootCount; i < size; i++) {
    wires.add(
      Wire.takes(stringTokens[i - 1])
          .to((dep) => 'node_${i}_from_$dep', token: stringTokens[i]),
    );
  }

  // Actionable leaves, qualified with their own token type so they do not
  // collide with the String chain above but still exercise TriggerWire validation.
  for (var i = 0; i < 5; i++) {
    wires.add(
      TriggerWire.takes(stringTokens[i])
          .to(_BenchmarkAction.new, token: WireToken<_BenchmarkAction>('a$i')),
    );
  }

  return wires;
}

/// Generates a single 999-deep chain. Node `i` uses a distinct `WireToken<int>`
/// and depends on its predecessor.
List<CircuitWire> _generateDeepChain(int size) {
  final tokens = [for (var i = 0; i < size; i++) WireToken<int>('n$i')];
  final wires = <CircuitWire>[Wire(() => 0, token: tokens[0])];
  for (var i = 1; i < size; i++) {
    wires.add(Wire.takes(tokens[i - 1]).to((dep) => dep + 1, token: tokens[i]));
  }
  return wires;
}

void main() async {
  print('================================================================');
  print('         CIRCUITRY DAG COMPILATION BENCHMARK SUITE              ');
  print('================================================================');

  final dag10 = _generateDag(10);
  final dag35 = _generateDag(35);
  final dag100 = _generateDag(100);
  final dag1000 = _generateDeepChain(1000);

  const warmupRounds = 500;
  const benchmarkRounds = 2000;
  const sampleRounds = 7;

  _benchmark(
    name: 'CircuitGraph.compile() [10 nodes - Micro DAG]',
    warmup: () {
      for (var i = 0; i < warmupRounds; i++) {
        blackhole = CircuitGraph(dag10).compile();
      }
    },
    run: () {
      for (var i = 0; i < benchmarkRounds; i++) {
        blackhole = CircuitGraph(dag10).compile();
      }
    },
    iterations: benchmarkRounds,
    rounds: sampleRounds,
  );

  _benchmark(
    name: 'CircuitGraph.compile() [35 nodes - Standard Feature DAG]',
    warmup: () {
      for (var i = 0; i < warmupRounds; i++) {
        blackhole = CircuitGraph(dag35).compile();
      }
    },
    run: () {
      for (var i = 0; i < benchmarkRounds; i++) {
        blackhole = CircuitGraph(dag35).compile();
      }
    },
    iterations: benchmarkRounds,
    rounds: sampleRounds,
  );

  _benchmark(
    name: 'CircuitGraph.compile() [100 nodes - Enterprise Monolith DAG]',
    warmup: () {
      for (var i = 0; i < warmupRounds ~/ 2; i++) {
        blackhole = CircuitGraph(dag100).compile();
      }
    },
    run: () {
      for (var i = 0; i < benchmarkRounds ~/ 2; i++) {
        blackhole = CircuitGraph(dag100).compile();
      }
    },
    iterations: benchmarkRounds ~/ 2,
    rounds: sampleRounds,
  );

  _benchmark(
    name: 'CircuitGraph.compile() [1000 nodes - Deep Chain DAG]',
    warmup: () {
      for (var i = 0; i < 10; i++) {
        blackhole = CircuitGraph(dag1000).compile();
      }
    },
    run: () {
      for (var i = 0; i < 100; i++) {
        blackhole = CircuitGraph(dag1000).compile();
      }
    },
    iterations: 100,
    rounds: sampleRounds,
  );

  if (blackhole == null) {
    throw StateError(
      'Sanity check failed: blackhole sink was unexpectedly null.',
    );
  }

  print('\n================================================================');
}

void _benchmark({
  required String name,
  required void Function() warmup,
  required void Function() run,
  required int iterations,
  required int rounds,
}) {
  warmup();

  final times = <int>[]; // microseconds
  for (var r = 0; r < rounds; r++) {
    final sw = Stopwatch()..start();
    run();
    sw.stop();
    times.add(sw.elapsedMicroseconds);
  }

  times.sort();
  final trimmed = times.sublist(1, rounds - 1);
  final medianMicros = trimmed[trimmed.length ~/ 2];
  final microsPerOp = medianMicros / iterations;
  final opsPerSec = (iterations / (medianMicros / 1000000)).round();

  print(
    '  $name:\n'
    '    Median: ${(medianMicros / 1000).toStringAsFixed(2)} ms '
    '(${microsPerOp.toStringAsFixed(2)} µs/compilation) '
    '| ${_formatNumber(opsPerSec)} compilations/sec',
  );
}

String _formatNumber(int number) => number.toString().replaceAllMapped(
  RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
  (m) => '${m[1]},',
);
