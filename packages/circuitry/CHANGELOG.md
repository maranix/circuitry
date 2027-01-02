# Changelog

## 0.6.0

### Breaking Changes
- **Collect-All Async Wave Resolution**: `_resolveAsyncWaves` now uses `Future.wait(eagerError: false)` so all in-flight wires settle before reverse-wave rollback, throwing a single `AsyncInitializationException` (with `waveLevel`, `keys`, `errors`, `stackTraces`, `rollbackErrors`, and formatted `toString()`) for one or more wave failures.
- **Empty Graph `maxLevel`**: `CircuitGraphView.maxLevel` and `CircuitIntrospection.maxWaveLevel` now return `-1` for empty graphs instead of `0`; `wiresAtLevel`/`asyncWiresAtLevel` throw `RangeError` for out-of-range indices.
- **Read-Only `CircuitGraphView`**: `Circuit.graph` now returns the read-only `CircuitGraphView` interface while `CircuitGraph` stays internal and immutable after `compile()`.
- **Narrowed Builder `.to<T>`**: Dropped `K extends Enum` from `.to<T>(..., {Enum? tag})` so single explicit type arguments compile (trading off dot-shorthands on `.to`).
- **Disabled `handleGetCircuits` Response**: `CircuitRegistry.handleGetCircuits` now returns a `ServiceExtensionResponse.error` when disabled or outside debug mode instead of an empty list.

### Fixes
- Guard `computeTopologicalLevels()` against cycles even when called directly; trim and freeze runtime cycle paths.
- Fix `WireDescriptor` equality and `hashCode` to include `dependencies`.
- Make `CircuitIntrospection.of(circuit)` a true immutable point-in-time snapshot of `isInitialized` without retaining live instances or affecting `forceResolveWire`.
- Assign collision-free deterministic node IDs, escape labels, and deduplicate edges in `toMermaid()`.
- Deduplicate identical dependency keys in wire builders; guard re-entrant `dispose()` during sync resolution; await in-flight `_disposeFuture` on concurrent `dispose()`.
- Add `WireDisposalError`, populate `DisposalException.entries` with `key`/`waveLevel`/`error`/`stackTrace`, preserve `rollbackErrors` on `AsyncInitializationException` instead of swallowing rollback disposal failures, and include full per-failure stack-trace formatting in `toString()`.
- Forward non-`DisposalException` rollback errors, `DisposalException` alongside non-`AsyncInitializationException` build errors, and re-entrant sync factory / late-resolving `AsyncWire` disposal failures (including non-`void` `Future` rejections) to `Zone.current.handleUncaughtError` instead of dropping them.
- Harden `CircuitRegistry` with `_CircuitEntry`, `CircuitStatus` (`building`, `ready`, `failed`, `disposed`), `isEnabled` (deprecating `areExtensionsRegistered`), non-`ready` and ambiguous-key guards in `forceResolveWire`, and proper unexpected-error propagation in `registerVmServiceExtensions()`.

### Performance
- Store untagged singletons exclusively in `_untaggedInstances` with `_nullSentinel` (eliminating duplicate writes into `_instances`).
- Compute `reverseDependencies` lazily on first access so uninspected release builds pay zero compile-time cost.
- Switch graph DFS/BFS traversals to iterative loops and precompute `toMermaid()` IDs/labels in a single pass.

### Cleanup
- Merge `src/extensions.dart` (`WireKeyFormatting`) into `src/wire.dart` and share `_WireBuilderBase` across builders.
- Share `benchmark/_harness.dart`, fix benchmark DAG counts, and modernize `example/main.dart`.

## 0.5.2

### Performance
- **Linear-Time Wave Bucketing**: `CircuitGraph.compile()` now assigns wires to `wiresByLevel` and `asyncWiresByLevel` in a single O(V) pass instead of filtering the full wire map once per topological level. Compiling a 1,000-node deep chain improved from ~56 ms to ~2 ms (~28x faster); shallow graphs are unchanged.
- **Cheaper Compilation Benchmarks**: The DAG compilation benchmark generator now produces genuinely multi-wave graphs (previously every node depended on a root, yielding a single wave), and adds a 1,000-node deep-chain benchmark to guard against quadratic regressions.
- **Single-Snapshot Introspection JSON**: `CircuitIntrospection.toJson()` builds one descriptor snapshot and derives `wires`/`waves` from it, avoiding duplicated descriptor construction and initialization checks.
- **Precomputed Sort Labels**: `CircuitGraph.topologicalOrder` formats each wire key once per ordering instead of per comparator invocation.

### Fixes
- Emit the `circuit_failed` DevTools telemetry event before disposing a failed circuit. Previously disposal unregistered the circuit first, so the failure event was silently dropped.

## 0.5.1

