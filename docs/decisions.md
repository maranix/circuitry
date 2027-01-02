# Decisions

## 2027-01-02: Analyzer Plugin Package-Origin Resolution, MultiAnalysisRule, and Internalized AST Helpers

- **Status:** agreed
- **Choice:** Internalize `src/utils/wire_analysis_utils.dart` (removing it from `circuitry_analyzer_plugin.dart`), verify declaring package URI (`package:circuitry/` or `package:circuitry_flutter/`) and resolved `WireTag` identity instead of name/source strings, read resolved `typeArgumentTypes`, skip conditional/opaque collection elements and `InvalidType`, exclude `async*` generators, and convert `circuitry_prefer_trigger_wire` to `MultiAnalysisRule` so `AsyncWire<T extends CircuitAction>` accurately notes `TriggerWire` is synchronous-only.
- **Reason:** Prevents false positives on unrelated classes, prefixed imports, dot-shorthand/aliased/dynamic tags, `IfElement`/`ForElement`/`NullAwareElement`, `Stream` generators, and unresolved types during editing, and avoids locking internal AST helpers to public semver or giving uncompilable `AsyncWire` fix guidance.
- **Alternative:** Exporting `wire_analysis_utils.dart` publicly (unnecessary API surface) or keeping a single `LintCode` with a misleading `TriggerWire` replacement hint for `AsyncWire`.

## 2027-01-02: Remove Deprecated `circuitry_devtools_extension` Wrappers and Drop `circuitry` Dependency

- **Status:** agreed
- **Choice:** Remove `registerCircuitryDevToolsExtension()`, `unregisterCircuitryDevToolsExtension()`, and `CircuitryDevTools` (`lib/src/registration.dart` and `test/registration_test.dart`) and drop `circuitry` from `packages/circuitry_devtools_extension/pubspec.yaml`, leaving `lib/circuitry_devtools_extension.dart` as a doc-only library entry point.
- **Reason:** Eliminates the `dev_dependencies` import trap entirely and decouples DevTools extension releases from `circuitry` version bumps.
- **Alternative:** Retaining the deprecated wrappers and tight `circuitry: ^0.5.2` dependency.

## 2027-01-02: DevTools Direct Web Parsing, Leaf-Weighted Critical Path, and Inherited Host Theme

- **Status:** agreed
- **Choice:** Remove Flutter foundation `compute()` wrappers from `VmCircuitryServiceClient` and `DevToolsToolbar` (calling `CircuitGraphData.fromJson`, `toMermaid`, `toJson`, and `toSvg` directly), remove the nested `MaterialApp` inside `DevToolsExtension` so the extension inherits DevTools's light/dark theme, weight `computeCriticalPath()` by each node's own `effectiveDurationMs` with exact `computeCriticalPathEdges()`, and gate `CircuitryDevToolsScreen` pane rebuilds behind a value-equality `_SelectorBuilder<T>` with one `ChangeNotifier` owner.
- **Reason:** On Flutter Web, `compute()` executes `await null; return callback(message);` on the main JS thread rather than spawning a worker, so `toolbar.dart`'s JSON roundtrip only added overhead. Removing the nested `MaterialApp` fixes theme desync with the host DevTools UI, leaf-weighting fixes wrong critical-path selection, and keeping one `ChangeNotifier` owner with `_SelectorBuilder` avoids parallel state drift.
- **Alternative:** Keeping `compute()` for web builds (no worker offloading) or splitting controller state across multiple independent notifiers.

## 2027-01-02: InheritedModel _CircuitScope with taggedStates and Release-Tree-Shaken CircuitErrorView

- **Status:** agreed
- **Choice:** Switch `_CircuitScope` to `InheritedModel<Object>` carrying `Map<Enum, CircuitState> taggedStates` as the single source of truth (memoized via `_TaggedStatesCache`, aspect-checked in `updateShouldNotifyDependent`), collapse `_CircuitWireProvider` + `_CircuitWireStateful` into a single `StatefulWidget` hop, report async disposal failures via `FlutterError.reportError`, and gate `CircuitErrorView`'s structured diagnostics strictly behind `if (!kDebugMode)` returning `const _ReleaseCircuitErrorFallback()`.
- **Reason:** Eliminates cross-tag rebuild fan-out and the extra stateful wrapper widget, fixes same-tag shadowing during `CircuitBuilding`/`CircuitFailure` without a parallel `taggedCircuits` map, prevents silent disposal errors, and guarantees profile/release binaries tree-shake dependency names, wire keys, cycle paths, and stack traces with zero Material dependency.
- **Alternative:** Keeping `InheritedWidget` with `Map<Enum, Circuit> taggedCircuits` (rebuilds unaffected consumers and leaks outer same-tag circuits while building/failing), swallowing disposal errors with `.ignore()`, or rendering exception text unconditionally in release builds.

