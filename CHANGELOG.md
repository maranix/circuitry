# Changelog

All notable changes to the Circuitry monorepo are documented in this file.

## 0.6.0 - 2027-01-02

Aligned all four packages at `0.6.0` with audit hardening, structured error reporting, `InheritedModel`-backed Flutter scoping, package-origin analyzer checks, DevTools fixes, 8 workspace examples, and an Astro Starlight + Vite+ docs site.

### `circuitry` v0.6.0
- **Breaking:** Collect-all async wave resolution (`eagerError: false`) throwing `AsyncInitializationException` with `waveLevel`, `keys`, `errors`, `stackTraces`, and `rollbackErrors`.
- **Breaking:** `Circuit.graph` now returns read-only `CircuitGraphView`; empty graphs report `maxLevel == -1` (out-of-range level lookups throw `RangeError`); builder `.to<T>(..., {Enum? tag})` drops `K extends Enum`; `CircuitRegistry.handleGetCircuits` returns `ServiceExtensionResponse.error` when disabled.
- Added `WireDisposalError` and `DisposalException.entries`; forwarded non-`DisposalException` rollback errors, `DisposalException` alongside non-`AsyncInitializationException` build errors, and re-entrant sync / late async disposal failures to `Zone.current.handleUncaughtError`.
- Made `CircuitIntrospection.of(circuit)` an immutable snapshot, included `dependencies` in `WireDescriptor` equality, hardened `CircuitRegistry` (`CircuitStatus`, `isEnabled`, guards), switched traversals to iterative loops with lazy `reverseDependencies`, stored untagged singletons solely in `_untaggedInstances` with `_nullSentinel`, and refreshed AOT benchmark numbers.

### `circuitry_flutter` v0.6.0
- Bumped `circuitry` dependency constraint to `^0.6.0`.
- Switched `_CircuitScope` to `InheritedModel<Object>` with memoized merges and preserved same-tag lexical shadowing across `CircuitBuilding` and `CircuitFailure`.
- Added pure-widgets `CircuitErrorView` gated behind `kDebugMode` so release builds tree-shake diagnostics.
- Reported async `circuit.dispose()` failures via `FlutterError.reportError`, snapshotted `_lastWires`, guarded stale `didUpdateWidget` listener microtasks, and tightened `CircuitProvider.of` error messages.

### `circuitry_analyzer_plugin` v0.6.0
- Aligned version to `0.6.0` (bumped from `0.1.0`) and updated `analysis_server_plugin`, `analyzer`, `analyzer_testing`, and `test_reflective_loader`.
- **Breaking:** Internalized `src/utils/wire_analysis_utils.dart` (removed from barrel export).
- Verified `package:circuitry/` / `package:circuitry_flutter/` origin, added prefixed import and canonical `WireTag` resolution, handled `IfElement`/`ForElement`/`NullAwareElement`/`InvalidType`/`async*`/`FutureOr` edge cases, and converted `circuitry_prefer_trigger_wire` to `MultiAnalysisRule`.

### `circuitry_devtools_extension` v0.6.0
- **Breaking:** Removed deprecated `registerCircuitryDevToolsExtension()`, `unregisterCircuitryDevToolsExtension()`, and `CircuitryDevTools` wrappers and dropped the `circuitry` dependency.
- Bumped `material_ui` to `^1.14.0` and `extension/devtools/config.yaml` to `0.6.0`.
- Hardened `WireNode`, `CircuitGraphData` (`computeCriticalPath`, `computeCriticalPathEdges`, SVG escaping, Mermaid parity), VM client/controller races and lifecycle sync, `DagCanvas`, `WaveWaterfallProfiler`, toolbar, and `WireDetailDrawer`.

## 0.5.2 - 2026-12-12

### `circuitry` v0.5.2
- `CircuitGraph.compile()` now buckets wires into topological levels in a single pass, keeping compilation O(V + E) for deep chains (~28x faster at 1,000 nodes) instead of filtering the wire map once per level.
- `CircuitIntrospection.toJson()` builds one descriptor snapshot instead of reconstructing wires and waves separately, and `topologicalOrder` formats sort labels once.
- The compilation benchmark generator now emits genuinely multi-wave DAGs and includes a 1,000-node deep-chain case.
- Fixed the `circuit_failed` telemetry event being dropped because the failed circuit was unregistered before the event was emitted.

### `circuitry_flutter` v0.5.2
- Dispatch `CircuitProvider.listener` callbacks outside the widget build phase, so listeners can safely trigger navigation, show snackbars, or mutate UI state when `wires` change.
- Forward fully-qualified enum tags (e.g. `AppScope.global`) as DevTools debug labels and keep `CircuitRegistry` labels synchronized when `tag` changes without recompiling wires.
- Corrected `tag`-based documentation and clarified that `CircuitProvider.value` does not register its container with `CircuitRegistry`.

## 0.5.1 - 2026-11-25

### `circuitry` v0.5.1
- Added `circuitry_analyzer_plugin` setup instructions for edit-time static DAG validation.

