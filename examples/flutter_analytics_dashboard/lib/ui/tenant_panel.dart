import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_analytics_dashboard/actions/query_actions.dart';
import 'package:flutter_analytics_dashboard/scopes/dashboard_scope.dart';
import 'package:flutter_analytics_dashboard/services/analytics_engine.dart';
import 'package:flutter_analytics_dashboard/services/tenant_config.dart';

/// Builds the scoped wire graph for a single tenant analytics panel.
List<CircuitWire> buildTenantWires({
  required TenantId tenantId,
  Duration warmUpDuration = const Duration(milliseconds: 220),
  bool failWarmUp = false,
}) => [
  Wire(
    () => TenantConfig(
      tenantId: tenantId,
      workspaceName: tenantId.displayName,
      clusterId: tenantId.clusterId,
      warmUpDuration: warmUpDuration,
    ),
  ),
  AsyncWire.takes<TenantConfig>().to<AnalyticsEngine>(
    failWarmUp
        ? (config) => Future<AnalyticsEngine>.error(
            StateError('Analytics warm-up failed for ${config.clusterId}'),
          )
        : AnalyticsEngine.warmUp,
    onDispose: (engine) => engine.dispose(),
  ),
  TriggerWire.takes<AnalyticsEngine>().to(RunMetricQueryAction.new),
];

/// Owns a scoped `CircuitProvider(tag: DashboardScope.tenant)` with cached wires.
final class const TenantScopeHost({
  super.key,
  required final TenantId tenantId,
  required final String heading,
  final Duration warmUpDuration = const Duration(milliseconds: 220),
  final bool failWarmUp = false,
  final Widget? nestedShadow,
}) extends StatefulWidget {
  @override
  State<TenantScopeHost> createState() => _TenantScopeHostState();
}

class _TenantScopeHostState extends State<TenantScopeHost> {
  // Keep wire recipes cached on State; only rebuild when inputs change.
  late List<CircuitWire> _wires = _createWires();

  List<CircuitWire> _createWires() => buildTenantWires(
    tenantId: widget.tenantId,
    warmUpDuration: widget.warmUpDuration,
    failWarmUp: widget.failWarmUp,
  );

  @override
  void didUpdateWidget(covariant TenantScopeHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tenantId != oldWidget.tenantId ||
        widget.warmUpDuration != oldWidget.warmUpDuration ||
        widget.failWarmUp != oldWidget.failWarmUp) {
      _wires = _createWires();
    }
  }

  @override
  Widget build(BuildContext context) => CircuitProvider(
    tag: DashboardScope.tenant,
    wires: _wires,
    listener: (_, state) => switch (state) {
      CircuitBuilding() => debugPrint(
        '[${widget.heading}] Warming up ${widget.tenantId.clusterId}...',
      ),
      CircuitReady(:final circuit) => debugPrint(
        '[${widget.heading}] Ready (maxLevel: ${circuit.graph.maxLevel}).',
      ),
      CircuitFailure(:final error) => debugPrint(
        '[${widget.heading}] Warm-up failed: $error',
      ),
    },
    builder: (_, state) => switch (state) {
      CircuitBuilding() => _TenantSkeleton(
        heading: widget.heading,
        tenantId: widget.tenantId,
      ),
      CircuitReady() => TenantPanel(
        heading: widget.heading,
        nestedShadow: widget.nestedShadow,
      ),
      final CircuitFailure failure => Column(
        crossAxisAlignment: .stretch,
        children: [
          _ScopeStatusHeader(heading: widget.heading),
          const SizedBox(height: 8),
          SizedBox(height: 220, child: CircuitErrorView(failure)),
        ],
      ),
    },
  );
}

final class const _ScopeStatusHeader({required final String heading})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final shadowedTenant = CircuitProvider.maybeOf(
      context,
      tag: DashboardScope.tenant,
    );
    return Row(
      mainAxisAlignment: .spaceBetween,
      children: [
        Text(
          heading,
          style: const TextStyle(
            color: Color(0xFFE5E7EB),
            fontSize: 15,
            fontWeight: .bold,
            decoration: .none,
          ),
        ),
        Text(
          'tenant visible: ${shadowedTenant != null}',
          style: const TextStyle(
            color: Color(0xFF9CA3AF),
            fontSize: 12,
            decoration: .none,
          ),
        ),
      ],
    );
  }
}

