# Circuitry Architecture

## Current Shape & Monorepo Layout

Circuitry is architected as an offline, zero-codegen runtime dependency graph compiler split into four packages under a unified Dart workspace:

```
circuitry/
├── packages/
│   ├── circuitry/                 # Pure Dart runtime dependency injection engine (~28 KB)
│   │   ├── benchmark/             # Performance benchmark suite (hot-path retrieval & compilation)
│   │   │   ├── _harness.dart
│   │   │   ├── compilation_benchmark.dart
│   │   │   └── retrieval_benchmark.dart
│   │   ├── lib/
│   │   │   ├── circuitry.dart     # Library entry point (wires, circuit, exceptions, CircuitGraphView, introspection, registry)
│   │   │   └── src/               # Modular source files
│   │   │       ├── circuit.dart   # Circuit container and runtime lifecycle
│   │   │       ├── exceptions.dart# CircuitException hierarchy with primary constructors
│   │   │       ├── graph.dart     # CircuitGraph (internal) & CircuitGraphView (public read-only view)
│   │   │       ├── introspection.dart # CircuitIntrospection snapshot, WireDescriptor, Mermaid/JSON export
│   │   │       ├── registry.dart  # CircuitRegistry, CircuitDescriptor, CircuitStatus, VM Service extensions
│   │   │       ├── utils.dart     # Internal formatting and utility functions
│   │   │       └── wire.dart      # WireKey, WireKeyFormatting, CircuitWire, Wire, AsyncWire, TriggerWire, CircuitAction, builders
│   │   └── test/                  # Unit tests (DAG validation, waves, laziness, disposal, registry)
│   ├── circuitry_analyzer_plugin/ # First-party Dart Analysis Server plugin
│   │   ├── lib/
│   │   │   ├── circuitry_analyzer_plugin.dart # Public export of plugin and rules
│   │   │   ├── main.dart          # Plugin entry point (top-level plugin variable)
│   │   │   └── src/
│   │   │       ├── plugin.dart    # CircuitryPlugin extends Plugin
│   │   │       ├── rules/         # AnalysisRule warning implementations
│   │   │       │   ├── circuitry_avoid_async_in_wire_rule.dart
│   │   │       │   ├── circuitry_duplicate_wire_rule.dart
│   │   │       │   ├── circuitry_missing_wire_rule.dart
│   │   │       │   └── circuitry_prefer_trigger_wire_rule.dart
│   │   │       └── utils/         # AST wire analysis utilities
│   │   └── test/                  # AnalysisRuleTest test suite (analyzer_testing)
│   ├── circuitry_devtools_extension/ # Standalone Flutter Web DevTools extension UI & companion package
│   │   ├── extension/             # Dart & Flutter DevTools extension configuration
│   │   │   └── devtools/
│   │   │       ├── build/         # Compiled Flutter Web extension bundle
│   │   │       └── config.yaml
│   │   ├── lib/
│   │   │   ├── circuitry_devtools_extension.dart # Doc-only library entry point
│   │   │   ├── main.dart          # DevToolsExtension web entry point
│   │   │   └── src/
│   │   │       ├── controllers/   # CircuitryDevToolsController state manager
│   │   │       ├── models/        # CircuitSummary, WireNode, CircuitGraphData, CircuitLifecycleStatus
│   │   │       ├── screens/       # CircuitryDevToolsScreen dashboard root
│   │   │       ├── services/      # CircuitryServiceClient seam (VM & Mock clients)
│   │   │       └── widgets/       # Navigator, DagCanvas, WireDetailDrawer, WaveWaterfallProfiler, Toolbar
│   │   └── test/                  # Model, controller, VM client, and widget test suite
│   └── circuitry_flutter/         # Flutter framework bridge
│       ├── lib/
│       │   ├── circuitry_flutter.dart # Library entry point and pure Dart re-export
│       │   └── src/               # Flutter bridge implementation
│       │       ├── circuit_builder.dart    # CircuitBuilder widget for localized leaf reads
│       │       ├── circuit_error_view.dart # Pure-widgets debug-only CircuitErrorView
│       │       ├── circuit_provider.dart   # CircuitProvider widget declarations and internal _CircuitScope
│       │       └── circuit_state.dart      # CircuitState sealed hierarchy
│       └── test/                  # Widget & lifecycle tests
├── examples/                      # 8 runnable pure Dart & Flutter workspace examples (see examples/README.md)
├── docs/
│   ├── decisions.md               # Architectural decision records
│   ├── architecture.md            # Detailed system architecture, seams, and module tree
│   └── plan.md                    # Active roadmap and implementation checklist
├── .github/workflows/ci.yml       # Automated format, analyze, and test verification
├── analysis_options.yaml          # Strict static analysis configuration
├── pubspec.yaml                   # Root pub workspace
├── website/                       # Astro Starlight + Vite+ documentation website
└── README.md
```

