import 'package:flutter_analytics_dashboard/scopes/dashboard_scope.dart';

/// Root configuration registered in [DashboardScope.global].
final class const GlobalAppConfig({
  required final String appTitle,
  required final String region,
});

/// Lightweight operator session opened quickly in [DashboardScope.global].
final class const GlobalSession({
  required final String operatorName,
  required final String region,
}) {
  /// Opens the shared operator session without blocking on heavy analytics warm-up.
  static Future<GlobalSession> open(
    GlobalAppConfig config, {
    Duration latency = const Duration(milliseconds: 60),
  }) async {
    if (latency > .zero) {
      await Future<void>.delayed(latency);
    }
    return GlobalSession(operatorName: 'Ada Lovelace', region: config.region);
  }

  /// Releases any resources held by the global session.
  Future<void> close() async {}
}

/// Tenant-scoped configuration registered inside [DashboardScope.tenant].
final class const TenantConfig({
  required final TenantId tenantId,
  required final String workspaceName,
  required final String clusterId,
  required final Duration warmUpDuration,
});

/// Immutable metric query result scoped to a single tenant.
final class const MetricSnapshot({
  required final String metricName,
  required final String value,
  required final String tenantId,
});
