import 'dart:async';

import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_analytics_dashboard/main.dart';
import 'package:flutter_analytics_dashboard/scopes/dashboard_scope.dart';
import 'package:flutter_analytics_dashboard/services/tenant_config.dart';
import 'package:flutter_analytics_dashboard/ui/tenant_panel.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _appShell(Widget child) => WidgetsApp(
  color: const Color(0xFF0F172A),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (ctx, _, _) => builder(ctx),
  ),
  home: SingleChildScrollView(child: child),
);

void main() {
  testWidgets(
    'outer Tenant A and shadowed Tenant B resolve distinct configs while sharing global scope',
    (tester) async {
      final globalWires = buildGlobalDashboardWires(sessionLatency: .zero);

      await tester.pumpWidget(
        _appShell(
          CircuitProvider(
            tag: DashboardScope.global,
            wires: globalWires,
            builder: (_, state) => switch (state) {
              CircuitReady() => const TenantScopeHost(
                heading: 'primary',
                tenantId: .acme,
                warmUpDuration: .zero,
                nestedShadow: TenantScopeHost(
                  heading: 'shadow',
                  tenantId: .initech,
                  warmUpDuration: .zero,
                ),
              ),
              CircuitBuilding() => const Text('Loading global'),
              final CircuitFailure failure => CircuitErrorView(failure),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('cluster_primary'))).data,
        equals('acme-prod'),
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('cluster_shadow'))).data,
        equals('initech-sandbox'),
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('global_operator_primary')))
            .data,
        equals('Global operator: Ada Lovelace (us-east-1)'),
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('global_operator_shadow')))
            .data,
        equals('Global operator: Ada Lovelace (us-east-1)'),
      );

      // Running a query on primary updates only primary's metrics.
      await tester.tap(find.byKey(const Key('query_button_primary')));
      await tester.pump();
      expect(find.textContaining('acme | throughput:'), findsOneWidget);
      expect(find.textContaining('initech | throughput:'), findsNothing);
    },
  );

  testWidgets(
    'inner tenant shadows outer tenant while inner is still CircuitBuilding',
    (tester) async {
      final gate = Completer<void>();
      final globalWires = buildGlobalDashboardWires(sessionLatency: .zero);
      final outerWires = buildTenantWires(
        tenantId: .acme,
        warmUpDuration: .zero,
      );
      final innerWires = <CircuitWire>[
        Wire(
          () => const TenantConfig(
            tenantId: .initech,
            workspaceName: 'Initech Labs',
            clusterId: 'initech-sandbox',
            warmUpDuration: .zero,
          ),
        ),
        AsyncWire.takes<TenantConfig>().to((config) async {
          await gate.future;
          return config.clusterId;
        }),
      ];

      Circuit? innerTenantDuringBuild;
      Circuit? innerGlobalDuringBuild;

      await tester.pumpWidget(
        _appShell(
          CircuitProvider(
            tag: DashboardScope.global,
            wires: globalWires,
            builder: (_, globalState) => switch (globalState) {
              CircuitReady() => CircuitProvider(
                tag: DashboardScope.tenant,
                wires: outerWires,
                builder: (_, outerState) => switch (outerState) {
                  CircuitReady() => CircuitProvider(
                    tag: DashboardScope.tenant,
                    wires: innerWires,
                    builder: (innerContext, innerState) => switch (innerState) {
                      CircuitBuilding() => Builder(
                        builder: (ctx) {
                          innerTenantDuringBuild = CircuitProvider.maybeOf(
                            ctx,
                            tag: DashboardScope.tenant,
                          );
                          innerGlobalDuringBuild = CircuitProvider.maybeOf(
                            ctx,
                            tag: DashboardScope.global,
                          );
                          return const Text('Inner building');
                        },
                      ),
                      CircuitReady(:final circuit) => Text(
                        'Inner ready: ${circuit.get<String>()}',
                      ),
                      final CircuitFailure failure => CircuitErrorView(failure),
                    },
                  ),
                  CircuitBuilding() => const Text('Outer building'),
                  final CircuitFailure failure => CircuitErrorView(failure),
                },
              ),
              CircuitBuilding() => const Text('Global building'),
              final CircuitFailure failure => CircuitErrorView(failure),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Inner building'), findsOneWidget);
      expect(innerTenantDuringBuild, isNull);
      expect(innerGlobalDuringBuild, isNotNull);

      gate.complete();
      await tester.pumpAndSettle();

      expect(find.text('Inner ready: initech-sandbox'), findsOneWidget);
    },
  );

  testWidgets(
    'inner failure renders CircuitErrorView and shadows outer tenant',
    (tester) async {
      final globalWires = buildGlobalDashboardWires(sessionLatency: .zero);

      await tester.pumpWidget(
        _appShell(
          CircuitProvider(
            tag: DashboardScope.global,
            wires: globalWires,
            builder: (_, state) => switch (state) {
              CircuitReady() => const TenantScopeHost(
                heading: 'primary',
                tenantId: .acme,
                warmUpDuration: .zero,
                nestedShadow: TenantScopeHost(
                  heading: 'shadow',
                  tenantId: .initech,
                  warmUpDuration: .zero,
                  failWarmUp: true,
                ),
              ),
              CircuitBuilding() => const Text('Loading global'),
              final CircuitFailure failure => CircuitErrorView(failure),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CircuitErrorView), findsOneWidget);
      expect(
        find.textContaining('Analytics warm-up failed for initech-sandbox'),
        findsOneWidget,
      );
      expect(find.text('tenant visible: false'), findsOneWidget);
    },
  );

  testWidgets('renders DAG stats and Mermaid output for tenant circuit', (
    tester,
  ) async {
    final globalWires = buildGlobalDashboardWires(sessionLatency: .zero);

    await tester.pumpWidget(
      _appShell(
        CircuitProvider(
          tag: DashboardScope.global,
          wires: globalWires,
          builder: (_, state) => switch (state) {
            CircuitReady() => const TenantScopeHost(
              heading: 'primary',
              tenantId: .globex,
              warmUpDuration: .zero,
            ),
            CircuitBuilding() => const Text('Loading global'),
            final CircuitFailure failure => CircuitErrorView(failure),
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const Key('dag_stats_primary'))).data,
      equals('DAG maxLevel: 2 | nodes: 3'),
    );

    final mermaid = tester
        .widget<Text>(find.byKey(const Key('mermaid_primary')))
        .data!;
    expect(mermaid, contains('flowchart'));
    expect(mermaid, contains('TenantConfig'));
    expect(mermaid, contains('AnalyticsEngine'));
    expect(mermaid, contains('RunMetricQueryAction'));
  });

  testWidgets(
    'CircuitProvider.value injects pre-built global and tenant circuits',
    (tester) async {
      final globalCircuit = await Circuit.build(
        buildGlobalDashboardWires(sessionLatency: .zero),
        debugTag: 'test_global',
      );
      final tenantCircuit = await Circuit.build(
        buildTenantWires(tenantId: .globex, warmUpDuration: .zero),
        debugTag: 'test_tenant',
      );
      addTearDown(() async {
        await tenantCircuit.dispose();
        await globalCircuit.dispose();
      });

      await tester.pumpWidget(
        _appShell(
          CircuitProvider.value(
            tag: DashboardScope.global,
            value: globalCircuit,
            child: CircuitProvider.value(
              tag: DashboardScope.tenant,
              value: tenantCircuit,
              child: const TenantPanel(heading: 'injected'),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        tester.widget<Text>(find.byKey(const Key('cluster_injected'))).data,
        equals('globex-eu'),
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('global_operator_injected')))
            .data,
        equals('Global operator: Ada Lovelace (us-east-1)'),
      );
    },
  );
}
