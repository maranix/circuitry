import 'package:circuitry_devtools_extension/src/controllers/circuitry_devtools_controller.dart';
import 'package:circuitry_devtools_extension/src/models/circuit_graph_data.dart';
import 'package:circuitry_devtools_extension/src/models/wire_node.dart';
import 'package:devtools_app_shared/ui.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Center workspace visualizing the Directed Acyclic Graph (DAG) with topological wave columns,
/// smooth cubic Bézier splines, status styling, and dependency illumination.
class const DagCanvas({
  super.key,
  required final CircuitryDevToolsController controller,
}) extends StatefulWidget {
  @override
  State<DagCanvas> createState() => _DagCanvasState();
}

class _DagCanvasState extends State<DagCanvas> {
  final TransformationController _transformationController =
      TransformationController();

  static const double columnWidth = 230.0;
  static const double nodeWidth = 175.0;
  static const double nodeHeight = 56.0;
  static const double verticalSpacing = 28.0;
  static const double padding = 32.0;

  CircuitGraphData? _lastGraph;
  _DagCanvasLayout? _cachedLayout;

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  _DagCanvasLayout _getOrCreateLayout(CircuitGraphData graph) {
    if (_lastGraph == graph && _cachedLayout != null) {
      return _cachedLayout!;
    }
    _lastGraph = graph;
    return _cachedLayout = .calculate(
      graph: graph,
      columnWidth: columnWidth,
      nodeWidth: nodeWidth,
      nodeHeight: nodeHeight,
      verticalSpacing: verticalSpacing,
      padding: padding,
    );
  }

  void _resetZoom() {
    _transformationController.value = Matrix4.identity();
  }

  void _zoomIn() {
    final current = _transformationController.value;
    _transformationController.value = current.clone()
      ..scaleByDouble(1.2, 1.2, 1.0, 1.0);
  }

