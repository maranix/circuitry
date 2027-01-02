# Plan

## Next

- Audit fixes & refactoring on `packages/circuitry` (PR against `dev`):
  - Export read-only `CircuitGraphView`, make `CircuitGraph` immutable after `compile()`, guard `computeTopologicalLevels()` against cycles, make graph traversals iterative, and return `maxLevel = -1` for empty graphs.
  - Switch `_resolveAsyncWaves` to `eagerError: false` so siblings settle before rollback, reporting all failures via a single `AsyncInitializationException` (supersedes 2026-11-17 fail-fast decision); add full error/stack-trace formatting to `DisposalException.toString()`.
  - Fix `WireDescriptor` equality/hashCode to include `dependencies`, make `CircuitIntrospection` a true snapshot of `isInitialized`, fix `toMermaid()` single-pass performance and collision-free IDs/escaping, and deduplicate identical dependency keys inside builders.
  - Harden `CircuitRegistry` (`_CircuitEntry`, lifecycle `status`, reject `forceResolveWire` before `ready`, ambiguous key check, registration error handling, `isEnabled` with `@Deprecated` `areExtensionsRegistered`).
  - Deduplicate `wire.dart` internals, narrow `.to<T>` (updating `circuitry_flutter` test call sites), tighten untagged storage in `Circuit`, guard re-entrant dispose and trim/freeze runtime cycles, remove dead code/fix docs and benchmarks, and add regression tests.

## Done this release

- Deprecate `registerCircuitryDevToolsExtension()`, `unregisterCircuitryDevToolsExtension()`, and `CircuitryDevTools` in favor of `CircuitRegistry.instance.registerVmServiceExtensions()` / `unregisterVmServiceExtensions()`, fixing the `dev_dependencies` import trap and documenting pure-Dart `assert` and Flutter `kDebugMode` guards across READMEs, `website/`, and `docs/`.
- Re-run retrieval and compilation benchmarks in AOT mode (`dart compile exe`), updating root `README.md` with measured latency, throughput, and host environment context.
- Align Quickstart continuity (`DatabaseService.open`, `UserService.currentUser`) and clarify that static cycle detection is runtime-only (`Circuit.build(wires)`) across READMEs, `website/`, and `docs/architecture.md`.

- Replace per-level wire filtering in `CircuitGraph.compile()` with a single-pass level bucket, making compilation O(V + E) for deep graphs (~28x faster for a 1,000-node chain), and make the compilation benchmark generate genuinely multi-wave DAGs plus a deep-chain case.
- Build a single descriptor snapshot in `CircuitIntrospection.toJson()` and precompute topological sort labels.
- Emit `circuit_failed` telemetry before disposing a failed circuit so the event is not dropped during unregistration.
- Fix `CircuitProvider` listener dispatch so state-transition callbacks run outside the widget build phase, allowing safe navigation and snackbars on `wires` updates.
- Forward fully-qualified tags (e.g. `AppScope.global`) as DevTools labels and keep `CircuitRegistry` debug labels synchronized when `tag` changes without recompiling wires.
- Refresh `circuitry_flutter` README/example documentation to replace the removed `debugTag` parameter with `tag` and clarify `CircuitProvider.value` registry behavior.

- Introduce `packages/circuitry_analyzer_plugin` based on `analysis_server_plugin`:
  - Add `circuitry_duplicate_wire` warning rule to detect duplicate wire keys statically.
  - Add `circuitry_missing_wire` warning rule to catch missing dependencies in static wire lists.
  - Add `circuitry_prefer_trigger_wire` warning rule to flag `CircuitAction` implementations wired without `TriggerWire`.
  - Add `circuitry_avoid_async_in_wire` warning rule to flag async lambdas in synchronous `Wire`.
  - Register rules via `registerWarningRule` for zero-configuration, default-enabled static diagnostics.
  - Comprehensive unit test suite with `analyzer_testing` and `test_reflective_loader`.
  - Update architecture documentation, decision records, README, CI workflow, and workspace configuration.

- Update `circuitry_devtools_extension` for actions and `TriggerWire`: add `isAction` to `WireDescriptor` and `WireNode`, add `'Actions Only'` toolbar filter toggle, distinctive teal play icon and action badge styling in DAG canvas, action trigger timeline metric, and contextual action trigger controls in the wire detail drawer.
- Introduce `CircuitAction` blueprint marker interface and dedicated `TriggerWire<T extends CircuitAction>` with `TriggerWireBuilder`, enforcing compile-time blueprint conformance for action singletons evaluated lazily on first access and retained for zero-churn invocations.
- Add Flutter companion enhancements: introduce `CircuitProvider.listener` for safe side effects on state transitions, and add `CircuitBuilder<T>` (with `.tagged()` constructor and `circuitTag` support) for localized leaf dependency reads.
- Overhaul DevTools extension performance: offload JSON deserialization and diagram/SVG exporters to background isolates (`compute()`), pre-compute and cache DAG layout geometry with zero-allocation Bézier splines, batch edge draw calls, scope fine-grained pane rebuilding with `RepaintBoundary`, and debounce search inputs.
- Optimize hot-path dependency retrieval with type-indexed fast-path and single-hash lookups, yielding 267%–332% higher throughput (>32M–34M ops/sec) and sub-32ns latency with reproducible benchmark suite in `benchmark/`.
- Decouple DevTools extension into standalone opt-in companion package `circuitry_devtools_extension` with explicit registration, reducing `circuitry` package archive size to ~28 KB.
- Add DevTools extension UI with interactive DAG canvas, wave waterfall, and wire inspector (#5).
- Add ambient CircuitRegistry, VM Service extensions, and DevTools packaging to circuitry (#11).
- Add core introspection API with reverse dependency queries and Mermaid/JSON export (#4).
- Fail fast on async wave resolution with immediate rollback (#9).
- Modularize Circuit and extract DAG compiler to CircuitGraph (#7).
- Optimize CI workflows for reduced GitHub compute.
- Add taggable CircuitProvider with O(1) ambient registry map merging (#1).