## 2027-01-02: Collect-All AsyncWave Resolution with AsyncInitializationException

- **Status:** agreed
- **Choice:** Use `Future.wait(..., eagerError: false)` per topological async wave so all in-flight wires settle before `Circuit.build` runs reverse-wave rollback, and report one or more wave failures via a single `AsyncInitializationException` carrying `waveLevel`, `keys`, `errors`, `stackTraces`, and any `rollbackErrors` (`List<WireDisposalError>`) encountered during rollback, with the full per-failure report in `toString()`. `DisposalException` shares the same formatter and exposes `entries: List<WireDisposalError>` (alongside `keys`, `errors`, and `stackTraces`).
- **Reason:** Settling in-flight siblings ensures rollback never disposes dependencies while dependents are still running, and a single exception shape handles both single and multiple concurrent failures uniformly.
- **Alternative:** Keeping `eagerError: true` (risks disposing dependencies out from under running siblings and drops concurrent failures) or throwing distinct exception shapes for 1 vs N failures.

## 2027-01-02: Read-Only CircuitGraphView, Lazy Reverse Adjacency, and Snapshot Introspection

- **Status:** agreed
- **Choice:** Expose `Circuit.graph` as read-only `CircuitGraphView` while keeping `CircuitGraph` internal and immutable after `compile()`; compute `reverseDependencies` lazily on first access; return `maxLevel == -1` for empty graphs; capture a true immutable point-in-time snapshot of `isInitialized` in `CircuitIntrospection.of` (retaining only `CircuitGraphView` so snapshots do not pin live instances or affect `forceResolveWire`); and drop `K extends Enum` from builder `.to<T>` (`{Enum? tag}`).
- **Reason:** Prevents mutating or recompiling a live graph, eliminates reverse-adjacency compile cost in release builds that never call `inspect()` or `dependentsOf()`, separates empty graphs from level-0 root graphs, guarantees consistent snapshot reads without retaining container instances, and lets single explicit type arguments like `.to<Service>` compile.
- **Alternative:** Precomputing `reverseDependencies` in `compile()` (wasted cost when uninspected), exporting `CircuitGraph` publicly (leaks mutators and `compile()`), returning `0` for empty `maxLevel` (ambiguous with root-only graphs), live-reading `Circuit` from `CircuitIntrospection` (breaks snapshot semantics and retains instances), or keeping `K extends Enum` on `.to<T, K>` (breaks `.to<T>`, trading off dot-shorthands on `.to`).

## 2026-12-29: Deprecate `registerCircuitryDevToolsExtension()` in Favor of `CircuitRegistry.instance.registerVmServiceExtensions()`

- **Status:** superseded (by 2027-01-02 Remove Deprecated `circuitry_devtools_extension` Wrappers and Drop `circuitry` Dependency)
- **Choice:** `@Deprecated`-mark `registerCircuitryDevToolsExtension()`, `unregisterCircuitryDevToolsExtension()`, and `CircuitryDevTools` in `packages/circuitry_devtools_extension` and direct users to call `CircuitRegistry.instance.registerVmServiceExtensions()` / `unregisterVmServiceExtensions()` from `package:circuitry/circuitry.dart` (re-exported by `package:circuitry_flutter/circuitry_flutter.dart`), keeping `circuitry_devtools_extension` strictly as an unimported `dev_dependency` discovered via `extension/devtools/config.yaml`.
- **Reason:** Importing a `dev_dependency` inside `lib/` triggers `depend_on_referenced_packages`, breaking strict `flutter analyze --fatal-infos --fatal-warnings`, release builds, and `pub publish`. Because the wrapper functions only delegate to `CircuitRegistry.instance`, calling the core API directly eliminates the lint trap with zero runtime changes.
- **Alternative:** Moving `circuitry_devtools_extension` into `dependencies` (risks bundling/pulling dev tooling transitively) or removing the functions immediately (breaking change without a deprecation cycle).

## 2026-12-12: Immutable Built Circuits Require Full Recompilation on Wire Changes

