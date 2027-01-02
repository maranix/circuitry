import 'dart:collection';

import 'package:circuitry/src/exceptions.dart';
import 'package:circuitry/src/utils.dart';
import 'package:circuitry/src/wire.dart';

/// Read-only view of a compiled Directed Acyclic Graph (DAG) of dependency wires.
abstract interface class CircuitGraphView {
  /// Whether this graph has been compiled.
  bool get isCompiled;

  /// Unmodifiable map of wire keys to their registered [CircuitWire] recipes.
  Map<WireKey, CircuitWire> get wireMap;

  /// Unmodifiable map associating each wire key with its topological level (0 = roots).
  Map<WireKey, int> get levels;

  /// The maximum topological level present in the compiled graph (`-1` when empty).
  int get maxLevel;

  /// Unmodifiable map associating each wire key with the set of wire keys that directly depend on it.
  Map<WireKey, Set<WireKey>> get reverseDependencies;

  /// Returns all registered wire keys sorted in valid topological dependency order.
  List<WireKey> get topologicalOrder;

  /// Returns the set of wire keys that directly (or transitively) depend on [key].
  Set<WireKey> dependentsOf(WireKey key, {bool transitive = false});

  /// Returns the set of wire keys that [key] directly (or transitively) depends on.
  Set<WireKey> dependenciesOf(WireKey key, {bool transitive = false});

  /// Returns all wires scheduled at the specified topological [level].
  List<CircuitWire> wiresAtLevel(int level);

  /// Returns all [AsyncWire]s scheduled at the specified topological [level].
  List<AsyncWire<Object?>> asyncWiresAtLevel(int level);
}

final class _DfsFrame(final WireKey key, final List<WireKey> dependencies) {
  int nextIndex = 0;
}

/// Represents a Directed Acyclic Graph (DAG) of dependency wire recipes.
///
/// Encapsulates DAG compilation, static validation (duplicate keys, missing dependencies,
/// cycle detection), topological depth analysis, and dependency/dependent queries.
final class CircuitGraph(List<CircuitWire> wires) implements CircuitGraphView {
  final List<CircuitWire> _wires = .unmodifiable(wires);

  Map<WireKey, CircuitWire>? _wireMap;
  Map<WireKey, CircuitWire>? _wireMapView;
  Map<WireKey, int>? _levels;
  Map<WireKey, int>? _levelsView;
  int? _maxLevel;
  List<List<CircuitWire>>? _wiresByLevel;
  List<List<AsyncWire<Object?>>>? _asyncWiresByLevel;
  Map<WireKey, Set<WireKey>>? _reverseDependencies;
  List<WireKey>? _topologicalOrder;
  final Map<WireKey, Set<WireKey>> _directDependenciesCache = {};

  /// Unmodifiable snapshot of the wires provided when creating this graph.
  List<CircuitWire> get wires => _wires;

  /// Whether this graph has been compiled via [compile].
  @override
  bool get isCompiled => _wireMap != null;

  /// Unmodifiable map of wire keys to their registered [CircuitWire] recipes.
  ///
  /// Throws [StateError] if this graph has not been compiled.
  @override
  Map<WireKey, CircuitWire> get wireMap {
    _checkCompiled();
    return _wireMapView ??= UnmodifiableMapView(_wireMap!);
  }

  /// Unmodifiable map associating each wire key with its topological level (0 = roots).
  ///
  /// Throws [StateError] if this graph has not been compiled.
  @override
  Map<WireKey, int> get levels {
    _checkCompiled();
    return _levelsView ??= UnmodifiableMapView(_levels!);
  }

  /// The maximum topological level present in the compiled graph (`-1` when empty).
  ///
  /// Throws [StateError] if this graph has not been compiled.
  @override
  int get maxLevel {
    _checkCompiled();
    return _maxLevel!;
  }

  /// Unmodifiable map associating each wire key with the set of wire keys that directly depend on it.
  ///
  /// Computed lazily on first access so circuits that never inspect reverse dependencies
  /// pay zero compile-time CPU or memory overhead.
  ///
  /// Throws [StateError] if this graph has not been compiled.
  @override
  Map<WireKey, Set<WireKey>> get reverseDependencies {
    _checkCompiled();
    return _ensureReverseDependencies();
  }

