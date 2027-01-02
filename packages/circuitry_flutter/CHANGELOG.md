# Changelog

## 0.6.0

### Breaking Changes (Re-exported from `circuitry`)
- **`AsyncInitializationException`**: Async wave resolution now uses `Future.wait(eagerError: false)` so all in-flight wires settle before reverse-wave rollback, throwing a single `AsyncInitializationException` (`waveLevel`, `keys`, `errors`, `stackTraces`, `rollbackErrors`, and formatted `toString()`).
- **Read-Only `CircuitGraphView`**: `Circuit.graph` now exposes the read-only `CircuitGraphView` interface; `CircuitGraph` remains internal and immutable after `compile()`.
- **Narrowed Builder `.to<T>`**: Dropped `K extends Enum` from `.to<T>(..., {Enum? tag})` so single explicit type arguments compile.
- **Empty Graph `maxLevel == -1`**: `CircuitGraphView.maxLevel` and `CircuitIntrospection.maxWaveLevel` now return `-1` for empty graphs instead of `0`; `wiresAtLevel`/`asyncWiresAtLevel` throw `RangeError` for out-of-range indices.

### Features
- **`InheritedModel` `_CircuitScope`**: Switched `_CircuitScope` to `InheritedModel<Object>` with `taggedStates` as the single source of truth and memoized merges, isolating rebuilds per tag (or untagged scope).
- **`CircuitErrorView`**: Added a pure-widgets (zero Material dependency) error view gated strictly behind `kDebugMode` so profile/release builds tree-shake all dependency details and render a minimal fallback.

### Fixes
- Preserve same-tag lexical shadowing during `CircuitBuilding` and `CircuitFailure` instead of leaking an outer ready ancestor circuit.
- Report async `circuit.dispose()` failures via `FlutterError.reportError` instead of discarding them.
- Snapshot `_lastWires` in `CircuitProvider` to detect in-place mutation of caller-owned wire lists.
- Guard `didUpdateWidget` `CircuitBuilding` listener microtasks against duplicate/stale transitions and remove the redundant `setState` call.
- Distinguish absent, `CircuitBuilding`, and `CircuitFailure` states in `CircuitProvider.of` `StateError` messages (omitting error details outside `kDebugMode`).

### Dependencies
- Bump `circuitry` dependency constraint to `^0.6.0`.

### Cleanup
- Collapsed `_CircuitWireProvider` + `_CircuitWireStateful` into a single `StatefulWidget` hop.
- Modernized `CircuitBuilder.tagged` (`const new tagged`) and improved `CircuitReady.toString()`.
- Fixed inline-wire and `LoggerService.wire` traps in README/example, documented `listener` `BuildContext` and `Wire` recipe identity/isolation semantics, and tightened `example/analysis_options.yaml`.

## 0.5.2

### Fixes
- Dispatch `CircuitProvider.listener` callbacks outside the widget build phase, so listeners can safely trigger navigation, show snackbars, or mutate UI state when `wires` change.
- Forward fully-qualified enum tags (e.g. `AppScope.global`) as DevTools debug labels and keep `CircuitRegistry` labels synchronized when `tag` changes without recompiling wires.

### Documentation
- Corrected the `CircuitProvider` quickstart and feature list to use `tag` instead of the removed `debugTag` parameter, and clarified that `CircuitProvider.value` does not register its container with `CircuitRegistry`.

## 0.5.1

### Documentation & Dependencies
- Added [`circuitry_analyzer_plugin`](https://pub.dev/packages/circuitry_analyzer_plugin) setup instructions to `README.md` for edit-time static DAG validation across `CircuitProvider` and `Circuit.build`.
- Updated `circuitry` dependency constraint to `^0.5.1`.

## 0.5.0

### Changes
- **Dependency Update**:
  - Bumped core engine dependency to `circuitry: ^0.5.0` to take advantage of type-indexed fast-path retrieval throughput improvements.

## 0.2.0

### Features
- **Taggable Scopes & O(1) Nested Lookup**:
  - `CircuitProvider` now accepts an optional `tag: Enum` property (e.g. `tag: AppScope.global`).
  - Merges tagged containers into an ambient `Map<Enum, Circuit>` scope down the widget tree.
  - Descendants can query ancestor tagged containers in O(1) via `CircuitProvider.of(context, tag: ...)` and `CircuitProvider.maybeOf(context, tag: ...)` without expensive ancestor tree walking.
  - Automatically reacts to ancestor tagged circuit updates while maintaining local untagged provider shadowing.
- **DevTools Debug Tag Forwarding**:
  - `CircuitProvider` accepts an optional `debugTag: String` and forwards it to `Circuit.build(wires, debugTag: debugTag)` for named inspection in Dart and Flutter DevTools.
- **Dependency Update**:
  - Bumped core engine dependency to `circuitry: ^0.2.0`.
- **Refactoring & Modern Dart Idioms**:
  - Migrated internal widgets and state representations to Dart 3.14+ primary constructors and exhaustive switch expression pattern matching.

## 0.1.0

Initial release of Circuitry Flutter: the Flutter companion package for Circuitry.

### Features
- **Pure Dart Core Re-export**: Re-exports `package:circuitry/circuitry.dart` so Flutter applications only need to depend on `circuitry_flutter`.
- **Sealed `CircuitState` Hierarchy**: Pattern match `CircuitBuilding`, `CircuitReady`, and `CircuitFailure` using modern Dart 3 switch expressions.
- **Asynchronous Build Lifecycle (`CircuitProvider`)**: Asynchronously compiles `CircuitWire` recipes, displays loading/splash UI while resolving, and wraps child widgets in an internal `InheritedWidget` scope once ready.
- **Monotonic Epoch Race Prevention**: Safely handles dynamic wire updates (`didUpdateWidget`) without race conditions, canceling and disposing superseded in-flight builds.
- **Automatic Unmount Cleanup**: Automatically tears down and disposes the active circuit when `CircuitProvider` is unmounted from the widget tree.
- **Synchronous Value Injection (`CircuitProvider.value`)**: Injects pre-compiled `Circuit` instances for widget test harnesses or sub-trees without managing lifecycle disposal.
- **Explicit Scoped Accessors**: Context retrieval via `CircuitProvider.of(context)` and `CircuitProvider.maybeOf(context)` without `BuildContext` extension pollution.