- **Status:** agreed
- **Choice:** Treat a compiled `Circuit` as immutable for its lifetime. `CircuitProvider` recompiles only when its `wires` list changes (compared with `listEquals`); it intentionally offers no wire replacement, instance overriding, or live container reconfiguration API.
- **Reason:** Mutable wire or instance replacement on an already-built container creates conflicting lifecycle ownership, disposal-ordering hazards, and instance leaks. Changing any wire requires re-evaluating the full dependency graph and disposing the previous container in reverse topological order.
- **Alternative:** In-place wire swapping or instance overriding on a live circuit was rejected due to lifecycle-ownership ambiguity and leakage risks.

## 2026-11-15: Monorepo Foundation and Platform Architecture

- **Status:** agreed
- **Choice:** Scaffold a native Dart pub workspace containing pure Dart `packages/circuitry` and Flutter companion `packages/circuitry_flutter`.
- **Reason:** Keeps the core graph DI engine platform-agnostic (CLI, server, web) while giving Flutter apps native lifecycle integration.
- **Alternative:** Single monolithic Flutter-dependent package or codegen-based DI (`build_runner`).

## 2026-11-15: Modular Package Decomposition and Modern Constructors

- **Status:** agreed
- **Choice:** Decompose package implementations into modular `lib/src/` units with barrel exports, adopting Dart 3.14+ concise and primary constructors (intermediate `part` directives superseded by the subsequent `connect(circuit)` decision).
- **Reason:** Isolates domain responsibilities and leverages modern Dart constructor syntax without boilerplate.
- **Alternative:** Flat single-file library structure or legacy verbose constructor syntax.

## 2026-11-15: Encapsulation of Intermediate Builders and Internal Factories

- **Status:** agreed
- **Choice:** Hide `WireBuilder`, `AsyncWireBuilder`, and internal factory typedefs from the `lib/circuitry.dart` barrel export.
- **Reason:** Keeps intermediate accumulator chaining types out of the public API while keeping classes public in `src/wire.dart` to satisfy Dart lint rules.
- **Alternative:** Exposing builder classes publicly or making them library-private and triggering linter warnings.

## 2026-11-15: Elimination of part / part of and Introduction of wire.connect(circuit)

- **Status:** agreed
- **Choice:** Use independent modular libraries with package imports and define typed `connect(Circuit circuit)` on `Wire<T>` and `AsyncWire<T>`.
- **Reason:** Eliminates brittle `part` directives, removes `FutureOr` from base wire, and enables exhaustive pattern matching in `Circuit`.
- **Alternative:** Retaining `part` files or using generic `FutureOr` on base `CircuitWire`.

## 2026-11-15: Package Metadata and Discovery Topics

- **Status:** agreed
- **Choice:** Configure pubspec metadata with deep tree links, issue tracker labels, and discovery topics.
- **Reason:** Maximizes pub.dev discoverability and score compliance for monorepo packages.
- **Alternative:** Generic repository links without package-scoped issue routing.

## 2026-11-15: Package Examples and Visual Architecture Assets

- **Status:** agreed
- **Choice:** Add standalone runnable examples in each package and maintain visual SVG and PNG architecture diagrams in `assets/`.
- **Reason:** Meets pub.dev score criteria and provides clear visual documentation across READMEs.
- **Alternative:** In-repo code snippets only without runnable standalone apps.

## 2026-11-16: Taggable CircuitProvider with O(1) Ambient Registry Map Merging (Issue #1)

- **Status:** superseded (by 2027-01-02 InheritedModel _CircuitScope with taggedStates and Release-Tree-Shaken CircuitErrorView)

## 2026-11-16: Compute-Optimized CI Workflows

- **Status:** agreed
- **Choice:** Restrict automated PR CI runs to review approval events (`pull_request_review: types: [submitted]`) and `workflow_dispatch`, while keeping automated runs on `push: branches: [main]`.
- **Reason:** Prevents redundant compute runs on draft or intermediate PR pushes while ensuring merged code is fully verified.
- **Alternative:** Running complete CI matrix on every commit push across all PR branches.

## 2026-11-17: Modular DAG Compiler and Container Decomposition (Issue #7)

- **Status:** agreed
- **Choice:** Extract DAG compilation and static validation into `CircuitGraph` in `src/graph.dart`, keeping `Circuit` in `src/circuit.dart` focused on runtime instance management and lifecycle execution.
- **Reason:** Separates static graph analysis from runtime instance caching and wave execution, enabling isolated testing of graph validation.
- **Alternative:** Keeping all graph compilation and container logic in a single monolithic `Circuit` class.

## 2026-11-17: Fail-Fast AsyncWave Resolution with Immediate Rollback

- **Status:** superseded (by 2027-01-02 Collect-All AsyncWave Resolution with AsyncInitializationException)

