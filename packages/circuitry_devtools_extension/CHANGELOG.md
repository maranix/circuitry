# Changelog

## Unreleased
- **Breaking:** Remove deprecated `registerCircuitryDevToolsExtension()`, `unregisterCircuitryDevToolsExtension()`, and `CircuitryDevTools` wrappers (`lib/src/registration.dart`) and drop the `circuitry` package dependency; enable/disable VM Service extensions directly via `CircuitRegistry.instance.registerVmServiceExtensions()` / `unregisterVmServiceExtensions()` from `package:circuitry/circuitry.dart` (or `package:circuitry_flutter/circuitry_flutter.dart`).
- Bump `material_ui` constraint to `^1.14.0` and `extension/devtools/config.yaml` version to `0.5.2`.
- Fix `WireNode` equality/hashCode to include `dependencies`, freeze `fromJson`/`copyWith` dependency lists, and allow clearing nullable fields in `copyWith`.
- Fix `CircuitGraphData.computeCriticalPath()` to weight each node by its own `effectiveDurationMs`, add `computeCriticalPathEdges()` and `hasMeasuredDurations`, guard empty `topologicalOrder`, XML-escape `toSvg()` with distinct state/action styling, and align `toMermaid()` with `CircuitIntrospection.toMermaid()`.
- Fix `CircuitLifecycleStatus.fromState` for empty ready circuits and clamp `CircuitSummary.uninitializedWireCount` at `0`.
- Remove no-op Flutter Web `compute()` wrappers in `VmCircuitryServiceClient` and `DevToolsToolbar` exports; harden VM response validation, `streamListen` error filtering, stream `onError`, and `main.dart` isolate timeout; remove redundant nested `MaterialApp` inside `DevToolsExtension`.
- Fix `CircuitryDevToolsController` async request races, post-`dispose` notifications, unmodifiable `circuits`, per-circuit force-resolve tracking with transitive refresh, `clearError()`, and lifecycle event sync for rollback failures and disposed circuits.
- Fix `DagCanvas` `TransformationController` leak, long enum tag overflow, transitive/critical-path/filtered edge rendering, and empty state; fix `WaveWaterfallProfiler` startup latency exclusion, empty state (`0 ms`), estimated label, and default critical-path count; fix `DevToolsToolbar` immediate clear button, cursor preservation, and clipboard error handling; fix `CircuitryDevToolsScreen` Dismiss vs Retry and narrow-width layout; add dark-mode status badges, Material icons in `WireDetailDrawer` (plus `errorMessage` and disposed disable), and value-equality `_SelectorBuilder` pane scoping.

## 0.5.2
- Bump dependencies to their latest version and `circuitry` to `0.5.2`

## 0.5.1

### Bug Fixes
- **Live VM Service Connection**: Fixed `CircuitryDevToolsApp` falling back to `MockCircuitryServiceClient` on initial build before `serviceManager.connectedState` became active. Now listens to `serviceManager.connectedState` and switches to `VmCircuitryServiceClient` upon connection, and recreates the controller if the client changes on reconnect.
- **Isolate-Scoped Extension Calls**: Updated `VmCircuitryServiceClient` to resolve and pass the target `isolateId` to `ext.circuitry.getCircuits`, `ext.circuitry.getCircuitGraph`, and `ext.circuitry.forceResolveWire` so registered circuits are discovered properly.

## 0.5.0

### Performance
- **Background Isolate Offloading**:
  - Offloaded `getCircuitGraph` JSON deserialization to a background isolate using Flutter foundation `compute()`, preventing UI frame drops during large graph payload ingestion.
  - Offloaded export formatting (Mermaid, formatted JSON, SVG markup) to background isolates via `compute()`.
- **DAG Canvas Rendering Engine Overhaul**:
  - Pre-computed and cached `_DagCanvasLayout` geometry (node coordinates, spline coordinates, and composite edge paths).
  - Eliminated runtime allocations of `Path` and `Paint` during interactive pan and zoom gestures (60/120 FPS rendering).
  - Batched edge draw calls: unselected DAG edges render via a single composite `canvas.drawPath` call; selected DAGs batch dimmed edges into a single path.
  - Wrapped `CustomPaint` and `InteractiveViewer` in `RepaintBoundary` to prevent canvas repainting during external UI changes.
- **Fine-Grained UI Partitioning**:
  - Removed monolithic `ListenableBuilder` wrapping the entire `Scaffold`.
  - Scoped controllers and wrapped each split pane (`CircuitNavigator`, `DevToolsAreaPane`, `WireDetailDrawer`, and `DevToolsToolbar`) with isolated `RepaintBoundary` layers.
- **Debounced Search & Filtering**:
  - Added a 150ms debounce on search queries to eliminate layout recalculation and filtering churn on every keystroke.
- **Serialization Model Updates**:
  - Added `CircuitGraphData.toJson()` to support structured cloning and reliable cross-isolate serialization.

## 0.2.0

Initial public release of Circuitry DevTools Extension as a standalone opt-in companion tool.

### Features
- **Standalone Companion Package**: Opt-in developer tool added to `dev_dependencies` without bloating runtime app bundles.
- **Explicit Registration API**:
  - `registerCircuitryDevToolsExtension()` enables Dart VM Service extensions (`ext.circuitry.*`) and live telemetry streaming.
  - `unregisterCircuitryDevToolsExtension()` disables extensions and silences telemetry.
  - `CircuitryDevTools.register()` and `CircuitryDevTools.unregister()` static namespace accessors.
- **Interactive DAG Canvas**: Visualizes topological wave columns with cubic Bézier spline edge routing, wire node selection, and status badges.
- **Wave Waterfall Profiler**: Visualizes startup wave resolution timeline, critical path analysis, and cumulative latency metrics.
- **Multi-Scope Circuit Navigator**: Switch between multiple active `Circuit` instances and tagged scopes.
- **Live Wire Inspector**: Inspect wire configurations, dependencies, direct/transitive dependents, and trigger on-demand singleton initialization via `ext.circuitry.forceResolveWire`.
- **Multi-Format Exporters**: Export graphs to Mermaid flowchart diagrams, structured JSON, or SVG markup.
