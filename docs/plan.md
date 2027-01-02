# Plan

## Next

## Done this release

- Migrate `website/` from VitePress to Astro Starlight + Vite+ (`vite-plus`) with a calm monochrome light/dark design system (inspired by Kinde docs, using `Inter Variable` + `JetBrains Mono Variable`, flat soft cards, and filterable runtime tabs), an interactive zero-framework DAG wave simulator, Expressive Code, Pagefind search, `starlight-links-validator`, a full human-voice copywriting pass across all pages and components, expanded guides, and walkthrough pages for all 8 workspace examples (previous site backed up to `website_vitepress_backup/`). Sync `docs/architecture.md`, `docs/decisions.md`, `README.md`, `packages/circuitry/README.md`, `examples/README.md`, and `.gitignore`.

- Add and modernize 8 real-world runnable, tested workspace examples under [`examples/`](../examples/README.md) (`dart_cli_notes`, `dart_http_api`, `dart_worker_pipeline`, `dart_plugin_testing`, `flutter_session_app`, `flutter_ecommerce_checkout`, `flutter_offline_sync`, `flutter_analytics_dashboard`) following all DOs & DON'Ts (`website/dos-and-donts.md`), Dart 3.14+ idioms, and current `0.5.2` APIs.

- Complete `packages/circuitry_analyzer_plugin` audit fixes and dependency alignment (`analysis_server_plugin ^0.3.27`, `analyzer ^14.8.0`, `analyzer_testing ^0.4.6`, `test_reflective_loader ^0.6.0`): package-origin URI verification, prefixed imports, `IfElement`/`ForElement`/`NullAwareElement`/opaque skips, `async*`/`FutureOr`/`InvalidType` fixes, canonical `WireTag` and `typeArgumentTypes`, `MultiAnalysisRule` for `circuitry_prefer_trigger_wire`, internalized `wire_analysis_utils.dart`, synced test stubs, and 61 tests.

- Complete `packages/circuitry_devtools_extension` audit fixes and dependency alignment (`material_ui ^1.14.0`, dropped `circuitry` dep and deprecated wrappers, `config.yaml` 0.5.2, rebuilt ~44 MB web bundle): `WireNode` equality/immutability, leaf-weighted `computeCriticalPath()` + `computeCriticalPathEdges()`, XML-escaped `toSvg()` and aligned `toMermaid()`, removed no-op web `compute()`, VM client error/timeout hardening, removed nested `MaterialApp`, controller epoch/`_disposed`/lifecycle sync and unmodifiable `circuits`, `DagCanvas` disposal/tag overflow/transitive+critical+filter edges, `WaveWaterfallProfiler` startup latency and empty state, toolbar immediate clear and clipboard error handling, `Dismiss` vs `Retry` error banner, dark-mode badges, Material-icon `WireDetailDrawer`, `_SelectorBuilder` pane scoping, and 62 tests.

- Complete `packages/circuitry_flutter` audit fixes and refactoring: `InheritedModel<Object>` `_CircuitScope` with `taggedStates` same-tag shadowing and memoized merges, single `StatefulWidget` hop, `_lastWires` snapshot, guarded `CircuitBuilding` listener microtask + documented `listener` context and `Wire` recipe isolation, `FlutterError.reportError` disposal reporting, distinct `of()` error messages, release-tree-shaken `CircuitErrorView`, modernized `CircuitBuilder.tagged` and example app, and 75 regression tests.

- Complete `packages/circuitry` audit fixes and refactoring: read-only `CircuitGraphView` with iterative DFS, lazy `reverseDependencies`, and `maxLevel == -1` for empty graphs; collect-all async waves (`eagerError: false`) throwing `AsyncInitializationException` and formatted `DisposalException`; snapshot `CircuitIntrospection`, fixed `WireDescriptor` equality, collision-free `toMermaid()`, deduplicated builders with narrowed `.to<T>`, single untagged storage with `_nullSentinel`, re-entrant dispose guard, and hardened `CircuitRegistry` (`CircuitStatus`, `isEnabled`, `forceResolveWire` guards).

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