## 2026-11-17: On-Demand Introspection and Compile-Time Reverse Adjacency (Issue #4)

- **Status:** superseded (by 2027-01-02 Read-Only CircuitGraphView, Lazy Reverse Adjacency, and Snapshot Introspection)

## 2026-11-17: Ambient CircuitRegistry and VM Service Extension Endpoints (Issue #11)

- **Status:** agreed
- **Choice:** Maintain ambient `CircuitRegistry` and VM Service extension handlers (`ext.circuitry.*`) in pure Dart `packages/circuitry`, disabled by default and activated explicitly via `registerVmServiceExtensions()`. In profile and release modes or when disabled, `CircuitRegistry` methods and properties are complete no-ops, with VM service extensions omitted and telemetry calls tree-shaken by the compiler for zero memory and runtime overhead.
- **Reason:** Provides pure Dart VM Service inspection endpoints across all runtimes without adding Flutter SDK dependencies or web build bloat to `circuitry`.
- **Alternative:** Automatic registration on `Circuit.build`, which binds extension handlers unconditionally.

## 2026-11-17: Standalone Opt-In Companion DevTools Extension Package (Issue #5)

- **Status:** agreed
- **Choice:** Package and publish the DevTools Extension as an independent companion package in `packages/circuitry_devtools_extension`, containing the extension UI, `extension/devtools/` configuration, pre-built web bundle, and public registration/deregistration methods (`registerCircuitryDevToolsExtension`, `unregisterCircuitryDevToolsExtension`). Users opt into DevTools inspection by adding `circuitry_devtools_extension` to `dev_dependencies` and calling `registerCircuitryDevToolsExtension()`.
- **Reason:** Keeps `circuitry` (~28 KB) and `circuitry_flutter` (~25 KB) ultra-lightweight runtime dependencies without forcing users to download the ~44 MB uncompressed compiled web bundle. Only developers who explicitly add the extension to `dev_dependencies` download the DevTools assets, which DevTools discovers automatically from `package_config.json`.
- **Alternative:** Bundling the precompiled web assets inside `packages/circuitry` (superseded, forced a multi-megabyte web archive on all users) or `packages/circuitry_flutter`.

## 2026-11-24: Type-Indexed Fast-Path and Single-Hash Hot-Path Retrieval

- **Status:** agreed
- **Choice:** Store untagged singletons exclusively in `Map<Type, Object?> _untaggedInstances` and tagged singletons exclusively in `Map<WireKey, Object?> _instances`, using a private `_nullSentinel` to distinguish cached `null` from a cache miss in a single-hash lookup (`final cached = _untaggedInstances[T]; if (cached != null) ...`).
- **Reason:** Eliminates record tuple allocations `(T, null)` on every `circuit.get<T>()` read and avoids double-hash traversals (`containsKey` + `[]`). Benchmarks proved a 267%–332% throughput improvement (from 7.9M ops/sec to 32.1M–34.1M ops/sec) and reduced lookup latency from 126 ns down to 29–31 ns with zero API breaking changes.
- **Alternative:** Rewriting DAG compilation wave bucketing into a manual bucket loop was rejected after empirical benchmarking revealed it added list allocation overhead and was up to 25% slower on small graphs (10–35 nodes) compared to Dart's optimized iterable filtering.

## 2026-11-24: DevTools Extension Performance Overhaul (Isolates, Cached Geometry, Zero-Allocation Splines, Scoped Rebuilding)

- **Status:** superseded (by 2027-01-02 DevTools Direct Web Parsing, Leaf-Weighted Critical Path, and Inherited Host Theme)
- **Choice:** Overhaul `circuitry_devtools_extension` performance by:
  1. Offloading graph JSON deserialization and multi-format exporters (Mermaid, JSON schema, SVG markup) to background isolates via Flutter foundation `compute()`.
  2. Pre-computing and caching DAG layout geometry in `_DagCanvasLayout`, eliminating runtime `Path` and `Paint` allocations during pan/zoom gestures at 60/120 FPS.
  3. Batching edge render calls (single `canvas.drawPath` for unselected graphs, batched dimmed paths for selections).
  4. Scoping rebuilds with isolated `ListenableBuilder`s and wrapping all split panes (`CircuitNavigator`, `DevToolsAreaPane`, `WireDetailDrawer`, `DevToolsToolbar`) and `InteractiveViewer` in `RepaintBoundary` layers.
  5. Debouncing search field inputs with a 150ms timer to prevent synchronous layout and filtering thrashing on every keystroke.