---

## Visual Architecture

![Circuitry Architecture](https://raw.githubusercontent.com/maranix/circuitry/main/assets/circuitry_architecture.png)

```mermaid
flowchart TD
  subgraph Declaration["1. Declarative Wires"]
    W1["Wire&lt;T&gt;<br/>(Lazy synchronous)"]
    W2["AsyncWire&lt;T&gt;<br/>(Topological async wave)"]
    W3["TriggerWire&lt;T&gt;<br/>(Action singleton)"]
    K["(Type, Enum?) Record Keys"]
    TC[".takes&lt;A&gt;().to(...) Chaining"]
  end

  subgraph Compilation["2. DAG Compiler &amp; Validation"]
    CB["Circuit.build(wires)"]
    CD["Cycle Detection (DFS)"]
    MD["Missing Dependency Check"]
    DD["Duplicate Key Check"]
  end

  subgraph Waves["3. Parallel Topological Waves"]
    Wave0["Wave 0 (Roots)<br/>Async: Config | Sync: Logger"]
    Wave1["Wave 1 (Services)<br/>Async: Database | Async: ApiClient"]
    Wave2["Wave 2 (Consumers)<br/>Sync: UserService | Sync: Orders"]
    Wave0 --> Wave1 --> Wave2
  end

  subgraph Container["4. Compiled Circuit Container"]
    CR["O(1) circuit.get&lt;T&gt;()"]
    TR["circuit.getTagged&lt;T, K&gt;(tag)"]
    LE["Lazy On-Demand Instantiation"]
    DISP["Reverse Wave Disposal (Wave 2 -&gt; 1 -&gt; 0)"]
  end

  subgraph Flutter["5. Flutter Bridge (circuitry_flutter)"]
    CP["CircuitProvider(wires: [...])"]
    CS["CircuitState Pattern Matching<br/>Building | Ready | Failure"]
    IS["InheritedModel Context Scope"]
    EP["Epoch Counter (Race Prevention)"]
    UM["Automatic Unmount Cleanup"]
  end

  Declaration --> Compilation
  Compilation --> Waves
  Waves --> Container
  Container --> Flutter
```

---

## Seams, Layer Boundaries & Decoupling Principles

### 1. Pure Dart Engine Independence
- `packages/circuitry` is completely decoupled from the Flutter SDK and UI frameworks.
- Imports strictly from `dart:core` and `dart:async`.
- Usable across all Dart deployment targets: command-line utilities, backend microservices, server frameworks (Shelf, Dart Frog), web apps, and native apps.

### 2. Flutter Framework Bridge
- `packages/circuitry_flutter` imports `circuitry` and `package:flutter/widgets.dart` / `package:flutter/foundation.dart`.
- Re-exports `package:circuitry/circuitry.dart` so Flutter consumers need only depend on `circuitry_flutter`.
- `sealed class const CircuitProvider._({super.key}) extends StatefulWidget` compiles directly inside `_CircuitWireProviderState` (single `StatefulWidget` hop; no `_CircuitWireStateful` intermediary). `_CircuitValueProviderState` holds a `_TaggedStatesCache` and caches `CircuitReady(widget.value)` so unchanged parent rebuilds allocate zero maps and preserve `state` equality.
- Encapsulates `InheritedModel<Object>` scoping within `_CircuitScope`, preventing `BuildContext` extension pollution and isolating rebuilds per tag (or private `_untaggedAspect`).
- Snapshots `_lastWires = List.unmodifiable(widget.wires)` in `initState` and on updates to detect in-place mutation of caller-owned lists, omitting redundant `setState` in `didUpdateWidget` (Flutter rebuilds immediately afterward).
- Implements `didUpdateWidget` epoch generation tracking to cancel and dispose superseded in-flight compilations when wire inputs change, routing all async disposal errors (`didUpdateWidget`, stale completions, and `dispose()`) to `FlutterError.reportError` via `_disposeCircuitSafely`.
- Exposes an optional `listener: (context, state)` callback on `CircuitProvider` for one-off side effects outside the build phase. `didUpdateWidget` only schedules a `CircuitBuilding` microtask when not already building, guarded by `mounted && scheduledEpoch == _compilationEpoch`. Because `listener`'s `BuildContext` sits **above** `_CircuitScope`, listeners pattern-match `CircuitReady(:final circuit)` from `state` rather than calling `CircuitProvider.of(context)`.
- Forwards fully-qualified provider tags (e.g. `AppScope.global`) to `Circuit.build(debugTag: ...)` and keeps the ambient `CircuitRegistry` label synchronized via `_debugTag` when `tag` changes while a circuit exists. (`CircuitProvider.value` does not re-register or re-label `value` in `CircuitRegistry`.)
- Provides `CircuitBuilder<T>` (and `const new tagged(...)`) to localize dependency extraction to leaf widgets with per-tag rebuild isolation via `InheritedModel`.
- Exports pure-widgets `CircuitErrorView` (`circuit_error_view.dart`, zero Material dependency). `build()` gates `_DebugCircuitErrorView` behind `if (!kDebugMode)` returning `const _ReleaseCircuitErrorFallback()`, so profile/release builds tree-shake all dependency names, wire keys, cycle paths, and stack traces.
- Propagates tagged ancestor states via memoized immutable map merging in `_CircuitScope`, enabling O(1) lookups across nested scopes without tree walking.

### 3. Nested Scopes & O(1) Ambient Registry Map Merging
When `CircuitProvider` widgets are nested (e.g., global app provider -> feature provider), descendants often need access to both their local feature container and ancestor containers:
- `CircuitProvider(tag: AppScope.global, ...)` and `CircuitProvider.value(tag: AppScope.feature, ...)` accept an optional `Enum? tag`.
- Each `_CircuitScope` extends `InheritedModel<Object>` and stores `Map<Enum, CircuitState> taggedStates` as the single source of truth (no separate `taggedCircuits` map).
- `_TaggedStatesCache` memoizes merged maps, returning `parent` directly when `tag == null`, reusing `_lastResult` when `identical(parent, _lastParent) && tag == _lastTag && state == _lastState`, and otherwise caching `Map<Enum, CircuitState>.unmodifiable({...parent, tag: state})`.
- `updateShouldNotify` checks `state != oldWidget.state || (!identical(taggedStates, oldWidget.taggedStates) && !mapEquals(taggedStates, oldWidget.taggedStates))`, while `updateShouldNotifyDependent` checks only requested aspects (`_untaggedAspect` compares `state`; `Enum` aspects compare `taggedStates[aspect]`), preventing unrelated tag changes from rebuilding unaffected consumers.
- Descendants access containers in **O(1)** via `InheritedModel.inheritFrom<_CircuitScope>(context, aspect: tag ?? _untaggedAspect)`:
  - `CircuitProvider.maybeOf(context)`: unwraps `CircuitReady(:final circuit)` from `scope.state`, else `null`.
  - `CircuitProvider.maybeOf(context, tag: AppScope.global)`: unwraps `CircuitReady(:final circuit)` from `scope.taggedStates[tag]`, else `null`.
  - `CircuitProvider.of(context, tag: ...)`: throws distinct `StateError` messages for absent vs `CircuitBuilding` vs `CircuitFailure` (both untagged and tagged), omitting `$error` outside `kDebugMode`.
- If two nested providers share the same tag, the nearer ancestor lexically shadows the outer ancestor in all states — including `CircuitBuilding` and `CircuitFailure` — because `taggedStates` stores `CircuitState` rather than only ready `Circuit` instances, while unrelated ancestor tags remain accessible in O(1).
- Sibling subtrees maintain isolated registries without leaking into each other.

```mermaid
flowchart TD
  subgraph Root["1. Global CircuitProvider (tag: AppScope.global)"]
    GCS["_CircuitScope (InheritedModel)<br/>state: Ready(GlobalCircuit)<br/>taggedStates: {global: Ready(GlobalCircuit)}"]
  end

  subgraph Nested["2. Feature CircuitProvider (tag: AppScope.feature)"]
    BCS["_CircuitScope (InheritedModel)<br/>state: Ready(FeatureCircuit)<br/>taggedStates: {global: Ready(GlobalCircuit), feature: Ready(FeatureCircuit)}"]
  end

  subgraph Descendant["3. Feature Descendant Widget"]
    BF["FeatureScreen"]
  end

  Root -->|"build reads parentScope O(1)<br/>memoized merge"| Nested
  Nested -->|"InheritedModel propagation"| Descendant

  BF -->|"CircuitProvider.of(context)<br/>aspect: _untaggedAspect -> O(1)"| BCS
  BF -->|"CircuitProvider.of(context, tag: .global)<br/>aspect: .global -> O(1)"| GCS
```

### 4. Record Tuple Keys (`WireKey = (Type, Enum?)`) & Hot-Path Type-Indexed Retrieval
- Dependency identifiers are Dart 3 record tuples.
- Untagged dependencies use `(T, null)`.
- Tagged dependencies constrain tags to enum values (`(T, K)` where `K extends Enum`).
- Enables multiple distinct registrations of the same generic Dart type without collisions. Because `Wire.tag`, `AsyncWire.tag`, `TriggerWire.tag`, and `takesTagged` infer `K` from the tag argument, Dart dot-shorthands (e.g. `tag: .prod`) require an explicit concrete enum context type (such as `Wire.tag<DatabaseService, Environment>(..., tag: .prod)`).
- **Single Untagged Instance Map & Type-Indexed Fast Path**: To eliminate record tuple allocation overhead and duplicate map writes, `Circuit` stores untagged singletons exclusively in `Map<Type, Object?> _untaggedInstances` and tagged singletons exclusively in `Map<WireKey, Object?> _instances`. A private `_nullSentinel` distinguishes a cached `null` instance from a cache miss in a single hash lookup. `circuit.get<T>()` queries `_untaggedInstances[T]` directly with zero record allocations (see `README.md` for measured AOT numbers), while `getTagged<T, K>(tag)` queries `_instances[(T, tag)]`.

### 5. Declarative Wire Recipes (`CircuitWire`, `Wire<T>`, `AsyncWire<T>`, `TriggerWire<T extends CircuitAction>`)
- `WireKeyFormatting` lives in `src/wire.dart` alongside the wire types and delegates to `formatWireKey`.
- `Wire<T>`: Synchronous lazy singletons, constructed on first read or when required by an `AsyncWire` during build.
- `AsyncWire<T>`: Asynchronous singletons resolved in parallel topological waves during `Circuit.build(wires)`.
- `TriggerWire<T extends CircuitAction>`: Actionable, callable singletons enforcing that `T` implements the `CircuitAction` blueprint marker interface at compile time. Instantiated lazily on first read, memoized in container storage (`_untaggedInstances` or `_instances`) for O(1) subsequent access without recreation/GC churn, and callable using native Dart `call(...)` syntax.
- Fluent accumulator chaining (`Wire.takes`, `AsyncWire.takes`, `TriggerWire.takes`, backed by shared `_WireBuilderBase` and internal `WireBuilder` / `AsyncWireBuilder` / `TriggerWireBuilder` hidden from public exports) deduplicates repeated dependency keys via `_deduplicateKeys` and allows type-safe dependency declarations:
  - 1-dependency accumulator passes directly to 1-arg constructor/tear-off (`.to(UserService.new)`).
  - Multi-dependency accumulator unpacks nested record tuples (`(deps) => OrderService(deps.$1, deps.$2)`).
  - Builder `.to<T>` takes `{Enum? tag}` (dropping `K extends Enum`) so single explicit type arguments such as `.to<UserService>(...)` compile, trading off dot-shorthands on `.to`.

### 6. DAG Static Validation & Parallel Topological Wave Resolution
- `Circuit.graph` exposes the read-only `CircuitGraphView` interface; `CircuitGraph` remains internal (`circuitry.dart` exports only `CircuitGraphView`) and becomes immutable after `compile()` (calling `compile()` a second time throws `StateError`).
- `Circuit.build(wires)` instantiates `CircuitGraph(wires)..compile()` to execute full DAG validation before instantiation:
  - Duplicate keys throw `DuplicateWireException` (checked in the same single pass that builds the wire map)
  - Missing dependencies throw `MissingWireException`
  - Cycles throw `CircularDependencyException` with trimmed, unmodifiable cycle paths (runtime resolution also trims and freezes cycle paths)
- `CircuitGraph` exposes validation methods (`validateDuplicates()`, `validateDependencies()`, `detectCycles()`, `computeTopologicalLevels()`) for isolated testing and maintenance. Both `detectCycles()` and `computeTopologicalLevels()` use iterative DFS (avoiding stack overflow on deep chains), and `computeTopologicalLevels()` guards against cycles even when called directly.
- Empty graphs return `maxLevel == -1`; `wiresAtLevel` and `asyncWiresAtLevel` throw `RangeError` for out-of-range indices (including empty graphs).
- Precomputes topological levels and wave buckets (`wiresByLevel`, `asyncWiresByLevel`) in a single pass over the wire map during `compile()`, keeping compilation O(V + E) even for deep dependency chains and providing O(1) wave access.
- Resolves `AsyncWire`s in parallel topological waves using `Future.wait(..., eagerError: false)`. All in-flight wires in a failing wave settle before `Circuit.build` emits `circuit_failed` and rolls back initialized instances in reverse topological order (disposing late-resolving wires if `dispose()` ran concurrently, forwarding late disposal errors and any rollback errors that cannot ride on `AsyncInitializationException.rollbackErrors` to `Zone.current.handleUncaughtError`), throwing a single `AsyncInitializationException` carrying `waveLevel`, `keys`, `errors`, `stackTraces`, and any `rollbackErrors` (`List<WireDisposalError>`) with the full per-failure report in `toString()`.
- If a synchronous factory re-entrantly calls `dispose()` during resolution, `_resolveSyncWire` skips caching and runs best-effort disposal on the returned instance, forwarding sync or async disposal failures to `Zone.current.handleUncaughtError`.

### 7. Reverse Topological Wave Disposal
- `Circuit.dispose()` performs idempotent teardown in reverse topological dependency waves (`leaves -> roots`), ensuring consumers are disposed before their underlying dependencies. Concurrent or repeated calls await the in-flight `_disposeFuture` and treat subsequent calls as safe no-ops. `isKeyInitialized`, `isInitialized`, and `isInitializedTagged` return `false` once `dispose()` begins.
- Executes `onDispose` callbacks concurrently across each level, aggregating failures into `DisposalException` (with `entries: List<WireDisposalError>` carrying `key`, `waveLevel`, `error`, and `stackTrace` alongside `keys`, `errors`, and `stackTraces`, sharing the same multi-failure `toString()` formatter as `AsyncInitializationException`).

### 8. Introspection & Lazy Reverse Adjacency Querying (Issue #4)
- `CircuitGraph` computes `reverseDependencies` (`depKey -> dependents`) **lazily** on first access rather than during `compile()`, so release builds that never call `inspect()` or `dependentsOf()` pay zero compile-time CPU or memory overhead. `dependentsOf(key, {bool transitive = false})` and `dependenciesOf(key, {bool transitive = false})` cache frozen direct dependencies and use iterative BFS for transitive queries.
- `circuit.inspect()` (`CircuitIntrospection.of(circuit)`) returns a true immutable point-in-time snapshot (`_CircuitIntrospectionSnapshot`) capturing `WireDescriptor` states (`isInitialized`, `isAsync`, `isAction`, `topologicalLevel`, `dependencies`), `waves`, `maxWaveLevel` (`-1` when empty), and `topologicalOrder`. It retains only the immutable `CircuitGraphView` so snapshots do not pin live singleton instances or affect `forceResolveWire`.
- `WireDescriptor` equality and `hashCode` include `dependencies` (element-wise comparison).
- `toMermaid({bool showStatus = true, bool groupByWave = true})` computes collision-free deterministic sanitized node IDs (adding `_2`, `_3`, ... suffixes on collision), escapes labels, and emits deduplicated edges in a single pass; `toJson()` serializes the snapshot directly.
- Zero runtime or memory overhead when uninspected; 100% tree-shaken by the Dart compiler in production release builds.

### 9. DevTools Integration & Ambient Registry (Issue #11)
- `CircuitRegistry` in `src/registry.dart` tracks live `Circuit` instances in `_CircuitEntry` records carrying `circuit`, mutable `debugTag`, and `CircuitStatus` (`building`, `ready`, `failed`, `disposed`), exposed via `CircuitDescriptor.status` exclusively in debug mode. In profile and release modes (when assertions are disabled), `debugTag`, `CircuitRegistry`, and all its methods and properties are complete no-ops, with VM service extensions omitted and telemetry calls tree-shaken by the compiler for zero memory and runtime overhead.
- `CircuitRegistry.instance.isEnabled` reports whether VM service extensions and telemetry are active (`areExtensionsRegistered` is `@Deprecated('Use isEnabled instead.')`).
- Standard Dart VM Service extensions (`ext.circuitry.getCircuits`, `ext.circuitry.getCircuitGraph`, `ext.circuitry.forceResolveWire`) are registered once per VM isolate via `CircuitRegistry.instance.registerVmServiceExtensions()` (`ArgumentError` for already-registered names is ignored while unexpected errors propagate without enabling telemetry).
- Calling `CircuitRegistry.instance.unregisterVmServiceExtensions()` sets `_enabled = false` to disable active extension responses (returning error responses) and silence live event streams. Because `dart:developer` has no `unregisterExtension` API, the handlers remain registered in the VM isolate while disabled (`clear()` behaves the same way for handler registrations).
- All three handlers return an error response when disabled or in profile/release modes. `handleForceResolveWire` rejects disposed circuits, non-`ready` circuits (`status != .ready`), missing keys, and ambiguous formatted keys matching more than one `WireKey`.
- Real-time container lifecycle events (`circuit_building`, `circuit_ready`, `circuit_failed`, `circuit_disposed`, `wire_resolved`) are streamed to the `'Circuitry'` extension stream via `developer.postEvent`. `onCircuitReady` and `onCircuitFailed` emit the entry's current `debugTag`.
- Automatic extension registration has been decoupled from `packages/circuitry` and `packages/circuitry_flutter` so the core DI engine remains an ultra-lightweight (~28 KB) pure Dart package without embedding the ~44 MB uncompressed DevTools web bundle.

### 10. DevTools Extension UI: Interactive DAG Visualizer & Wave Waterfall Profiler (Issue #5)
- Published as an optional opt-in companion package `circuitry_devtools_extension` (added under `dev_dependencies`).
- Contains the compiled Flutter Web extension bundle in `packages/circuitry_devtools_extension/extension/devtools/` and `config.yaml` so DevTools loads the extension tab seamlessly only when developers opt into it.
- Apps enable VM Service extensions directly via `CircuitRegistry.instance.registerVmServiceExtensions()` from `package:circuitry/circuitry.dart` (re-exported by `circuitry_flutter`), keeping `circuitry_devtools_extension` strictly as an unimported `dev_dependency` with zero runtime dependency on `circuitry`.
- Implemented using `package:devtools_extensions` and `package:devtools_app_shared`.
- Decouples UI rendering from the VM Service transport via the `CircuitryServiceClient` interface, with `VmCircuitryServiceClient` communicating over Dart VM Service protocol and `MockCircuitryServiceClient` providing offline testing and preview capabilities.
- **Circuit Navigator:** Multi-scope sidebar listing detected containers with tag badges (`[tag: AppScope.global]`), lifecycle state badges (`Ready`, `Building`, `Failed`, `Disposed`), and wire initialization counters.
- **Interactive DAG Canvas:** Arranges dependency nodes horizontally in distinct columns by topological wave level (Wave 0 roots to Wave $N$ consumers). Connects dependencies with smooth cubic Bézier splines via `CustomPainter`, illuminating transitive upstream dependencies (blue) and downstream dependents (purple) upon node selection, highlighting exact critical-path edges even when no node is selected, and dimming unrelated or filtered-out graph elements.
- **Node Anatomy & Status Styling:** Differentiates resolved singletons (green checkmark), sleeping lazy wires, in-flight async wires (amber spinner), action triggers (`TriggerWire`, teal play icon and action badge), and compilation failures (crimson error), with ellipsized fully-qualified enum tags and an empty-state view when `wires` is empty.
- **Wire Detail Drawer & Live Actions:** Displays full wire metadata with Material icons (plus `errorMessage` when present), wave level, interactive dependency links, and a "Force Initialize" action (disabled for disposed circuits) triggering `ext.circuitry.forceResolveWire` to instantiate sleeping lazy singletons or action triggers in real time.
- **Startup Wave Waterfall Profiler:** Renders a Gantt timeline of startup wave execution during `Circuit.build(wires)` (excluding uninitialized lazy and `TriggerWire` actions from startup latency), labels heuristic durations as `"Estimated Startup Latency"` when no measured `durationMs` exists, handles empty graphs (`0 ms` / `0 Waves`), and reports computed critical-path node counts regardless of the highlight toggle.
- **Toolbar & Exporters:** Provides debounced (150ms) search filtering by type or tag with an immediate clear button, status filters (`Unresolved Only`, `Async Only`, `Actions Only`, `Critical Path`), view mode switching, and multi-format diagram export (aligned Mermaid flowchart with collision-free IDs and label escaping, JSON schema, and XML-escaped SVG markup) with clipboard error handling.
- **High-Performance Rendering Architecture:**
  - **Direct Web Parsing & Export:** Parses VM service JSON payloads and formats Mermaid/JSON/SVG exports directly on the web runtime (without no-op Flutter Web `compute()` wrappers or redundant JSON roundtrips).
  - **Pre-Computed Geometry & Reused Paints:** Caches layout calculations and Bézier spline paths in `_DagCanvasLayout`, reuses `static final Paint` objects in `_DagEdgesPainter`, and disposes `_transformationController` on unmount.
  - **Batched Canvas Draw Calls:** Unselected unfiltered graph edges without critical-path highlights render in a single `canvas.drawPath` call using a combined path; highlighted states batch dimmed/default edges into single paths.
  - **Value-Gated Pane Rebuilding & Paint Isolation:** Uses a private `_SelectorBuilder<T>` around the single `CircuitryDevToolsController` alongside `RepaintBoundary` layers on split panes (`CircuitNavigator`, `DevToolsAreaPane`, `WireDetailDrawer`, `DevToolsToolbar`) and `InteractiveViewer`, avoiding unnecessary pane rebuilds while preserving a single state owner.
- Compiled via `dart run devtools_extensions build_and_copy` into `packages/circuitry_devtools_extension/extension/devtools/build/`.

### 11. First-Party Dart Analysis Server Plugin (`circuitry_analyzer_plugin`)
- Implemented as an official Dart Analysis Server plugin in `packages/circuitry_analyzer_plugin` using `package:analysis_server_plugin` and `package:analyzer`. Internal AST helpers live under `lib/src/utils/` and are not exported from `lib/circuitry_analyzer_plugin.dart`.
- Executes inside the Dart SDK Analysis Server's isolated plugin isolate, seamlessly surfacing diagnostics in IDEs (VS Code, Android Studio, IntelliJ) and during command-line analysis (`dart analyze`, `flutter analyze`) without third-party daemon processes or runner wrappers.
- Enabled in user projects via the top-level `plugins` section in `analysis_options.yaml`:
  ```yaml
  plugins:
    circuitry_analyzer_plugin: ^0.1.0
  ```
- **Package-Origin & Resolved Key Matching:** All rules verify declaring package URI (`package:circuitry/` or `package:circuitry_flutter/`), support prefixed imports (e.g., `as c`), read resolved `typeArgumentTypes` in `.takes()`/`.takesTagged()`, match tags via canonical `WireTag` identity (dot-shorthands, aliases, `const` enum refs, opaque dynamic tags), and ignore `InvalidType`/`DynamicType` to prevent false positives.
- **Default Warning Rules:** All rules are registered via `registry.registerWarningRule(...)`, giving them warning-level severity and enabling them by default without requiring `diagnostics:` YAML entries.
- **Rule Set:**
  1. `circuitry_duplicate_wire`: Statically detects duplicate wire keys `(Type, Enum?)` within `Circuit.build([...])` and `CircuitProvider(wires: [...])` list literals (skipping `InvalidType`/`DynamicType` and opaque dynamic tags).
  2. `circuitry_missing_wire`: Statically validates that every dependency declared via `.takes<T>()` / `.takesTagged<T, K>()` is fulfilled by another wire in the same static wire list. Deduplicates repeated missing deps, highlights the tag argument when the type exists with another tag, and safely skips lists with `SpreadElement`, `IfElement`, `ForElement`, `NullAwareElement`, non-wire expressions, `InvalidType` outputs, or opaque tags.
  3. `circuitry_prefer_trigger_wire`: `MultiAnalysisRule` enforcing `CircuitAction` blueprint conformance with distinct warnings for synchronous `Wire` and `AsyncWire` (noting `TriggerWire` is synchronous-only so async setup must move into an `AsyncWire` dependency).
  4. `circuitry_avoid_async_in_wire`: Warns when a synchronous `Wire(...)` factory returns a `Future<T>`, `FutureOr<T>`, or widened async return type, excluding `async*` generators returning `Stream<T>`.
- **Runtime-Only Cycle Detection:** Circular dependency detection is not performed statically by the analyzer plugin; cycles are detected at runtime during `Circuit.build(wires)` / `CircuitGraph.compile()` (throwing `CircularDependencyException`).
- **Hermetic Testing:** Verified with `package:analyzer_testing` (`AnalysisRuleTest`) and `package:test_reflective_loader`, providing fast unit test coverage without external processes.

---

## Verification & Commands

For workspace formatting, static analysis, and test commands, see [README.md#verification--commands](../README.md#verification--commands).