### Documentation
- Added [`circuitry_analyzer_plugin`](https://pub.dev/packages/circuitry_analyzer_plugin) setup instructions to `README.md` for edit-time static DAG validation and best-practice lints.

## 0.5.0

### Performance
- **Type-Indexed Fast-Path for Untagged Singletons**:
  - Maintained dedicated `_untaggedInstances` mapped directly by canonical Dart `Type` to eliminate runtime record tuple `(T, null)` allocations on every `circuit.get<T>()`.
  - Achieved ~78% lower lookup latency (from 126.6 ns down to 24.9–28.3 ns) and 4.5x higher throughput (>35M–40M ops/sec) with zero nursery heap allocations.
- **Single-Hash Assignment Lookups**:
  - Replaced double-hash traversals (`containsKey` + `[]`) with single-lookup assignment (`final cached = _instances[key]; if (cached != null) return cached;`) in runtime resolution and topological depth computation.
- **Reproducible Benchmark Suite**:
  - Added standalone benchmark suite in `benchmark/` covering monomorphic, polymorphic/interleaved retrieval, and DAG compilation with dead-code elimination protection and loop overhead calibration.

## 0.2.0

### Features
- **Ambient `CircuitRegistry` & DevTools Integration**:
  - Automatically tracks `Circuit` instances in debug mode (`assert(...)`), tracking status, wire resolution counts, and lifecycle events.
  - Exposes `registerVmServiceExtensions()` and `unregisterVmServiceExtensions()` for explicit Dart VM Service extension lifecycle control:
    - `ext.circuitry.getCircuits`: Lists all active circuits, descriptors, and metadata.
    - `ext.circuitry.getCircuitGraph`: Returns full graph schema, waves, wire details, dependencies, and resolution timings.
    - `ext.circuitry.forceResolveWire`: Triggers on-demand wire resolution across the VM Service protocol.
  - Streams real-time lifecycle events via `developer.postEvent('Circuitry', ...)`.
  - Added optional `debugTag` identifier to `Circuit.build(wires, debugTag: '...')` for multi-circuit identification in DevTools.
  - Decoupled the 15 MB compiled DevTools extension web bundle into the opt-in `circuitry_devtools_extension` package, reducing `circuitry` package archive size to ~28 KB.
  - Zero-overhead in profile and release builds: assertions are disabled, `CircuitRegistry` methods and properties become no-ops, and telemetry call sites are fully tree-shaken by the compiler.
- **Core Introspection API & Exporters**:
  - Precomputes reverse dependency adjacency in `CircuitGraph.compile()` for instant O(1) direct and transitive queries.
  - Added `circuit.inspect()` returning an immutable `CircuitIntrospection` snapshot with `dependentsOf`, `dependenciesOf`, `transitiveDependentsOf`, `transitiveDependenciesOf`, and topological order queries.
  - Built-in visual diagram generation via `toMermaid()` producing valid Mermaid flowchart syntax with wave subgraphs and edge arrows.
  - Built-in structured JSON serialization via `toJson()` for exporting graph schemas.
  - Zero release overhead: 100% tree-shaken when unused in production code.
- **Fail-Fast Async Wave Resolution with Immediate Rollback**:
  - Parallel topological wave execution now uses `Future.wait` with `eagerError: true` to fail immediately upon the first encountered error instead of waiting for long-running concurrent sibling wires.
  - Enhanced lifecycle rollback safety: automatically tears down already resolved instances in reverse topological order, and disposes late-completing in-flight wires (`if (_isDisposed) await wire.disposeInstance(...)`) to prevent resource leaks and unhandled exceptions.
- **Modular DAG Compiler & Container Decomposition**:
  - Separated static graph validation and compilation (`CircuitGraph` in `src/graph.dart`) from runtime instance caching and lifecycle execution (`Circuit` in `src/circuit.dart`).
  - Extracted helper modules `src/utils.dart` and `src/extensions.dart`.
  - Migrated engine codebase to modern Dart 3.14+ primary and concise constructors, switch expressions, and contextual dot-shorthands.

## 0.1.0

Initial release of Circuitry: a pure Dart 3.14+ zero-codegen, Directed Acyclic Graph (DAG) based dependency injection engine.

### Features
- **Zero-Codegen & Reflection-Free**: Pure modern Dart without code generation, mirrors, or reflection.
- **Record Tuple Keys (`WireKey`)**: Strongly typed wire keys `(Type, Enum?)` supporting dot-shorthands (e.g. `tag: .prod`) and distinct registrations of the same generic Dart type.
- **Declarative Wires**:
  - `Wire<T>`: Synchronous, lazy singletons constructed on first access or when required by dependent wires.
  - `AsyncWire<T>`: Asynchronous singletons resolved during `Circuit.build(wires)` with lifecycle hooks (`onDispose`).
- **DAG Static Validation**: Pre-execution verification preventing invalid dependency graphs:
  - Detects duplicate wire keys (`DuplicateWireException`).
  - Identifies missing dependencies (`MissingWireException`).
  - Detects dependency cycles with exact cycle paths (`CircularDependencyException`).
- **Parallel Topological Wave Resolution**: Asynchronous singletons are resolved concurrently level-by-level using `Future.wait`, rolling back and disposing previously created instances if an error occurs during build.
- **Type-Safe Accumulator Chaining**: Fluent dependency declarations with `Wire.takes<A>()`, `Wire.takesTagged<B, K>(tag)`, `AsyncWire.takes<A>()`, and `AsyncWire.takesTagged<B, K>(tag)`. Supports constructor tear-offs (`.to(Service.new)`) and destructuring nested tuples for multiple dependencies.
- **Reverse Topological Wave Disposal**: Idempotent teardown in reverse dependency waves (`leaves -> roots`), awaiting parallel asynchronous `onDispose` hooks and aggregating failures into `DisposalException`.
