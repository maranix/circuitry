import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_analytics_dashboard/scopes/dashboard_scope.dart';
import 'package:flutter_analytics_dashboard/services/tenant_config.dart';
import 'package:flutter_analytics_dashboard/ui/tenant_panel.dart';

/// Fast global shell hosting a scoped tenant panel and optional same-tag shadow preview.
final class const DashboardScreen({super.key}) extends StatefulWidget {
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  TenantId _primaryTenant = .acme;
  bool _showShadowPreview = true;
  bool _failShadowWarmUp = false;

  @override
  Widget build(BuildContext context) {
    final globalCircuit = CircuitProvider.of(
      context,
      tag: DashboardScope.global,
    );
    final config = globalCircuit.get<GlobalAppConfig>();
    final session = globalCircuit.get<GlobalSession>();

    return ColoredBox(
      color: const Color(0xFF0F172A),
      child: Directionality(
        textDirection: .ltr,
        child: SingleChildScrollView(
          padding:
              (MediaQuery.maybePaddingOf(context) ?? .zero) + const .all(20),
          child: Column(
            crossAxisAlignment: .stretch,
            children: [
              Text(
                config.appTitle,
                style: const TextStyle(
                  color: Color(0xFFF8FAFC),
                  fontSize: 22,
                  fontWeight: .bold,
                  decoration: .none,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Global scope: ${session.operatorName} · ${session.region} '
                '(maxLevel: ${globalCircuit.graph.maxLevel}, '
                'nodes: ${globalCircuit.graph.topologicalOrder.length})',
                style: const TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 12,
                  decoration: .none,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ChipButton(
                    key: const Key('select_acme'),
                    label: 'Acme Corp',
                    selected: _primaryTenant == .acme,
                    onTap: () => setState(() => _primaryTenant = .acme),
                  ),
                  _ChipButton(
                    key: const Key('select_globex'),
                    label: 'Globex Retail',
                    selected: _primaryTenant == .globex,
                    onTap: () => setState(() => _primaryTenant = .globex),
                  ),
                  _ChipButton(
                    key: const Key('toggle_shadow'),
                    label: _showShadowPreview ? 'Hide Shadow' : 'Show Shadow',
                    selected: _showShadowPreview,
                    onTap: () => setState(
                      () => _showShadowPreview = !_showShadowPreview,
                    ),
                  ),
                  _ChipButton(
                    key: const Key('toggle_shadow_failure'),
                    label: _failShadowWarmUp ? 'Restore Shadow' : 'Fail Shadow',
                    selected: _failShadowWarmUp,
                    onTap: () =>
                        setState(() => _failShadowWarmUp = !_failShadowWarmUp),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TenantScopeHost(
                heading: 'primary',
                tenantId: _primaryTenant,
                nestedShadow: _showShadowPreview
                    ? TenantScopeHost(
                        heading: 'shadow',
                        tenantId: .initech,
                        warmUpDuration: const Duration(milliseconds: 300),
                        failWarmUp: _failShadowWarmUp,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class const _ChipButton({
  super.key,
  required final String label,
  required final bool selected,
  required final VoidCallback onTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: GestureDetector(
      behavior: .opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF2563EB) : const Color(0xFF1E293B),
            border: Border.all(
              color: selected
                  ? const Color(0xFF60A5FA)
                  : const Color(0xFF475569),
            ),
            borderRadius: const .all(.circular(8)),
          ),
          child: Padding(
            padding: const .symmetric(horizontal: 12, vertical: 10),
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFF8FAFC),
                  fontSize: 12,
                  fontWeight: .w600,
                  decoration: .none,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