- **Reason:** Direct user testing identified noticeable clunkiness, GC churn, and UI lag caused by monolithic scaffold-level rebuilds, unthrottled search inputs, per-frame spline allocations during gestures, and main-thread serialization of large graphs.
- **Alternative:** Maintaining monolithic screen rebuilds or calculating Bézier paths on every frame of canvas panning.

## 2026-11-24: Flutter CircuitProvider listener Callback and CircuitBuilder Widget

- **Status:** agreed
- **Choice:** Add an optional `CircuitStateListener listener` callback to `CircuitProvider` and introduce `CircuitBuilder<T>` in `packages/circuitry_flutter` (with `.tagged()` constructor and `circuitTag` support).
- **Reason:** Separates one-off side effects (snackbars, navigation, telemetry) from widget tree building to prevent Flutter layout lifecycle violations, while allowing leaf widgets to localize dependency extraction without wide screen-level rebuilds or `CircuitProvider.of` boilerplate. Container-level factories in core pure Dart `circuitry` were rejected under the "Both or None" principle to avoid asymmetric sync-only factory compromises without `getAsync`.
- **Alternative:** Executing side effects inside `builder` (causes setState/Navigator build errors) or reading dependencies solely at screen root via `CircuitProvider.of(context)`.

## 2026-11-24: CircuitAction Blueprint and TriggerWire Action Singleton Recipes

- **Status:** agreed
- **Choice:** Introduce the `CircuitAction` blueprint marker interface and the dedicated `TriggerWire<T extends CircuitAction>` recipe class with `TriggerWireBuilder`, enforcing at compile time that wired action types implement `CircuitAction`. Trigger wires are evaluated lazily on first access via `circuit.get<T>()`, memoized as singletons in the circuit, and participate in DAG compile-time validation, cycle detection, topological levels, and reverse-wave disposal. Container retrieval remains strictly synchronous (`circuit.get<T>()`).
- **Reason:** Provides a first-class, type-safe blueprint for executable actions and callable domain services without polluting `Wire` or `AsyncWire` with `.action` or `.toAction` APIs. Instantiating the action once on first access and retaining it eliminates garbage collection churn and memory allocation overhead on subsequent invocations. Actions implement native Dart callable signatures (`call(...)`) with arbitrary parameters and return types (sync or async) without boxing into generic input/output tuples or restricting nullability.
- **Alternative:** Container-level transient factory recreation on every `get()` was rejected due to excessive memory and GC churn, as well as the impossibility of asynchronous factories without introducing `getAsync`. Generic callback registration was rejected because arbitrary functions lack traceability, debugging metadata, and dependency structure. Adding `.action`/`.toAction` to `Wire` was rejected as API bloat.

## 2026-11-24: First-Party Analyzer Plugin via analysis_server_plugin

- **Status:** agreed
- **Choice:** Scaffold `packages/circuitry_analyzer_plugin` using the official `package:analysis_server_plugin` framework, registering warning-level rules (`circuitry_duplicate_wire`, `circuitry_missing_wire`, `circuitry_prefer_trigger_wire`, `circuitry_avoid_async_in_wire`) enabled by default without requiring `diagnostics:` YAML entries.
- **Reason:** Shifts runtime DAG validation (duplicate keys, missing dependencies) and best practices (trigger wire enforcement, async in sync wire detection) into real-time edit-time diagnostics across Dart/Flutter IDEs (VS Code, Android Studio, IntelliJ) and CLI tooling (`dart analyze`, `flutter analyze`). Running directly within the Dart Analysis Server's isolated plugin worker eliminates third-party background runners or external processes.
- **Alternative:** `custom_lint` was rejected because it requires third-party daemon processes and separate CLI commands (`dart run custom_lint`) rather than native Dart SDK analysis server integration.

### Architecture Sketch

Circuitry is architected as an offline, zero-codegen runtime dependency graph compiler. `packages/circuitry` defines declarative dependency recipes (`Wire<T>`, `AsyncWire<T>`, `TriggerWire<T extends CircuitAction>`), record tuple keys `(Type, Enum?)`, and accumulator builders (`takes<A>().to(...)`), validated and compiled by `Circuit.build(wires)` into a Directed Acyclic Graph (DAG) with parallel topological wave resolution and reverse-wave disposal. `packages/circuitry_flutter` bridges this compiled container to the Flutter widget hierarchy via `CircuitProvider`, managing asynchronous build lifecycles, didUpdateWidget epoch race prevention, and unmount cleanup. For full architectural details, see [architecture.md](architecture.md).