  /// Returns all registered wire keys sorted in valid topological dependency order
  /// (from root dependencies at level 0 to leaf dependents at max level).
  ///
  /// Ties between wires at the same topological level are deterministically ordered
  /// by formatted key name.
  ///
  /// Throws [StateError] if this graph has not been compiled.
  @override
  List<WireKey> get topologicalOrder {
    _checkCompiled();
    if (_topologicalOrder != null) return _topologicalOrder!;

    final wireMap = _wireMap!;
    if (wireMap.isEmpty) {
      return _topologicalOrder = const [];
    }

    final levels = _levels!;
    final entries = <(WireKey, int, String)>[
      for (final key in wireMap.keys) (key, levels[key]!, formatWireKey(key)),
    ];
    entries.sort((a, b) {
      final cmp = a.$2.compareTo(b.$2);
      if (cmp != 0) return cmp;
      return a.$3.compareTo(b.$3);
    });
    return _topologicalOrder = .unmodifiable([
      for (final (key, _, _) in entries) key,
    ]);
  }

  /// Compiles and validates the dependency graph.
  ///
  /// Runs in sequence:
  /// 1. Single-pass wire map build and duplicate check -> throws [DuplicateWireException]
  /// 2. [validateDependencies] -> throws [MissingWireException]
  /// 3. [detectCycles] -> throws [CircularDependencyException]
  /// 4. [computeTopologicalLevels] -> computes topological depth and wave buckets
  ///
  /// Reverse dependencies and topological ordering are computed lazily on first access.
  /// Throws [StateError] if this graph has already been compiled.
  /// Returns `this` for fluent chaining.
  CircuitGraph compile() {
    if (isCompiled) {
      throw StateError('CircuitGraph has already been compiled.');
    }

    final map = <WireKey, CircuitWire>{};
    for (final wire in _wires) {
      if (map.containsKey(wire.key)) {
        throw DuplicateWireException(
          'Duplicate wire registered for key ${formatWireKey(wire.key)}.',
          key: wire.key,
        );
      }
      map[wire.key] = wire;
    }

    validateDependencies(map);
    detectCycles(map);

    final (levelsMap, computedMaxLevel) = computeTopologicalLevels(map);

    final List<List<CircuitWire>> wiresByLevel;
    final List<List<AsyncWire<Object?>>> asyncWiresByLevel;

    if (computedMaxLevel < 0) {
      wiresByLevel = const [];
      asyncWiresByLevel = const [];
    } else {
      // Bucket wires by level in a single pass. Filtering the full map once per
      // level is O(wires * maxLevel), which degenerates quadratically for deep
      // chains; a direct bucket pass stays O(wires).
      final mutableWires = List.generate(
        computedMaxLevel + 1,
        (_) => <CircuitWire>[],
        growable: false,
      );
      final mutableAsyncWires = List.generate(
        computedMaxLevel + 1,
        (_) => <AsyncWire<Object?>>[],
        growable: false,
      );

      for (final wire in map.values) {
        final level = levelsMap[wire.key]!;
        mutableWires[level].add(wire);
        if (wire is AsyncWire<Object?>) {
          mutableAsyncWires[level].add(wire);
        }
      }

      wiresByLevel = .unmodifiable([
        for (final bucket in mutableWires)
          List<CircuitWire>.unmodifiable(bucket),
      ]);
      asyncWiresByLevel = .unmodifiable([
        for (final bucket in mutableAsyncWires)
          List<AsyncWire<Object?>>.unmodifiable(bucket),
      ]);
    }

    _wireMap = map;
    _wireMapView = null;
    _levels = levelsMap;
    _levelsView = null;
    _maxLevel = computedMaxLevel;
    _wiresByLevel = wiresByLevel;
    _asyncWiresByLevel = asyncWiresByLevel;
    _reverseDependencies = null;
    _topologicalOrder = null;

    return this;
  }

  /// Returns the set of wire keys that directly depend on [key].
  ///
  /// If [transitive] is `true`, resolves all downstream dependents in iterative BFS order.
  /// Throws [StateError] if this graph has not been compiled.
  /// Throws [WireNotFoundException] if [key] is not registered in this graph.
  @override
  Set<WireKey> dependentsOf(WireKey key, {bool transitive = false}) {
    _checkCompiled();
    final reverseDeps = _ensureReverseDependencies();
    final direct = reverseDeps[key];
    if (direct == null) {
      throw WireNotFoundException(
        'Wire for key ${formatWireKey(key)} not found in graph.',
        key: key,
      );
    }

    if (!transitive) return direct;
    return _traverseTransitive(direct, (k) => reverseDeps[k]);
  }