  void _zoomOut() {
    final current = _transformationController.value;
    _transformationController.value = current.clone()
      ..scaleByDouble(0.8, 0.8, 1.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final graph = widget.controller.graphData;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (graph == null) {
      return Center(
        child: Text(
          'Select a circuit to view its DAG topology.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    if (graph.wires.isEmpty) {
      return Center(
        child: Text(
          'This circuit has no registered wires.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    final layout = _getOrCreateLayout(graph);
    final positions = layout.positions;

    return Stack(
      children: [
        RepaintBoundary(
          child: InteractiveViewer(
            transformationController: _transformationController,
            constrained: false,
            boundaryMargin: const .all(400.0),
            minScale: 0.2,
            maxScale: 2.5,
            child: SizedBox(
              width: layout.canvasWidth,
              height: layout.canvasHeight,
              child: Stack(
                clipBehavior: .none,
                children: [
                  // Smooth Bézier Spline Edges
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _DagEdgesPainter(
                          layout: layout,
                          selectedKey: widget.controller.selectedWire?.key,
                          dependencies:
                              widget.controller.highlightedDependencies,
                          dependents: widget.controller.highlightedDependents,
                          criticalPathEdges:
                              widget.controller.criticalPathEdges,
                          visibleKeys: widget.controller.visibleWireKeys,
                          isDark: theme.brightness == .dark,
                        ),
                      ),
                    ),
                  ),

                  // Nodes
                  for (final wire in graph.wires)
                    if (positions.containsKey(wire.key))
                      Positioned(
                        left: positions[wire.key]!.dx,
                        top: positions[wire.key]!.dy,
                        child: _buildNodeCard(wire, theme),
                      ),
                ],
              ),
            ),
          ),
        ),

        // Zoom Controls Overlay using DevToolsButton and RoundedOutlinedBorder
        Positioned(
          right: defaultSpacing,
          bottom: defaultSpacing,
          child: RoundedOutlinedBorder(
            clip: true,
            child: Container(
              color: colorScheme.surface,
              padding: const .all(borderPadding),
              child: Row(
                mainAxisSize: .min,
                children: [
                  DevToolsButton(
                    icon: Icons.add,
                    tooltip: 'Zoom In',
                    outlined: false,
                    onPressed: _zoomIn,
                  ),
                  DevToolsButton(
                    icon: Icons.remove,
                    tooltip: 'Zoom Out',
                    outlined: false,
                    onPressed: _zoomOut,
                  ),
                  DevToolsButton(
                    icon: Icons.center_focus_strong,
                    tooltip: 'Reset Zoom (100%)',
                    outlined: false,
                    onPressed: _resetZoom,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNodeCard(WireNode wire, ThemeData theme) {
    final controller = widget.controller;
    final isSelected = controller.selectedWire?.key == wire.key;
    final isDependency = controller.highlightedDependencies.contains(wire.key);
    final isDependent = controller.highlightedDependents.contains(wire.key);
    final isCritical =
        controller.highlightCriticalPath &&
        controller.computedCriticalPath.contains(wire.key);

    final isVisible = controller.visibleWireKeys.contains(wire.key);
    final isDimmed =
        !isVisible ||
        (controller.selectedWire != null &&
            !isSelected &&
            !isDependency &&
            !isDependent);

    final (accentColor, bgColor) = _resolveNodeTheme(wire, theme);
    final kindLabel = wire.isAction
        ? 'action'
        : (wire.isAsync ? 'async' : 'lazy');
    final statusLabel = wire.isInitialized
        ? 'Ready'
        : (wire.hasFailed
              ? 'Failed'
              : (wire.isResolving ? 'Resolving...' : 'Sleeping'));
    final semanticLabel = [
      wire.typeName,
      if (wire.tag != null) 'tag ${wire.tag}',
      kindLabel,
      statusLabel,
      'Wave ${wire.topologicalLevel}',
      if (wire.durationMs != null) '${wire.durationMs} ms',
      if (isCritical) 'critical path',
    ].join(', ');

    return Semantics(
      button: true,
      selected: isSelected,
      label: semanticLabel,
      excludeSemantics: true,
      child: Opacity(
        opacity: isDimmed ? 0.28 : 1.0,
        child: InkWell(
          onTap: () => controller.selectWire(wire),
          splashFactory: InkRipple.splashFactory,
          borderRadius: const .all(.circular(8)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: nodeWidth,
              maxWidth: nodeWidth,
              minHeight: nodeHeight,
            ),
            child: Container(
              padding: const .symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? theme.colorScheme.primaryContainer.withValues(alpha: 0.5)
                    : bgColor,
                borderRadius: const .all(.circular(8)),
                border: Border.all(
                  color: isSelected
                      ? theme.colorScheme.primary
                      : (isDependency
                            ? Colors.lightBlue
                            : (isDependent
                                  ? Colors.purpleAccent
                                  : (isCritical ? Colors.amber : accentColor))),
                  width: isSelected || isDependency || isDependent || isCritical
                      ? 2.0
                      : 1.0,
                ),
                boxShadow: isSelected || isCritical
                    ? [
                        BoxShadow(
                          color:
                              (isSelected
                                      ? theme.colorScheme.primary
                                      : Colors.amber)
                                  .withValues(alpha: 0.25),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ]
                    : null,
              ),
              child: Column(
                mainAxisSize: .min,
                crossAxisAlignment: .start,
                mainAxisAlignment: .center,
                children: [
                  Row(
                    children: [
                      Icon(
                        _resolveNodeIcon(wire),
                        size: 14,
                        color: accentColor,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          wire.typeName,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: .w600,
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: .ellipsis,
                        ),
                      ),
                      if (wire.durationMs != null) ...[
                        const SizedBox(width: 4),
                        Text(
                          '${wire.durationMs}ms',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 9,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisAlignment: .spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          mainAxisSize: .min,
                          children: [
                            Container(
                              padding: const .symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: accentColor.withValues(alpha: 0.14),
                                borderRadius: const .all(.circular(3)),
                              ),
                              child: Text(
                                kindLabel,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: accentColor,
                                  fontSize: 9,
                                  fontWeight: .w600,
                                ),
                              ),
                            ),
                            if (wire.tag != null) ...[
                              const SizedBox(width: 4),
                              Flexible(
                                child: Tooltip(
                                  message: '#${wire.tag}',
                                  child: Container(
                                    padding: const .symmetric(
                                      horizontal: 4,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: theme
                                          .colorScheme
                                          .secondaryContainer
                                          .withValues(alpha: 0.6),
                                      borderRadius: const .all(.circular(3)),
                                    ),
                                    child: Text(
                                      '#${wire.tag}',
                                      maxLines: 1,
                                      overflow: .ellipsis,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSecondaryContainer,
                                            fontSize: 9,
                                            fontWeight: .w600,
                                          ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        statusLabel,
                        maxLines: 1,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: accentColor,
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  (Color, Color) _resolveNodeTheme(WireNode wire, ThemeData theme) {
    final isDark = theme.brightness == .dark;

    if (wire.hasFailed) {
      return (
        isDark ? Colors.red.shade300 : Colors.red.shade700,
        isDark ? const Color(0xFF3B1E1E) : Colors.red.shade50,
      );
    }
    if (wire.isResolving) {
      return (
        isDark ? Colors.amber.shade300 : Colors.amber.shade800,
        isDark ? const Color(0xFF3B331E) : Colors.amber.shade50,
      );
    }
    if (wire.isInitialized) {
      return (
        isDark ? Colors.green.shade300 : Colors.green.shade700,
        isDark ? const Color(0xFF1E3B24) : Colors.green.shade50,
      );
    }
    if (wire.isAction) {
      return (
        isDark ? Colors.teal.shade300 : Colors.teal.shade700,
        isDark
            ? const Color(0xFF1E333B)
            : Colors.teal.shade50.withValues(alpha: 0.5),
      );
    }
    // Unresolved Lazy
    return (
      isDark ? Colors.indigo.shade200 : Colors.indigo.shade400,
      isDark
          ? const Color(0xFF23253A)
          : Colors.indigo.shade50.withValues(alpha: 0.4),
    );
  }

  IconData _resolveNodeIcon(WireNode wire) {
    if (wire.hasFailed) return Icons.error_outline;
    if (wire.isResolving) return Icons.hourglass_top;
    if (wire.isInitialized) return Icons.check_circle_outline;
    if (wire.isAction) return Icons.play_circle_outline;
    return wire.isAsync ? Icons.cloud_queue : Icons.nightlight_outlined;
  }
}

class const _CachedEdge({
  required final String sourceKey,
  required final String targetKey,
  required final Path path,
});

class const _DagCanvasLayout({
  required final Map<String, Offset> positions,
  required final double canvasWidth,
  required final double canvasHeight,
  required final List<_CachedEdge> edges,
  required final Path allEdgesCombinedPath,
}) {
  factory calculate({
    required CircuitGraphData graph,
    required double columnWidth,
    required double nodeWidth,
    required double nodeHeight,
    required double verticalSpacing,
    required double padding,
  }) {
    final positions = <String, Offset>{};
    var maxRowCount = 0;

    for (var level = 0; level <= graph.maxWaveLevel; level++) {
      final waveWires = graph.waves[level] ?? const [];
      if (waveWires.length > maxRowCount) {
        maxRowCount = waveWires.length;
      }
      final x = padding + level * columnWidth;
      for (var row = 0; row < waveWires.length; row++) {
        final y = padding + row * (nodeHeight + verticalSpacing);
        positions[waveWires[row].key] = Offset(x, y);
      }
    }

    final waveColumns = graph.maxWaveLevel < 0 ? 0 : graph.maxWaveLevel + 1;
    final canvasWidth = padding * 2 + waveColumns * columnWidth;
    final canvasHeight =
        padding * 2 + maxRowCount * (nodeHeight + verticalSpacing) + 60.0;

    final edges = <_CachedEdge>[];
    final combinedPath = Path();

    for (final wire in graph.wires) {
      final targetPos = positions[wire.key];
      if (targetPos == null) continue;

      for (final depKey in wire.dependencies) {
        final sourcePos = positions[depKey];
        if (sourcePos == null) continue;

        final sx = sourcePos.dx + nodeWidth;
        final sy = sourcePos.dy + nodeHeight / 2;
        final tx = targetPos.dx;
        final ty = targetPos.dy + nodeHeight / 2;
        final mx = (sx + tx) / 2;

        final edgePath = Path()
          ..moveTo(sx, sy)
          ..cubicTo(mx, sy, mx, ty, tx, ty);

        combinedPath.moveTo(sx, sy);
        combinedPath.cubicTo(mx, sy, mx, ty, tx, ty);

        edges.add(
          _CachedEdge(sourceKey: depKey, targetKey: wire.key, path: edgePath),
        );
      }
    }

    return _DagCanvasLayout(
      positions: positions,
      canvasWidth: canvasWidth,
      canvasHeight: canvasHeight,
      edges: edges,
      allEdgesCombinedPath: combinedPath,
    );
  }
}

class const _DagEdgesPainter({
  required final _DagCanvasLayout layout,
  required final String? selectedKey,
  required final Set<String> dependencies,
  required final Set<String> dependents,
  required final Set<(String, String)> criticalPathEdges,
  required final Set<String> visibleKeys,
  required final bool isDark,
}) extends CustomPainter {
  static final Paint _defaultDarkPaint = Paint()
    ..color = const Color(0xFF606060)
    ..strokeWidth = 1.2
    ..style = .stroke;

  static final Paint _defaultLightPaint = Paint()
    ..color = const Color(0xFFB0B0B0)
    ..strokeWidth = 1.2
    ..style = .stroke;

  static final Paint _selectedDepPaint = Paint()
    ..color = Colors.lightBlue
    ..strokeWidth = 2.4
    ..style = .stroke;

  static final Paint _selectedDependentPaint = Paint()
    ..color = Colors.purpleAccent
    ..strokeWidth = 2.4
    ..style = .stroke;

  static final Paint _criticalPaint = Paint()
    ..color = Colors.amber
    ..strokeWidth = 2.0
    ..style = .stroke;

  static final Paint _dimmedDarkPaint = Paint()
    ..color = const Color(0xFF404040)
    ..strokeWidth = 1.0
    ..style = .stroke;

  static final Paint _dimmedLightPaint = Paint()
    ..color = const Color(0xFFD0D0D0)
    ..strokeWidth = 1.0
    ..style = .stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final allVisible = visibleKeys.length == layout.positions.length;
    final defaultPaint = isDark ? _defaultDarkPaint : _defaultLightPaint;

    if (selectedKey == null && criticalPathEdges.isEmpty && allVisible) {
      // FAST PATH: All edges styled identically - draw everything in a single draw call.
      canvas.drawPath(layout.allEdgesCombinedPath, defaultPaint);
      return;
    }

    // Batch edges by style so highlighted paths draw cleanly above dimmed/default edges.
    final dimmedPath = Path();
    final defaultPath = Path();
    final criticalPath = Path();
    final upstreamPath = Path();
    final downstreamPath = Path();
    var hasDimmed = false;
    var hasDefault = false;
    var hasCritical = false;
    var hasUpstream = false;
    var hasDownstream = false;

    for (final edge in layout.edges) {
      final isVisibleEdge =
          allVisible ||
          (visibleKeys.contains(edge.sourceKey) &&
              visibleKeys.contains(edge.targetKey));

      if (!isVisibleEdge) {
        dimmedPath.addPath(edge.path, Offset.zero);
        hasDimmed = true;
        continue;
      }

      final isUpstream =
          selectedKey != null &&
          (edge.targetKey == selectedKey ||
              dependencies.contains(edge.targetKey)) &&
          dependencies.contains(edge.sourceKey);
      final isDownstream =
          selectedKey != null &&
          (edge.sourceKey == selectedKey ||
              dependents.contains(edge.sourceKey)) &&
          dependents.contains(edge.targetKey);
      final isCritical = criticalPathEdges.contains((
        edge.sourceKey,
        edge.targetKey,
      ));

      if (isUpstream) {
        upstreamPath.addPath(edge.path, Offset.zero);
        hasUpstream = true;
      } else if (isDownstream) {
        downstreamPath.addPath(edge.path, Offset.zero);
        hasDownstream = true;
      } else if (isCritical) {
        criticalPath.addPath(edge.path, Offset.zero);
        hasCritical = true;
      } else if (selectedKey == null) {
        defaultPath.addPath(edge.path, Offset.zero);
        hasDefault = true;
      } else {
        dimmedPath.addPath(edge.path, Offset.zero);
        hasDimmed = true;
      }
    }

    if (hasDimmed) {
      canvas.drawPath(
        dimmedPath,
        isDark ? _dimmedDarkPaint : _dimmedLightPaint,
      );
    }
    if (hasDefault) {
      canvas.drawPath(defaultPath, defaultPaint);
    }
    if (hasCritical) {
      canvas.drawPath(criticalPath, _criticalPaint);
    }
    if (hasDownstream) {
      canvas.drawPath(downstreamPath, _selectedDependentPaint);
    }
    if (hasUpstream) {
      canvas.drawPath(upstreamPath, _selectedDepPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _DagEdgesPainter oldDelegate) =>
      oldDelegate.layout != layout ||
      oldDelegate.selectedKey != selectedKey ||
      oldDelegate.isDark != isDark ||
      !setEquals(oldDelegate.dependencies, dependencies) ||
      !setEquals(oldDelegate.dependents, dependents) ||
      !setEquals(oldDelegate.criticalPathEdges, criticalPathEdges) ||
      !setEquals(oldDelegate.visibleKeys, visibleKeys);
}