### `circuitry_flutter` v0.5.1
- Added `circuitry_analyzer_plugin` setup instructions across `CircuitProvider` and `Circuit.build`.
- Updated the `circuitry` dependency constraint to `^0.5.1`.

### `circuitry_devtools_extension` v0.5.1
- Fixed the live VM Service connection falling back to the mock client on initial build.
- Resolved and forwarded the target `isolateId` for `ext.circuitry.*` extension calls.

### `circuitry_analyzer_plugin` v0.1.0
- Initial release with four default-enabled warning rules: `circuitry_duplicate_wire`, `circuitry_missing_wire`, `circuitry_prefer_trigger_wire`, and `circuitry_avoid_async_in_wire`.

## 0.5.0 - 2026-11-24

Performance optimization release introducing type-indexed fast-path retrieval and single-hash lookups to `circuitry`.

### `circuitry` v0.5.0
- **Type-Indexed Fast-Path**: Eliminates record tuple allocations `(T, null)` on every `circuit.get<T>()` read by querying `_untaggedInstances[T]` directly, boosting throughput by 350% (>35M–40M ops/sec) with sub-30ns latency.
- **Single-Hash Assignment Lookups**: Halves hash table traversals across runtime dependency queries and graph topological level computation.
- **Benchmark Suite**: Added hardened reproducible benchmark suite in `packages/circuitry/benchmark/` with dead-code elimination protection and calibrated net timing.

### `circuitry_flutter` v0.5.0
- Bumped `circuitry` dependency to `^0.5.0`.

### `circuitry_devtools_extension` v0.5.0
- Bumped `circuitry` dependency to `^0.5.0`.

## 0.2.0 - 2026-11-17

Major feature release adding Dart and Flutter DevTools extension integration, core graph introspection, fail-fast async wave resolution, and taggable Flutter scopes.

### `circuitry` v0.2.0
- Ambient `CircuitRegistry` tracking active containers and exposing Dart VM Service extensions (`ext.circuitry.getCircuits`, `ext.circuitry.getCircuitGraph`, `ext.circuitry.forceResolveWire`) with zero profile/release overhead.
- Decoupled the 15 MB DevTools extension web bundle into the opt-in companion package `circuitry_devtools_extension`, reducing `circuitry` package archive size to ~28 KB.
- Added explicit VM Service extension registration and deregistration methods on `CircuitRegistry`.
- On-demand graph introspection API (`circuit.inspect()`) with precomputed reverse dependencies, direct and transitive queries, and Mermaid (`toMermaid()`) and JSON (`toJson()`) exporters.
- Fail-fast async wave resolution using `Future.wait` with `eagerError: true` and guarded rollback teardown of in-flight operations.
- Modularized DAG compiler (`CircuitGraph` in `src/graph.dart`) and runtime container (`Circuit` in `src/circuit.dart`).
- Migrated codebase to modern Dart 3.14+ primary constructors and contextual dot-shorthands.

### `circuitry_flutter` v0.2.0
- Taggable `CircuitProvider` with O(1) ambient map merging (`CircuitProvider.of(context, tag: ...)`) across nested hierarchies.
- Forwarding of `debugTag` from `CircuitProvider` to `Circuit.build` for DevTools identification.
- Bumped `circuitry` dependency to `^0.2.0`.
- Internal refactoring to Dart 3.14+ primary constructors and exhaustive pattern matching.

### `circuitry_devtools_extension` v0.2.0
- Published as an opt-in companion package (`dev_dependencies`) containing the compiled DevTools extension web bundle (~15 MB).
- Exposes `registerCircuitryDevToolsExtension()` and `unregisterCircuitryDevToolsExtension()` (and `CircuitryDevTools` static helper) for explicit runtime activation.
- Dedicated Flutter Web DevTools extension UI featuring an interactive DAG canvas, horizontal topological wave columns, cubic Bézier spline edge routing, multi-scope circuit navigation, startup wave waterfall profiler with critical path calculation, and live on-demand wire initialization.

## 0.1.0 - 2026-11-15

Initial release of `circuitry` and `circuitry_flutter`.

### `circuitry` v0.1.0
- Pure Dart 3.14+ zero-codegen, DAG-based dependency injection engine.
- Declarative synchronous `Wire<T>` and asynchronous `AsyncWire<T>` registrations.
- Record tuple keys `(Type, Enum?)` with dot-shorthand enum tagging.
- Full DAG static validation (cycle detection, missing wires, duplicate wire prevention).
- Parallel topological wave resolution and reverse-wave teardown disposal.
- Strongly-typed fluent accumulator chaining with `.takes<A>()`.

### `circuitry_flutter` v0.1.0
- Flutter bridge package providing `CircuitProvider` and `InheritedWidget` scoping.
- Reactive sealed `CircuitState` pattern matching (`CircuitBuilding`, `CircuitReady`, `CircuitFailure`).
- Monotonic compilation epoch tracking preventing widget update race conditions.
- Automatic unmount disposal and synchronous value injection support (`CircuitProvider.value`).
- Re-exports `package:circuitry/circuitry.dart`.