  /// Returns the set of wire keys that [key] directly depends on.
  ///
  /// If [transitive] is `true`, resolves all upstream dependencies in iterative BFS order.
  /// Throws [StateError] if this graph has not been compiled.
  /// Throws [WireNotFoundException] if [key] is not registered in this graph.
  @override
  Set<WireKey> dependenciesOf(WireKey key, {bool transitive = false}) {
    _checkCompiled();
    final wire = _wireMap![key];
    if (wire == null) {
      throw WireNotFoundException(
        'Wire for key ${formatWireKey(key)} not found in graph.',
        key: key,
      );
    }

    final direct = wire.dependencies;
    if (!transitive) {
      final cached = _directDependenciesCache[key];
      if (cached != null) return cached;
      final Set<WireKey> frozen = direct.isEmpty
          ? const {}
          : .unmodifiable(direct);
      return _directDependenciesCache[key] = frozen;
    }
    return _traverseTransitive(direct, (k) => _wireMap![k]?.dependencies);
  }

  Map<WireKey, Set<WireKey>> _ensureReverseDependencies() {
    if (_reverseDependencies != null) {
      return _reverseDependencies!;
    }

    final wireMap = _wireMap!;
    if (wireMap.isEmpty) {
      return _reverseDependencies = const {};
    }

    final mutable = <WireKey, Set<WireKey>>{};
    for (final wire in wireMap.values) {
      for (final depKey in wire.dependencies) {
        (mutable[depKey] ??= <WireKey>{}).add(wire.key);
      }
    }

    final frozen = <WireKey, Set<WireKey>>{
      for (final key in wireMap.keys)
        key: switch (mutable[key]) {
          final deps? => .unmodifiable(deps),
          null => const {},
        },
    };
    return _reverseDependencies = UnmodifiableMapView(frozen);
  }

  Set<WireKey> _traverseTransitive(
    Iterable<WireKey> roots,
    Iterable<WireKey>? Function(WireKey key) getNeighbors,
  ) {
    if (roots.isEmpty) return const {};

    final result = <WireKey>{};
    final queue = Queue<WireKey>()..addAll(roots);

    while (queue.isNotEmpty) {
      final current = queue.removeFirst();
      if (result.add(current)) {
        final neighbors = getNeighbors(current);
        if (neighbors != null) {
          for (final neighbor in neighbors) {
            if (!result.contains(neighbor)) {
              queue.add(neighbor);
            }
          }
        }
      }
    }

    return .unmodifiable(result);
  }

  /// Validates that no duplicate wire keys are registered.
  ///
  /// Throws [DuplicateWireException] if multiple wires share the same [WireKey].
  void validateDuplicates() {
    final seen = <WireKey>{};
    for (final wire in _wires) {
      if (!seen.add(wire.key)) {
        throw DuplicateWireException(
          'Duplicate wire registered for key ${formatWireKey(wire.key)}.',
          key: wire.key,
        );
      }
    }
  }

  /// Validates that all declared dependencies exist in the graph.
  ///
  /// Throws [MissingWireException] if any dependency key is missing.
  void validateDependencies([Map<WireKey, CircuitWire>? lookupMap]) {
    final map = lookupMap ?? _lookupMap();
    for (final wire in map.values) {
      for (final depKey in wire.dependencies) {
        if (!map.containsKey(depKey)) {
          throw MissingWireException(
            'Missing wire for dependency ${formatWireKey(depKey)} required by ${formatWireKey(wire.key)}.',
            missingKey: depKey,
            requiredBy: wire.key,
          );
        }
      }
    }
  }

  /// Detects circular dependencies within the graph using iterative depth-first search (DFS).
  ///
  /// Throws [CircularDependencyException] if a cycle is found.
  void detectCycles([Map<WireKey, CircuitWire>? lookupMap]) {
    final map = lookupMap ?? _lookupMap();
    final visitState =
        <WireKey, int>{}; // 0 = unvisited, 1 = visiting, 2 = visited
    final stack = <_DfsFrame>[];

    for (final root in map.keys) {
      if ((visitState[root] ?? 0) != 0) continue;

      visitState[root] = 1;
      stack.add(_DfsFrame(root, map[root]?.dependencies ?? const []));

      while (stack.isNotEmpty) {
        final frame = stack.last;
        if (frame.nextIndex < frame.dependencies.length) {
          final depKey = frame.dependencies[frame.nextIndex++];
          final state = visitState[depKey] ?? 0;
          if (state == 1) {
            _throwCycle(stack, depKey);
          } else if (state == 0) {
            visitState[depKey] = 1;
            stack.add(_DfsFrame(depKey, map[depKey]?.dependencies ?? const []));
          }
          continue;
        }

        visitState[frame.key] = 2;
        stack.removeLast();
      }
    }
  }

