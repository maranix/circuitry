import 'package:flutter/foundation.dart';
import 'package:flutter_analytics_dashboard/services/tenant_config.dart';

/// Heavy per-tenant analytics service warmed up lazily inside a scoped circuit.
///
/// Exposes query results via [metrics] so the UI binds reactively with
/// [ValueListenableBuilder] rather than treating [Circuit] as state management.
final class AnalyticsEngine(final TenantConfig config) {
  /// Simulates deferred index warm-up before serving tenant metric queries.
  static Future<AnalyticsEngine> warmUp(TenantConfig config) async {
    if (config.warmUpDuration > .zero) {
      await Future<void>.delayed(config.warmUpDuration);
    }
    return AnalyticsEngine(config);
  }

  /// Reactive history of metric snapshots executed for this tenant.
  final ValueNotifier<List<MetricSnapshot>> metrics = .new(const []);
  int _querySequence = 0;
  bool _isDisposed = false;

  /// Whether [dispose] has been called on this engine.
  bool get isDisposed => _isDisposed;

  /// Runs a deterministic tenant-scoped metric query and appends the snapshot.
  MetricSnapshot runQuery(String metricName) {
    if (_isDisposed) {
      throw StateError(
        'AnalyticsEngine for ${config.tenantId.name} is disposed.',
      );
    }
    _querySequence++;
    final base = switch (config.tenantId) {
      .acme => 1_240,
      .globex => 845,
      .initech => 128,
    };
    final snapshot = MetricSnapshot(
      metricName: metricName,
      value: '${base + (_querySequence * 17)} events/s',
      tenantId: config.tenantId.name,
    );
    metrics.value = .unmodifiable([snapshot, ...metrics.value]);
    return snapshot;
  }

  /// Disposes reactive notifiers owned by this tenant engine.
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    metrics.dispose();
  }
}
