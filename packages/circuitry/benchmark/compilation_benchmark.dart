// ignore_for_file: avoid_print

import 'dart:math' as math;

import 'package:circuitry/circuitry.dart';
import 'package:circuitry/src/graph.dart';

import '_harness.dart';

final class _BenchmarkAction(final String dep) implements CircuitAction {
  String call() => dep;
}

// Distinct marker types let a long chain reuse the tag vocabulary without
// colliding keys: a wire key is `(Type, Enum?)`, so 10 node types x 100 tags
// yields 1,000 unique keys while keeping the fixture compact.
final class _Node0 {}

final class _Node1 {}

final class _Node2 {}

final class _Node3 {}

final class _Node4 {}

final class _Node5 {}

final class _Node6 {}

final class _Node7 {}

final class _Node8 {}

final class _Node9 {}

const _defaultActionCount = 5;
const _nodeTypeCount = 10;

// Helper to generate a synthetic DAG with exactly [size] total wires across
// multiple topological levels.
List<CircuitWire> _generateDag(int size) {
  if (size < 0) {
    throw RangeError.value(size, 'size', 'DAG size must be non-negative.');
  }

  final actionCount = math.min(_defaultActionCount, math.max(0, size - 2));
  final stringCount = size - actionCount;
  if (stringCount > _IndexTag.values.length) {
    throw RangeError.range(
      stringCount,
      0,
      _IndexTag.values.length,
      'size',
      'Exceeds _IndexTag capacity (${_IndexTag.values.length}) for unique String keys.',
    );
  }

  final wires = <CircuitWire>[];

  // Root wires (Level 0)
  final rootCount = math.min(
    stringCount,
    (stringCount * 0.2).clamp(2, 20).toInt(),
  );
  for (var i = 0; i < rootCount; i++) {
    wires.add(Wire.tag(() => 'root_$i', tag: _IndexTag.values[i]));
  }

  // Dependent wires (Levels 1+). Each node depends on the immediately
  // preceding node, producing a String chain of depth `stringCount - rootCount`
  // so the benchmark exercises multi-wave level bucketing rather than a single wave.
  for (var i = rootCount; i < stringCount; i++) {
    final depTag = _IndexTag.values[i - 1];
    final tag = _IndexTag.values[i];
    wires.add(
      Wire.takesTagged<String, _IndexTag>(depTag)
          .to((dep) => 'node_${i}_from_$dep', tag: tag),
    );
  }

  // Actionable leaves, tagged with their own key type so they do not collide
  // with the String chain above but still exercise TriggerWire validation.
  for (var i = 0; i < actionCount; i++) {
    final tag = _IndexTag.values[i];
    final depTag = _IndexTag.values[i % stringCount];
    wires.add(
      TriggerWire.takesTagged<String, _IndexTag>(depTag)
          .to(_BenchmarkAction.new, tag: tag),
    );
  }

  return wires;
}

/// Generates a single `(size - 1)`-deep chain. Node `i` uses `_Node{i % 10}` and
/// tag `t{i ~/ 10}`, so each key is unique while every node depends on its
/// predecessor. A chain this deep previously forced `compile()` to scan the
/// whole wire map once per level.
List<CircuitWire> _generateDeepChain(int size) {
  final maxCapacity = _nodeTypeCount * _IndexTag.values.length;
  if (size < 0 || size > maxCapacity) {
    throw RangeError.range(
      size,
      0,
      maxCapacity,
      'size',
      'Exceeds _Node0.._Node9 x _IndexTag capacity ($maxCapacity).',
    );
  }

  final wires = <CircuitWire>[];
  for (var i = 0; i < size; i++) {
    final tag = _IndexTag.values[i ~/ _nodeTypeCount];
    if (i == 0) {
      wires.add(Wire.tag<_Node0, _IndexTag>(() => _Node0(), tag: tag));
      continue;
    }
    final prevTag = _IndexTag.values[(i - 1) ~/ _nodeTypeCount];
    wires.add(switch (i % _nodeTypeCount) {
      0 => Wire.takesTagged<_Node9, _IndexTag>(
        prevTag,
      ).to((_) => _Node0(), tag: tag),
      1 => Wire.takesTagged<_Node0, _IndexTag>(
        prevTag,
      ).to((_) => _Node1(), tag: tag),
      2 => Wire.takesTagged<_Node1, _IndexTag>(
        prevTag,
      ).to((_) => _Node2(), tag: tag),
      3 => Wire.takesTagged<_Node2, _IndexTag>(
        prevTag,
      ).to((_) => _Node3(), tag: tag),
      4 => Wire.takesTagged<_Node3, _IndexTag>(
        prevTag,
      ).to((_) => _Node4(), tag: tag),
      5 => Wire.takesTagged<_Node4, _IndexTag>(
        prevTag,
      ).to((_) => _Node5(), tag: tag),
      6 => Wire.takesTagged<_Node5, _IndexTag>(
        prevTag,
      ).to((_) => _Node6(), tag: tag),
      7 => Wire.takesTagged<_Node6, _IndexTag>(
        prevTag,
      ).to((_) => _Node7(), tag: tag),
      8 => Wire.takesTagged<_Node7, _IndexTag>(
        prevTag,
      ).to((_) => _Node8(), tag: tag),
      _ => Wire.takesTagged<_Node8, _IndexTag>(
        prevTag,
      ).to((_) => _Node9(), tag: tag),
    });
  }
  return wires;
}

enum _IndexTag {
  t0,
  t1,
  t2,
  t3,
  t4,
  t5,
  t6,
  t7,
  t8,
  t9,
  t10,
  t11,
  t12,
  t13,
  t14,
  t15,
  t16,
  t17,
  t18,
  t19,
  t20,
  t21,
  t22,
  t23,
  t24,
  t25,
  t26,
  t27,
  t28,
  t29,
  t30,
  t31,
  t32,
  t33,
  t34,
  t35,
  t36,
  t37,
  t38,
  t39,
  t40,
  t41,
  t42,
  t43,
  t44,
  t45,
  t46,
  t47,
  t48,
  t49,
  t50,
  t51,
  t52,
  t53,
  t54,
  t55,
  t56,
  t57,
  t58,
  t59,
  t60,
  t61,
  t62,
  t63,
  t64,
  t65,
  t66,
  t67,
  t68,
  t69,
  t70,
  t71,
  t72,
  t73,
  t74,
  t75,
  t76,
  t77,
  t78,
  t79,
  t80,
  t81,
  t82,
  t83,
  t84,
  t85,
  t86,
  t87,
  t88,
  t89,
  t90,
  t91,
  t92,
  t93,
  t94,
  t95,
  t96,
  t97,
  t98,
  t99,
}

void main() {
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

  runBenchmark(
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
    unit: 'compilation',
    rateUnit: 'compilations',
  );

  runBenchmark(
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
    unit: 'compilation',
    rateUnit: 'compilations',
  );

  runBenchmark(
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
    unit: 'compilation',
    rateUnit: 'compilations',
  );

  runBenchmark(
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
    unit: 'compilation',
    rateUnit: 'compilations',
  );

  if (blackhole == null) {
    throw StateError(
      'Sanity check failed: blackhole sink was unexpectedly null.',
    );
  }

  print('\n================================================================');
}