  /// Computes topological levels for each wire key in the graph iteratively.
  ///
  /// Returns a record tuple `(Map<WireKey, int> levels, int maxLevel)`, with
  /// `maxLevel == -1` for an empty graph.
  ///
  /// Throws [CircularDependencyException] if called on a graph containing a cycle.
  (Map<WireKey, int> levels, int maxLevel) computeTopologicalLevels([
    Map<WireKey, CircuitWire>? lookupMap,
  ]) {
    final map = lookupMap ?? _lookupMap();
    if (map.isEmpty) {
      return (const <WireKey, int>{}, -1);
    }

    final levels = <WireKey, int>{};
    final visitState =
        <WireKey, int>{}; // 0 = unvisited, 1 = visiting, 2 = visited
    final stack = <_DfsFrame>[];
    var maxLevel = -1;

    for (final root in map.keys) {
      if ((visitState[root] ?? 0) != 0) continue;

      visitState[root] = 1;
      stack.add(_DfsFrame(root, map[root]?.dependencies ?? const []));

      while (stack.isNotEmpty) {
        final frame = stack.last;
        if (frame.nextIndex < frame.dependencies.length) {
          final depKey = frame.dependencies[frame.nextIndex++];
          final state = visitState[depKey] ?? 0;
          if (state == 1) {
            _throwCycle(stack, depKey);
          } else if (state == 0) {
            visitState[depKey] = 1;
            stack.add(_DfsFrame(depKey, map[depKey]?.dependencies ?? const []));
          }
          continue;
        }

        final level = _computeNodeLevel(frame.dependencies, levels);
        levels[frame.key] = level;
        if (level > maxLevel) {
          maxLevel = level;
        }
        visitState[frame.key] = 2;
        stack.removeLast();
      }
    }

    return (levels, maxLevel);
  }

  int _computeNodeLevel(List<WireKey> dependencies, Map<WireKey, int> levels) {
    if (dependencies.isEmpty) return 0;
    var maxDep = 0;
    for (final depKey in dependencies) {
      final depLevel = levels[depKey]!;
      if (depLevel > maxDep) {
        maxDep = depLevel;
      }
    }
    return maxDep + 1;
  }

  Never _throwCycle(List<_DfsFrame> stack, WireKey cycleTarget) {
    final cycleStart = stack.indexWhere((frame) => frame.key == cycleTarget);
    final cycle = <WireKey>[
      for (var i = cycleStart; i < stack.length; i++) stack[i].key,
      cycleTarget,
    ];
    throw CircularDependencyException(
      'Circular dependency detected: ${cycle.map(formatWireKey).join(' -> ')}',
      cycle: .unmodifiable(cycle),
    );
  }

  /// Returns all wires scheduled at the specified topological [level].
  ///
  /// Throws [StateError] if this graph has not been compiled.
  /// Throws [RangeError] if [level] is outside `0..maxLevel` (including empty graphs).
  @override
  List<CircuitWire> wiresAtLevel(int level) {
    _checkCompiled();
    RangeError.checkValidIndex(level, _wiresByLevel!, 'level');
    return _wiresByLevel![level];
  }

  /// Returns all [AsyncWire]s scheduled at the specified topological [level].
  ///
  /// Throws [StateError] if this graph has not been compiled.
  /// Throws [RangeError] if [level] is outside `0..maxLevel` (including empty graphs).
  @override
  List<AsyncWire<Object?>> asyncWiresAtLevel(int level) {
    _checkCompiled();
    RangeError.checkValidIndex(level, _asyncWiresByLevel!, 'level');
    return _asyncWiresByLevel![level];
  }

  Map<WireKey, CircuitWire> _lookupMap() =>
      _wireMap ?? {for (final wire in _wires) wire.key: wire};

  void _checkCompiled() {
    if (!isCompiled) {
      throw StateError(
        'CircuitGraph has not been compiled. Call compile() before accessing graph properties.',
      );
    }
  }
}