final class const _TenantSkeleton({
  required final String heading,
  required final TenantId tenantId,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final visibleTenant = CircuitProvider.maybeOf(
      context,
      tag: DashboardScope.tenant,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        border: Border.all(color: const Color(0xFF374151)),
        borderRadius: const .all(.circular(10)),
      ),
      child: Padding(
        padding: const .all(16),
        child: Column(
          crossAxisAlignment: .start,
          children: [
            _ScopeStatusHeader(heading: heading),
            const SizedBox(height: 8),
            Text(
              'Warming up ${tenantId.displayName} (${tenantId.clusterId})...',
              style: const TextStyle(
                color: Color(0xFFFBBF24),
                fontSize: 14,
                decoration: .none,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Outer tenant shadowed: ${visibleTenant == null}',
              key: Key('shadow_status_$heading'),
              style: const TextStyle(
                color: Color(0xFF93C5FD),
                fontSize: 12,
                decoration: .none,
              ),
            ),
            const SizedBox(height: 6),
            CircuitBuilder<GlobalSession>(
              circuitTag: DashboardScope.global,
              builder: (_, session) => Text(
                'Global session still accessible: ${session.operatorName} (${session.region})',
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 12,
                  decoration: .none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Renders resolved tenant details, reactive metric queries, and live DAG introspection.
final class const TenantPanel({
  super.key,
  required final String heading,
  final Widget? nestedShadow,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final tenantCircuit = CircuitProvider.of(
      context,
      tag: DashboardScope.tenant,
    );
    final config = tenantCircuit.get<TenantConfig>();
    final engine = tenantCircuit.get<AnalyticsEngine>();
    final graph = tenantCircuit.graph;
    final mermaid = tenantCircuit.inspect().toMermaid();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        border: Border.all(
          color: nestedShadow != null
              ? const Color(0xFF3B82F6)
              : const Color(0xFF10B981),
        ),
        borderRadius: const .all(.circular(10)),
      ),
      child: Padding(
        padding: const .all(16),
        child: Column(
          crossAxisAlignment: .stretch,
          children: [
            Row(
              mainAxisAlignment: .spaceBetween,
              children: [
                Text(
                  heading,
                  style: const TextStyle(
                    color: Color(0xFF93C5FD),
                    fontSize: 14,
                    fontWeight: .bold,
                    decoration: .none,
                  ),
                ),
                Text(
                  config.clusterId,
                  key: Key('cluster_$heading'),
                  style: const TextStyle(
                    color: Color(0xFF34D399),
                    fontSize: 12,
                    fontWeight: .w600,
                    decoration: .none,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              config.workspaceName,
              style: const TextStyle(
                color: Color(0xFFF9FAFB),
                fontSize: 18,
                fontWeight: .bold,
                decoration: .none,
              ),
            ),
            const SizedBox(height: 4),
            CircuitBuilder<GlobalSession>(
              circuitTag: DashboardScope.global,
              builder: (_, session) => Text(
                'Global operator: ${session.operatorName} (${session.region})',
                key: Key('global_operator_$heading'),
                style: const TextStyle(
                  color: Color(0xFF9CA3AF),
                  fontSize: 12,
                  decoration: .none,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                CircuitBuilder<RunMetricQueryAction>(
                  circuitTag: DashboardScope.tenant,
                  builder: (_, runQuery) => Semantics(
                    button: true,
                    label: 'Run metric query for ${config.workspaceName}',
                    child: GestureDetector(
                      key: Key('query_button_$heading'),
                      behavior: .opaque,
                      onTap: () => runQuery('throughput'),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            color: Color(0xFF2563EB),
                            borderRadius: .all(.circular(8)),
                          ),
                          child: Padding(
                            padding: .symmetric(horizontal: 14, vertical: 10),
                            child: Center(
                              widthFactor: 1,
                              child: Text(
                                'Run Metric Query',
                                style: TextStyle(
                                  color: Color(0xFFFFFFFF),
                                  fontSize: 13,
                                  fontWeight: .w600,
                                  decoration: .none,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ValueListenableBuilder<List<MetricSnapshot>>(
              valueListenable: engine.metrics,
              builder: (_, metrics, _) {
                if (metrics.isEmpty) {
                  return const Text(
                    'No queries executed yet.',
                    style: TextStyle(
                      color: Color(0xFF6B7280),
                      fontSize: 12,
                      decoration: .none,
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: .start,
                  children: [
                    for (final metric in metrics.take(3))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '${metric.tenantId} | ${metric.metricName}: ${metric.value}',
                          style: const TextStyle(
                            color: Color(0xFFE5E7EB),
                            fontSize: 12,
                            decoration: .none,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            DecoratedBox(
              decoration: const BoxDecoration(
                color: Color(0xFF111827),
                borderRadius: .all(.circular(8)),
              ),
              child: Padding(
                padding: const .all(10),
                child: Column(
                  crossAxisAlignment: .start,
                  children: [
                    Text(
                      'DAG maxLevel: ${graph.maxLevel} | nodes: ${graph.topologicalOrder.length}',
                      key: Key('dag_stats_$heading'),
                      style: const TextStyle(
                        color: Color(0xFFA78BFA),
                        fontSize: 12,
                        fontWeight: .w600,
                        decoration: .none,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      mermaid,
                      key: Key('mermaid_$heading'),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        color: Color(0xFFD1D5DB),
                        fontSize: 11,
                        height: 1.35,
                        decoration: .none,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (nestedShadow case final shadow?) ...[
              const SizedBox(height: 16),
              const Text(
                'Nested Same-Tag Shadow (DashboardScope.tenant)',
                style: TextStyle(
                  color: Color(0xFFFBBF24),
                  fontSize: 12,
                  fontWeight: .bold,
                  decoration: .none,
                ),
              ),
              const SizedBox(height: 8),
              shadow,
            ],
          ],
        ),
      ),
    );
  }
}
