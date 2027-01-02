import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter_analytics_dashboard/services/analytics_engine.dart';
import 'package:flutter_analytics_dashboard/services/tenant_config.dart';

/// Action singleton that executes a metric query against the scoped [AnalyticsEngine].
final class RunMetricQueryAction(final AnalyticsEngine _engine)
    implements CircuitAction {
  /// Runs [metricName] against the enclosing tenant's engine and returns the snapshot.
  MetricSnapshot call(String metricName) => _engine.runQuery(metricName);
}
