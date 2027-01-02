import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_analytics_dashboard/scopes/dashboard_scope.dart';
import 'package:flutter_analytics_dashboard/services/tenant_config.dart';
import 'package:flutter_analytics_dashboard/ui/dashboard_screen.dart';

/// Builds the fast root global scope wires (no heavy analytics warm-up).
List<CircuitWire> buildGlobalDashboardWires({Duration? sessionLatency}) => [
  Wire(
    () => const GlobalAppConfig(
      appTitle: 'Multi-Tenant Analytics',
      region: 'us-east-1',
    ),
  ),
  AsyncWire.takes<GlobalAppConfig>().to(
    sessionLatency == null
        ? GlobalSession.open
        : (config) => GlobalSession.open(config, latency: sessionLatency),
    onDispose: (session) => session.close(),
  ),
];

void main() {
  if (kDebugMode) {
    CircuitRegistry.instance.registerVmServiceExtensions();
  }
  runApp(const AnalyticsDashboardApp());
}

/// Root widget composing the fast global shell with deferred per-tenant scopes.
final class const AnalyticsDashboardApp({super.key}) extends StatefulWidget {
  @override
  State<AnalyticsDashboardApp> createState() => _AnalyticsDashboardAppState();
}

class _AnalyticsDashboardAppState extends State<AnalyticsDashboardApp> {
  // Keep wire recipes cached on State rather than allocating inside build().
  late final List<CircuitWire> _globalWires = buildGlobalDashboardWires();

  @override
  Widget build(BuildContext context) => WidgetsApp(
    color: const Color(0xFF0F172A),
    pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (ctx, _, _) => builder(ctx),
    ),
    home: CircuitProvider(
      tag: DashboardScope.global,
      wires: _globalWires,
      listener: (_, state) => switch (state) {
        CircuitBuilding() => debugPrint(
          '[DashboardGlobal] Opening global shell...',
        ),
        CircuitReady(:final circuit) => debugPrint(
          '[DashboardGlobal] Ready (wires: ${circuit.graph.wireMap.length}).',
        ),
        CircuitFailure(:final error) => debugPrint(
          '[DashboardGlobal] Failed: $error',
        ),
      },
      builder: (_, state) => switch (state) {
        CircuitBuilding() => const ColoredBox(
          color: Color(0xFF0F172A),
          child: Center(
            child: Directionality(
              textDirection: .ltr,
              child: Text(
                'Loading global dashboard shell...',
                style: TextStyle(
                  color: Color(0xFFE2E8F0),
                  fontSize: 16,
                  decoration: .none,
                ),
              ),
            ),
          ),
        ),
        CircuitReady() => const DashboardScreen(),
        final CircuitFailure failure => CircuitErrorView(failure),
      },
    ),
  );
}
