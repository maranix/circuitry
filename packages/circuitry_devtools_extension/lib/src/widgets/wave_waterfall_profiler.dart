import 'dart:math' as math;

import 'package:circuitry_devtools_extension/src/controllers/circuitry_devtools_controller.dart';
import 'package:circuitry_devtools_extension/src/models/wire_node.dart';
import 'package:devtools_app_shared/ui.dart';
import 'package:material_ui/material_ui.dart';

/// Gantt-style timeline waterfall profiler visualizing parallel topological wave execution,
/// singleton startup durations, and critical path bottlenecks.
class const WaveWaterfallProfiler({
  super.key,
  required final CircuitryDevToolsController controller,
}) extends StatelessWidget {
  static int _startupDurationMs(WireNode wire) =>
      wire.isAsync || (wire.isInitialized && !wire.isAction)
      ? wire.effectiveDurationMs
      : 0;

  @override
  Widget build(BuildContext context) {
    final graph = controller.graphData;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == .dark;

    if (graph == null) {
      return Center(
        child: Text(
          'Select a circuit to view startup wave waterfall analytics.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    final isEmpty = graph.wires.isEmpty || graph.maxWaveLevel < 0;
    final latencyLabel = graph.hasMeasuredDurations
        ? 'Total Startup Latency'
        : 'Estimated Startup Latency';

    // Compute cumulative startup timeline offsets per wave, excluding lazy wires
    // and actions that do not run during startup.
    final waveDurations = <int, int>{};
    final waveStartOffsets = <int, int>{};
    var currentOffset = 0;

    if (!isEmpty) {
      for (var level = 0; level <= graph.maxWaveLevel; level++) {
        waveStartOffsets[level] = currentOffset;
        final waveWires = graph.waves[level] ?? const [];
        var maxWaveDuration = 0;
        for (final wire in waveWires) {
          final duration = _startupDurationMs(wire);
          if (duration > maxWaveDuration) {
            maxWaveDuration = duration;
          }
        }
        waveDurations[level] = maxWaveDuration;
        currentOffset += maxWaveDuration;
      }
    }

    final totalStartupDuration = currentOffset;
    final timelineScale = math.max(totalStartupDuration, 1);
    final waveCount = isEmpty ? 0 : graph.maxWaveLevel + 1;
    final criticalPath = controller.computedCriticalPath;

    return Column(
      crossAxisAlignment: .stretch,
      children: [
        // Summary Header Cards
        Container(
          padding: const .all(12),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            border: Border(
              bottom: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: .horizontal,
            child: Row(
              mainAxisSize: .min,
              children: [
                _buildMetricCard(
                  latencyLabel,
                  '$totalStartupDuration ms',
                  Icons.timer_outlined,
                  colorScheme.primary,
                  theme,
                ),
                const SizedBox(width: 12),
                _buildMetricCard(
                  'Topological Waves',
                  '$waveCount Waves',
                  Icons.waves,
                  isDark ? Colors.teal.shade300 : Colors.teal.shade700,
                  theme,
                ),
                const SizedBox(width: 12),
                _buildMetricCard(
                  'Async Singletons',
                  '${graph.wires.where((w) => w.isAsync).length}',
                  Icons.cloud_sync_outlined,
                  isDark ? Colors.amber.shade300 : Colors.amber.shade800,
                  theme,
                ),
                if (graph.wires.any((w) => w.isAction)) ...[
                  const SizedBox(width: 12),
                  _buildMetricCard(
                    'Action Triggers',
                    '${graph.wires.where((w) => w.isAction).length}',
                    Icons.play_circle_outline,
                    isDark ? Colors.teal.shade300 : Colors.teal.shade700,
                    theme,
                  ),
                ],
                const SizedBox(width: 12),
                _buildMetricCard(
                  'Critical Path Nodes',
                  '${criticalPath.length}',
                  Icons.trending_up,
                  isDark ? Colors.deepOrange.shade300 : Colors.deepOrange,
                  theme,
                ),
              ],
            ),
          ),
        ),

        // Gantt Chart Waterfall List or Empty State
        Expanded(
          child: isEmpty
              ? Center(
                  child: Text(
                    'This circuit has no registered wires.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const .all(16),
                  itemCount: waveCount,
                  itemBuilder: (context, level) {
                    final waveWires = graph.waves[level] ?? const [];
                    final startOffset = waveStartOffsets[level] ?? 0;
                    final waveDuration = waveDurations[level] ?? 0;

                    return Column(
                      crossAxisAlignment: .start,
                      children: [
                        // Wave Tier Divider
                        Padding(
                          padding: const .symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Text(
                                'Wave $level (starts at ${startOffset}ms, duration ${waveDuration}ms)',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: .bold,
                                  color: colorScheme.primary,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Divider(
                                  color: colorScheme.outlineVariant.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Wire Waterfall Bars
                        for (final wire in waveWires)
                          _buildGanttBar(
                            wire: wire,
                            level: level,
                            waveStart: startOffset,
                            timelineScale: timelineScale,
                            isCritical: criticalPath.contains(wire.key),
                            theme: theme,
                          ),
                        const SizedBox(height: 12),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildGanttBar({
    required WireNode wire,
    required int level,
    required int waveStart,
    required int timelineScale,
    required bool isCritical,
    required ThemeData theme,
  }) {
    final isDark = theme.brightness == .dark;
    final duration = _startupDurationMs(wire);
    final leftPercent = (waveStart / timelineScale).clamp(0.0, 1.0);
    final maxAllowedWidth = math.max(0.01, 1.0 - leftPercent);
    final widthPercent = (duration / timelineScale).clamp(
      0.01,
      maxAllowedWidth,
    );

    final barColor = isCritical
        ? (isDark ? Colors.amber.shade600 : Colors.amber.shade800)
        : (wire.isAction
              ? (isDark ? Colors.teal.shade500 : Colors.teal.shade700)
              : (wire.isAsync
                    ? (isDark ? Colors.blue.shade500 : Colors.blue.shade700)
                    : (isDark
                          ? Colors.indigo.shade400
                          : Colors.indigo.shade600)));
    final barTextColor = ThemeData.estimateBrightnessForColor(barColor) == .dark
        ? Colors.white
        : Colors.black;
    final criticalStarColor = isDark
        ? Colors.amber.shade300
        : Colors.amber.shade800;

    final semanticLabel = [
      wire.key,
      'Wave $level',
      'starts at $waveStart ms',
      '${duration}ms startup duration',
      if (wire.isAction) 'action trigger',
      if (wire.isAsync) 'async',
      if (isCritical) 'critical path',
    ].join(', ');

    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Padding(
        padding: const .symmetric(vertical: 3),
        child: InkWell(
          onTap: () => controller.selectWire(wire),
          borderRadius: const .all(.circular(4)),
          child: Padding(
            padding: const .symmetric(vertical: 2),
            child: Row(
              children: [
                // Wire Label
                SizedBox(
                  width: 200,
                  child: Row(
                    children: [
                      if (isCritical)
                        Padding(
                          padding: const .only(right: 4),
                          child: Icon(
                            Icons.star,
                            size: 12,
                            color: criticalStarColor,
                          ),
                        ),
                      Expanded(
                        child: Text(
                          wire.key,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: isCritical ? .bold : .normal,
                            fontSize: 11,
                          ),
                          maxLines: 1,
                          overflow: .ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),

                // Bar Timeline
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final maxW = constraints.maxWidth;
                      final minBarWidth = math.min(8.0, maxW);
                      final barLeft = (maxW * leftPercent)
                          .clamp(0.0, math.max(0.0, maxW - minBarWidth))
                          .toDouble();
                      final barWidth = math
                          .max(maxW * widthPercent, minBarWidth)
                          .clamp(0.0, math.max(0.0, maxW - barLeft))
                          .toDouble();

                      return Stack(
                        children: [
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerHighest
                                    .withValues(alpha: isDark ? 0.3 : 0.45),
                                borderRadius: const .all(.circular(4)),
                              ),
                            ),
                          ),
                          Padding(
                            padding: .only(left: barLeft),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minWidth: barWidth,
                                maxWidth: barWidth,
                                minHeight: 20,
                              ),
                              child: Container(
                                padding: const .symmetric(horizontal: 6),
                                decoration: BoxDecoration(
                                  color: barColor,
                                  borderRadius: const .all(.circular(4)),
                                  border: isCritical
                                      ? Border.all(
                                          color: barTextColor.withValues(
                                            alpha: 0.7,
                                          ),
                                          width: 1.2,
                                        )
                                      : null,
                                ),
                                alignment: .centerLeft,
                                child: Text(
                                  '${duration}ms',
                                  style: TextStyle(
                                    color: barTextColor,
                                    fontSize: 9,
                                    fontWeight: .bold,
                                  ),
                                  maxLines: 1,
                                  overflow: .fade,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricCard(
    String label,
    String value,
    IconData icon,
    Color accentColor,
    ThemeData theme,
  ) {
    return RoundedOutlinedBorder(
      clip: true,
      child: Container(
        width: 170,
        padding: const .all(denseSpacing),
        color: theme.colorScheme.surfaceContainerLow,
        child: Row(
          children: [
            Icon(icon, size: 20, color: accentColor),
            const SizedBox(width: denseSpacing),
            Expanded(
              child: Column(
                crossAxisAlignment: .start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 10,
                    ),
                    maxLines: 1,
                    overflow: .ellipsis,
                  ),
                  Text(
                    value,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: .bold,
                    ),
                    maxLines: 1,
                    overflow: .ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
