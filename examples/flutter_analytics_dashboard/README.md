# flutter_analytics_dashboard

Multi-tenant analytics dashboard example built with pure `package:flutter/widgets.dart` and `circuitry_flutter`.

## What It Demonstrates

- **Fast global shell + deferred feature warm-up**: `DashboardScope.global` initializes only `GlobalAppConfig` and a lightweight `GlobalSession`, keeping startup fast. Heavy `AnalyticsEngine` warm-up runs inside each `CircuitProvider(tag: DashboardScope.tenant, ...)` with a skeleton view and `CircuitErrorView(failure)`.
- **Same-tag tenant shadowing**: A nested `CircuitProvider(tag: DashboardScope.tenant)` cleanly shadows the outer tenant — including while `CircuitBuilding` or `CircuitFailure` — while `DashboardScope.global` stays accessible in O(1) via `InheritedModel` granular rebuild isolation.
- **Live read-only DAG introspection**: Displays `circuit.graph.maxLevel`, `circuit.graph.topologicalOrder.length`, and `circuit.inspect().toMermaid()` directly in each tenant panel.
- **Action singletons & reactive state**: `RunMetricQueryAction` wired via `TriggerWire`, mutating `ValueNotifier<List<MetricSnapshot>>` on `AnalyticsEngine` so only the metric list rebuilds.
- **Lifecycle discipline**: Cached `wires` lists in `State`, side effects in `CircuitProvider.listener`, `CircuitErrorView(failure)`, and debug-only `CircuitRegistry.instance.registerVmServiceExtensions()`.

## Run

From the repository root:

```bash
flutter pub get
cd examples/flutter_analytics_dashboard
flutter run
```

## Test

```bash
cd examples/flutter_analytics_dashboard
flutter test
```
