import 'package:circuitry/src/circuit.dart';
import 'package:circuitry/src/graph.dart';
import 'package:circuitry/src/utils.dart';
import 'package:circuitry/src/wire.dart';

bool _wireKeyListEquals(List<WireKey> a, List<WireKey> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// An immutable descriptor capturing the static wiring and runtime status
/// of a single wire registered within a [Circuit].
final class const WireDescriptor({
  /// The unique record tuple key identifying this wire.
  required final WireKey key,

  /// The list of dependency keys required by this wire.
  ///
  /// Callers constructing a [WireDescriptor] directly should pass an
  /// unmodifiable list. [CircuitIntrospection.of] always supplies unmodifiable
  /// lists.
  required final List<WireKey> dependencies,

  /// Whether this wire resolves asynchronously.
  required final bool isAsync,

  /// Whether this wire represents an actionable domain trigger ([TriggerWire]).
  final bool isAction = false,

  /// The topological wave level of this wire (0 for root dependencies).
  required final int topologicalLevel,

  /// Whether this wire has been instantiated in the circuit.
  required final bool isInitialized,
}) {
  /// Returns a serializable JSON-compatible representation of this descriptor.
  Map<String, Object?> toJson() => {
    'key': formatWireKey(key),
    'dependencies': dependencies.map(formatWireKey).toList(),
    'isAsync': isAsync,
    'isAction': isAction,
    'topologicalLevel': topologicalLevel,
    'isInitialized': isInitialized,
  };

  /// Creates a copy of this descriptor with the given fields replaced.
  WireDescriptor copyWith({
    WireKey? key,
    List<WireKey>? dependencies,
    bool? isAsync,
    bool? isAction,
    int? topologicalLevel,
    bool? isInitialized,
  }) => WireDescriptor(
    key: key ?? this.key,
    dependencies: dependencies ?? this.dependencies,
    isAsync: isAsync ?? this.isAsync,
    isAction: isAction ?? this.isAction,
    topologicalLevel: topologicalLevel ?? this.topologicalLevel,
    isInitialized: isInitialized ?? this.isInitialized,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WireDescriptor &&
          key == other.key &&
          _wireKeyListEquals(dependencies, other.dependencies) &&
          isAsync == other.isAsync &&
          isAction == other.isAction &&
          topologicalLevel == other.topologicalLevel &&
          isInitialized == other.isInitialized;

  @override
  int get hashCode => Object.hash(
    key,
    Object.hashAll(dependencies),
    isAsync,
    isAction,
    topologicalLevel,
    isInitialized,
  );

  @override
  String toString() =>
      'WireDescriptor(key: ${formatWireKey(key)}, dependencies: [${dependencies.map(formatWireKey).join(', ')}], level: $topologicalLevel, initialized: $isInitialized, isAsync: $isAsync, isAction: $isAction)';
}

/// An introspection interface exposing the Directed Acyclic Graph (DAG) structure,
/// topological wave compilation, and runtime status of a [Circuit].
abstract interface class CircuitIntrospection {
  /// Captures an immutable [CircuitIntrospection] snapshot of [circuit] at the
  /// time of this call.
  static CircuitIntrospection of(Circuit circuit) =>
      _CircuitIntrospectionSnapshot.fromCircuit(circuit);

  /// All wires registered in the circuit, captured as immutable [WireDescriptor]s.
  List<WireDescriptor> get wires;

  /// The topological resolution waves of the circuit, grouped by level.
  ///
  /// Key `0` contains root wires with no dependencies, key `1` contains
  /// wires that depend only on level 0, and so forth.
  Map<int, List<WireDescriptor>> get waves;

  /// The maximum topological wave level (depth) in the circuit graph, or `-1`
  /// for an empty circuit.
  int get maxWaveLevel;

  /// Returns the complete topological resolution order of all wire keys.
  List<WireKey> get topologicalOrder;

  /// Returns the set of all direct or transitive upstream dependencies required by [key].
  Set<WireKey> dependenciesOf(WireKey key, {bool transitive = false});

  /// Returns the set of all direct or transitive downstream dependents that rely on [key].
  Set<WireKey> dependentsOf(WireKey key, {bool transitive = false});

  /// Generates a Mermaid flowchart diagram representing the circuit DAG.
  String toMermaid({bool showStatus = true, bool groupByWave = true});

  /// Serializes the graph into a structured, JSON-compatible map.
  Map<String, Object?> toJson();
}

/// Immutable point-in-time snapshot implementation of [CircuitIntrospection].
///
/// Retains only the immutable [CircuitGraphView] for topology queries so live
/// singleton instances managed by the [Circuit] are not pinned by a snapshot.
final class _CircuitIntrospectionSnapshot._({
  required final CircuitGraphView _graph,
  required final List<WireDescriptor> _wires,
  required final Map<int, List<WireDescriptor>> _waves,
  required final int _maxWaveLevel,
  required final List<WireKey> _topologicalOrder,
}) implements CircuitIntrospection {
  static final RegExp _invalidIdChars = RegExp(r'[^a-zA-Z0-9_]');

  factory fromCircuit(Circuit circuit) {
    final graph = circuit.graph;
    final levels = graph.levels;
    final maxLevel = graph.maxLevel;

    final descriptors = <WireDescriptor>[];
    for (final wire in graph.wireMap.values) {
      final (isAsync, isAction) = switch (wire) {
        Wire<Object?>() => (false, false),
        AsyncWire<Object?>() => (true, false),
        TriggerWire<CircuitAction>() => (false, true),
      };
      descriptors.add(
        WireDescriptor(
          key: wire.key,
          dependencies: wire.dependencies,
          isAsync: isAsync,
          isAction: isAction,
          topologicalLevel: levels[wire.key]!,
          isInitialized: circuit.isKeyInitialized(wire.key),
        ),
      );
    }

    final List<WireDescriptor> frozenWires = .unmodifiable(descriptors);
    final Map<int, List<WireDescriptor>> frozenWaves;
    if (descriptors.isEmpty || maxLevel < 0) {
      frozenWaves = const {};
    } else {
      final buckets = List.generate(
        maxLevel + 1,
        (_) => <WireDescriptor>[],
        growable: false,
      );
      for (final descriptor in descriptors) {
        buckets[descriptor.topologicalLevel].add(descriptor);
      }
      frozenWaves = .unmodifiable({
        for (var i = 0; i <= maxLevel; i++)
          i: List<WireDescriptor>.unmodifiable(buckets[i]),
      });
    }

    return ._(
      graph: graph,
      wires: frozenWires,
      waves: frozenWaves,
      maxWaveLevel: maxLevel,
      topologicalOrder: graph.topologicalOrder,
    );
  }

  @override
  List<WireDescriptor> get wires => _wires;

  @override
  Map<int, List<WireDescriptor>> get waves => _waves;

  @override
  int get maxWaveLevel => _maxWaveLevel;

  @override
  List<WireKey> get topologicalOrder => _topologicalOrder;

  @override
  Set<WireKey> dependenciesOf(WireKey key, {bool transitive = false}) =>
      _graph.dependenciesOf(key, transitive: transitive);

  @override
  Set<WireKey> dependentsOf(WireKey key, {bool transitive = false}) =>
      _graph.dependentsOf(key, transitive: transitive);

  static String _escapeMermaidLabel(String label) => label
      .replaceAll('"', '#quot;')
      .replaceAll('\r\n', ' ')
      .replaceAll('\r', ' ')
      .replaceAll('\n', ' ')
      .replaceAll('[', '&#91;')
      .replaceAll(']', '&#93;');

  @override
  String toMermaid({bool showStatus = true, bool groupByWave = true}) {
    final buffer = StringBuffer()..writeln('flowchart TD');

    if (_wires.isEmpty) {
      return buffer.toString().trimRight();
    }

    // Assign collision-free deterministic IDs in topological order so keys
    // whose sanitized names collide receive stable numeric suffixes (_2, _3...).
    final nodeIds = <WireKey, String>{};
    final labels = <WireKey, String>{};
    final usedIds = <String>{};
    for (final key in _topologicalOrder) {
      final formatted = formatWireKey(key);
      labels[key] = _escapeMermaidLabel(formatted);
      final base = 'wire_${formatted.replaceAll(_invalidIdChars, '_')}';
      var candidate = base;
      var suffix = 2;
      while (!usedIds.add(candidate)) {
        candidate = '${base}_$suffix';
        suffix++;
      }
      nodeIds[key] = candidate;
    }

    void writeNode(WireDescriptor descriptor, {String indent = '  '}) {
      final id = nodeIds[descriptor.key]!;
      final label = labels[descriptor.key]!;
      if (descriptor.isAction) {
        buffer.writeln('$indent$id(["$label"])');
      } else {
        buffer.writeln('$indent$id["$label"]');
      }
    }

    if (groupByWave) {
      for (var i = 0; i <= _maxWaveLevel; i++) {
        final levelWires = _waves[i];
        if (levelWires == null || levelWires.isEmpty) continue;
        buffer.writeln('  subgraph wave_$i ["Wave $i"]');
        for (final descriptor in levelWires) {
          writeNode(descriptor, indent: '    ');
        }
        buffer.writeln('  end');
      }
    } else {
      for (final descriptor in _wires) {
        writeNode(descriptor);
      }
    }

    final emittedEdges = <(WireKey, WireKey)>{};
    for (final descriptor in _wires) {
      final consumerId = nodeIds[descriptor.key]!;
      for (final depKey in descriptor.dependencies) {
        if (emittedEdges.add((depKey, descriptor.key))) {
          final depId = nodeIds[depKey]!;
          buffer.writeln('  $depId --> $consumerId');
        }
      }
    }

    if (showStatus) {
      buffer.writeln(
        '  classDef initialized fill:#d4edda,stroke:#28a745,stroke-width:2px;',
      );
      buffer.writeln(
        '  classDef uninitialized fill:#fff3cd,stroke:#ffc107,stroke-width:2px;',
      );
      final hasActions = _wires.any((w) => w.isAction);
      if (hasActions) {
        buffer.writeln(
          '  classDef actionInitialized fill:#d1f2eb,stroke:#0d9488,stroke-width:2px;',
        );
        buffer.writeln(
          '  classDef actionUninitialized fill:#f0fdfa,stroke:#0d9488,stroke-width:2px,stroke-dasharray: 5 5;',
        );
      }

      for (final descriptor in _wires) {
        final id = nodeIds[descriptor.key]!;
        final statusClass = switch ((
          descriptor.isAction,
          descriptor.isInitialized,
        )) {
          (true, true) => 'actionInitialized',
          (true, false) => 'actionUninitialized',
          (false, true) => 'initialized',
          (false, false) => 'uninitialized',
        };
        buffer.writeln('  class $id $statusClass;');
      }
    }

    return buffer.toString().trimRight();
  }

  @override
  Map<String, Object?> toJson() => {
    'wires': _wires.map((w) => w.toJson()).toList(),
    'waves': {
      for (final MapEntry(:key, :value) in _waves.entries)
        key.toString(): value.map((w) => w.toJson()).toList(),
    },
    'maxWaveLevel': _maxWaveLevel,
    'topologicalOrder': _topologicalOrder.map(formatWireKey).toList(),
  };
}
