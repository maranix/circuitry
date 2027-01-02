/// Logical scope tags used across the multi-tenant analytics dashboard.
enum DashboardScope {
  /// Fast root scope holding shared app configuration and operator session.
  global,

  /// Per-tenant scope hosting deferred analytics engine warm-up and queries.
  tenant,
}

/// Supported tenant workspaces demonstrated by the dashboard.
enum TenantId {
  /// Primary production tenant.
  acme('Acme Corp', 'acme-prod'),

  /// Secondary EU tenant.
  globex('Globex Retail', 'globex-eu'),

  /// Sandbox tenant typically rendered as a nested same-tag shadow preview.
  initech('Initech Labs', 'initech-sandbox');

  const new(this.displayName, this.clusterId);

  /// Human-readable tenant label.
  final String displayName;

  /// Cluster identifier used by the tenant analytics engine.
  final String clusterId;
}
