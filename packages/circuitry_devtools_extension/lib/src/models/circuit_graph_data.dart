import 'dart:collection';
import 'dart:math' as math;

import 'package:circuitry_devtools_extension/src/models/wire_node.dart';

/// Immutable model capturing the complete Directed Acyclic Graph (DAG) structure,
/// topological wave grouping, and runtime status of an inspected [Circuit].
final class CircuitGraphData({
  /// Unique circuit identifier.
  required final String id,

  /// Optional debug tag or scope identifier.
  final String? debugTag,

  /// Whether this circuit has been disposed.
  required final bool isDisposed,

  /// Total number of wires registered in this circuit.
  required final int wireCount,

  /// All wires registered in the circuit.
  required List<WireNode> wires,

  /// Wires grouped by their topological resolution wave level.
  required Map<int, List<WireNode>> waves,

  /// The highest wave level (depth) in this circuit DAG.
  required final int maxWaveLevel,

  /// Full deterministic topological resolution order of wire keys.
  required List<String> topologicalOrder,
}) {
  this
    : wires = .unmodifiable(wires),
      waves = .unmodifiable(
        waves.map((k, v) => MapEntry(k, List<WireNode>.unmodifiable(v))),
      ),
      topologicalOrder = .unmodifiable(topologicalOrder),
      _nodeMap = .unmodifiable({for (final w in wires) w.key: w}),
      _reverseDependencies = _computeReverseDependencies(wires);

  static final RegExp _invalidIdChars = RegExp(r'[^a-zA-Z0-9_]');
  static const int _svgMaxLabelChars = 19;
  static const int _svgMaxSubtitleChars = 23;

  final List<WireNode> wires;
  final Map<int, List<WireNode>> waves;
  final List<String> topologicalOrder;
  final Map<String, WireNode> _nodeMap;
  final Map<String, Set<String>> _reverseDependencies;
  final Map<String, Set<String>> _directDependenciesCache = {};
  final Map<String, Set<String>> _transitiveDependenciesCache = {};
  final Map<String, Set<String>> _transitiveDependentsCache = {};
  Set<String>? _cachedCriticalPath;
  Set<(String, String)>? _cachedCriticalPathEdges;

  /// Whether any wire in this graph has a recorded initialization duration.
  bool get hasMeasuredDurations => wires.any((w) => w.durationMs != null);

  /// Fast lookup of a wire node by its formatted key.
  WireNode? findNode(String key) => _nodeMap[key];

  static Map<String, Set<String>> _computeReverseDependencies(
    List<WireNode> wires,
  ) {
    final reverse = <String, Set<String>>{
      for (final w in wires) w.key: <String>{},
    };
    for (final wire in wires) {
      for (final dep in wire.dependencies) {
        reverse.putIfAbsent(dep, () => <String>{}).add(wire.key);
      }
    }
    return .unmodifiable(
      reverse.map((k, v) => MapEntry(k, Set<String>.unmodifiable(v))),
    );
  }

  /// Returns upstream dependencies required by [key].
  Set<String> dependenciesOf(String key, {bool transitive = false}) {
    final node = _nodeMap[key];
    if (node == null) return const <String>{};
    if (!transitive) {
      return _directDependenciesCache[key] ??= Set<String>.unmodifiable(
        node.dependencies,
      );
    }

    return _transitiveDependenciesCache[key] ??= _traverseTransitive(
      node.dependencies,
      (k) => _nodeMap[k]?.dependencies,
    );
  }

  /// Returns downstream dependents that rely on [key].
  Set<String> dependentsOf(String key, {bool transitive = false}) {
    final direct = _reverseDependencies[key] ?? const <String>{};
    if (!transitive) return direct;

    return _transitiveDependentsCache[key] ??= _traverseTransitive(
      direct,
      (k) => _reverseDependencies[k],
    );
  }

  Set<String> _traverseTransitive(
    Iterable<String> roots,
    Iterable<String>? Function(String key) getNeighbors,
  ) {
    final visited = <String>{};
    final Queue<String> queue = .new()..addAll(roots);

    while (queue.isNotEmpty) {
      final current = queue.removeFirst();
      if (visited.add(current)) {
        final neighbors = getNeighbors(current);
        if (neighbors != null) {
          queue.addAll(neighbors);
        }
      }
    }
    return Set<String>.unmodifiable(visited);
  }

  void _ensureCriticalPathComputed() {
    if (_cachedCriticalPath != null && _cachedCriticalPathEdges != null) {
      return;
    }
    if (wires.isEmpty) {
      _cachedCriticalPath = const <String>{};
      _cachedCriticalPathEdges = const <(String, String)>{};
      return;
    }

    final seen = <String>{};
    final order = <String>[];
    for (final key in topologicalOrder) {
      if (_nodeMap.containsKey(key) && seen.add(key)) {
        order.add(key);
      }
    }
    for (final wire in wires) {
      if (seen.add(wire.key)) {
        order.add(wire.key);
      }
    }

    // Weight each node by its own effectiveDurationMs along the DAG.
    final bestDist = <String, int>{};
    final pred = <String, String?>{};
    for (final key in order) {
      final node = _nodeMap[key]!;
      int? bestPredDist;
      String? bestPred;
      for (final dep in node.dependencies) {
        final depDist = bestDist[dep];
        if (depDist == null) continue;
        if (bestPredDist == null || depDist > bestPredDist) {
          bestPredDist = depDist;
          bestPred = dep;
        }
      }
      bestDist[key] = (bestPredDist ?? 0) + node.effectiveDurationMs;
      pred[key] = bestPred;
    }

    var maxKey = order.first;
    var maxVal = bestDist[maxKey] ?? 0;
    for (final key in order.skip(1)) {
      final val = bestDist[key] ?? 0;
      if (val > maxVal) {
        maxVal = val;
        maxKey = key;
      }
    }

    final path = <String>{};
    final edges = <(String, String)>{};
    String? curr = maxKey;
    while (curr != null && path.add(curr)) {
      final parent = pred[curr];
      if (parent != null && !path.contains(parent)) {
        edges.add((parent, curr));
      }
      curr = parent;
    }

    _cachedCriticalPath = .unmodifiable(path);
    _cachedCriticalPathEdges = .unmodifiable(edges);
  }

  /// Computes the critical path of the DAG (chain with the highest cumulative duration).
  Set<String> computeCriticalPath() {
    _ensureCriticalPathComputed();
    return _cachedCriticalPath!;
  }

  /// Computes the exact `(parentKey, childKey)` edges along the critical path.
  Set<(String, String)> computeCriticalPathEdges() {
    _ensureCriticalPathComputed();
    return _cachedCriticalPathEdges!;
  }

  static String _escapeMermaidLabel(String label) => label
      .replaceAll('"', '#quot;')
      .replaceAll('\r\n', ' ')
      .replaceAll('\r', ' ')
      .replaceAll('\n', ' ')
      .replaceAll('[', '&#91;')
      .replaceAll(']', '&#93;');

  static String _escapeXml(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');

  static String _truncateText(String text, int maxChars) =>
      text.length <= maxChars ? text : '${text.substring(0, maxChars - 1)}…';

  /// Generates a valid Mermaid flowchart diagram representing this circuit.
  String toMermaid({bool showStatus = true, bool groupByWave = true}) {
    final buffer = StringBuffer()..writeln('flowchart TD');
    if (wires.isEmpty) return buffer.toString().trimRight();

    // Assign collision-free deterministic IDs in topological order, then cover
    // any remaining wire keys or dependency references missing from it.
    final nodeIds = <String, String>{};
    final labels = <String, String>{};
    final usedIds = <String>{};

    String registerId(String key) {
      final existing = nodeIds[key];
      if (existing != null) return existing;
      labels[key] = _escapeMermaidLabel(key);
      final base = 'wire_${key.replaceAll(_invalidIdChars, '_')}';
      var candidate = base;
      var suffix = 2;
      while (!usedIds.add(candidate)) {
        candidate = '${base}_$suffix';
        suffix++;
      }
      return nodeIds[key] = candidate;
    }

    for (final key in topologicalOrder) {
      if (_nodeMap.containsKey(key)) {
        registerId(key);
      }
    }
    for (final wire in wires) {
      registerId(wire.key);
    }
    for (final wire in wires) {
      for (final dep in wire.dependencies) {
        registerId(dep);
      }
    }

    void writeNode(WireNode wire, {String indent = '  '}) {
      final id = nodeIds[wire.key]!;
      final label = labels[wire.key]!;
      final node = wire.isAction ? '$id(["$label"])' : '$id["$label"]';
      buffer.writeln('$indent$node');
    }

    if (groupByWave) {
      for (var i = 0; i <= maxWaveLevel; i++) {
        final levelWires = waves[i] ?? const [];
        if (levelWires.isEmpty) continue;
        buffer.writeln('  subgraph wave_$i ["Wave $i"]');
        for (final wire in levelWires) {
          writeNode(wire, indent: '    ');
        }
        buffer.writeln('  end');
      }
    } else {
      for (final wire in wires) {
        writeNode(wire);
      }
    }

    final emittedEdges = <(String, String)>{};
    for (final wire in wires) {
      final consumerId = nodeIds[wire.key]!;
      for (final dep in wire.dependencies) {
        if (emittedEdges.add((dep, wire.key))) {
          final depId = nodeIds[dep]!;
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
      final hasActions = wires.any((w) => w.isAction);
      if (hasActions) {
        buffer.writeln(
          '  classDef actionInitialized fill:#d1f2eb,stroke:#0d9488,stroke-width:2px;',
        );
        buffer.writeln(
          '  classDef actionUninitialized fill:#f0fdfa,stroke:#0d9488,stroke-width:2px,stroke-dasharray: 5 5;',
        );
      }
      for (final wire in wires) {
        final id = nodeIds[wire.key]!;
        final statusClass = switch ((wire.isAction, wire.isInitialized)) {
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

  /// Generates an SVG representation of the dependency graph.
  String toSvg() {
    const colWidth = 220.0;
    const rowHeight = 70.0;
    final totalWidth = math.max(0, maxWaveLevel + 1) * colWidth + 80.0;
    final maxPerWave = waves.values
        .map((l) => l.length)
        .fold(0, (a, b) => a > b ? a : b);
    final totalHeight = maxPerWave * rowHeight + 120.0;

    final buffer = StringBuffer();
    buffer.writeln(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $totalWidth $totalHeight" width="$totalWidth" height="$totalHeight">',
    );
    buffer.writeln('  <style>');
    buffer.writeln('    .node { rx: 8; stroke-width: 2; }');
    buffer.writeln(
      '    .text { font-family: monospace; font-size: 12px; fill: #ffffff; }',
    );
    buffer.writeln(
      '    .subtext { font-family: monospace; font-size: 10px; fill: #a0a0a0; }',
    );
    buffer.writeln(
      '    .edge { stroke: #555555; stroke-width: 1.5; fill: none; }',
    );
    buffer.writeln('  </style>');

    final positions = <String, (double, double)>{};

    for (var level = 0; level <= maxWaveLevel; level++) {
      final waveWires = waves[level] ?? const [];
      final x = 40.0 + level * colWidth;
      for (var row = 0; row < waveWires.length; row++) {
        final y = 60.0 + row * rowHeight;
        positions[waveWires[row].key] = (x, y);
      }
    }

    // Draw edges
    for (final wire in wires) {
      final target = positions[wire.key];
      if (target == null) continue;
      for (final dep in wire.dependencies) {
        final source = positions[dep];
        if (source == null) continue;
        final sx = source.$1 + 160.0;
        final sy = source.$2 + 20.0;
        final tx = target.$1;
        final ty = target.$2 + 20.0;
        final mx = (sx + tx) / 2;
        buffer.writeln(
          '  <path d="M $sx $sy C $mx $sy, $mx $ty, $tx $ty" class="edge" />',
        );
      }
    }

    // Draw nodes
    for (final wire in wires) {
      final pos = positions[wire.key];
      if (pos == null) continue;
      final x = pos.$1;
      final y = pos.$2;
      final (fillColor, strokeColor) = switch ((
        wire.hasFailed,
        wire.isResolving,
        wire.isAction,
        wire.isInitialized,
      )) {
        (true, _, _, _) => ('#3d1d20', '#dc3545'),
        (_, true, _, _) => ('#3d3118', '#ffc107'),
        (_, _, true, true) => ('#133834', '#0d9488'),
        (_, _, true, false) => ('#1b2e2c', '#0d9488'),
        (_, _, false, true) => ('#1e3a24', '#28a745'),
        (_, _, false, false) => ('#2d2d3a', '#6366f1'),
      };
      final dashAttr = wire.isAction && !wire.isInitialized
          ? ' stroke-dasharray="5 3"'
          : '';
      final escapedKey = _escapeXml(wire.key);
      final escapedLabel = _escapeXml(
        _truncateText(wire.typeName, _svgMaxLabelChars),
      );
      final rawSubtitle = wire.tag != null
          ? '#${wire.tag}'
          : (wire.isAsync ? 'async' : (wire.isAction ? 'action' : 'lazy'));
      final escapedSubtitle = _escapeXml(
        _truncateText(rawSubtitle, _svgMaxSubtitleChars),
      );

      buffer.writeln('  <g>');
      buffer.writeln('    <title>$escapedKey</title>');
      buffer.writeln(
        '    <rect x="$x" y="$y" width="160" height="42" class="node" fill="$fillColor" stroke="$strokeColor"$dashAttr />',
      );
      buffer.writeln(
        '    <text x="${x + 10}" y="${y + 18}" class="text">$escapedLabel</text>',
      );
      buffer.writeln(
        '    <text x="${x + 10}" y="${y + 32}" class="subtext">$escapedSubtitle</text>',
      );
      buffer.writeln('  </g>');
    }

    buffer.writeln('</svg>');
    return buffer.toString();
  }

  /// Serializes this [CircuitGraphData] to a JSON-compatible map.
  Map<String, Object?> toJson() => {
    'id': id,
    'debugTag': ?debugTag,
    'isDisposed': isDisposed,
    'wireCount': wireCount,
    'maxWaveLevel': maxWaveLevel,
    'topologicalOrder': topologicalOrder,
    'wires': [for (final wire in wires) wire.toJson()],
    'waves': {
      for (final entry in waves.entries)
        '${entry.key}': [for (final wire in entry.value) wire.toJson()],
    },
  };

  static Map<String, Object?> _asStringKeyMap(Object? raw, String context) {
    if (raw is Map<String, Object?>) return raw;
    if (raw is Map<Object?, Object?>) {
      final result = <String, Object?>{};
      for (final MapEntry(:key, :value) in raw.entries) {
        if (key is! String) {
          throw FormatException(
            'Expected String key in $context, got ${key.runtimeType}: $key',
          );
        }
        result[key] = value;
      }
      return result;
    }
    throw FormatException(
      'Expected Map for $context, got ${raw.runtimeType}: $raw',
    );
  }

  static WireNode _parseWireNode(Object? raw) =>
      WireNode.fromJson(_asStringKeyMap(raw, 'wire node'));

  /// Parses a [CircuitGraphData] from a JSON map returned by `ext.circuitry.getCircuitGraph`.
  factory fromJson(Map<String, Object?> json) {
    if (json case {
      'id': final String id,
      'isDisposed': final bool isDisposed,
      'wireCount': final num wireCount,
      'maxWaveLevel': final num maxWaveLevel,
      'wires': final List<Object?> rawWires,
      'topologicalOrder': final List<Object?> rawTopological,
    }) {
      final debugTag = switch (json['debugTag']) {
        final String s => s,
        _ => null,
      };
      final wires = [for (final raw in rawWires) _parseWireNode(raw)];
      final waves = <int, List<WireNode>>{};
      if (json['waves'] case final Map<Object?, Object?> rawWaves) {
        for (final MapEntry(:key, :value) in rawWaves.entries) {
          if (int.tryParse('$key') case final int level) {
            if (value case final List<Object?> rawWaveList) {
              waves[level] = [
                for (final raw in rawWaveList) _parseWireNode(raw),
              ];
            }
          }
        }
      }
      final topologicalOrder = [for (final item in rawTopological) '$item'];

      return CircuitGraphData(
        id: id,
        debugTag: debugTag,
        isDisposed: isDisposed,
        wireCount: wireCount.toInt(),
        wires: wires,
        waves: waves,
        maxWaveLevel: maxWaveLevel.toInt(),
        topologicalOrder: topologicalOrder,
      );
    }
    throw FormatException('Invalid circuit graph data schema: $json');
  }
}
