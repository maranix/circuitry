# Changelog

## 0.6.0
- Align package version with the `0.6.0` monorepo release (bumped from `0.1.0`).
- **Breaking:** Internalize `src/utils/wire_analysis_utils.dart` (removed from public barrel export) and sync `test_helper.dart` with current `circuitry`/`circuitry_flutter` APIs.
- Bump `analysis_server_plugin` (`^0.3.27`), `analyzer` (`^14.8.0`), `analyzer_testing` (`^0.4.6`), and `test_reflective_loader` (`^0.6.0`).
- Verify `package:circuitry/` / `package:circuitry_flutter/` origin on all recognized types, remove substring `WireKind.matchSource` matching, and support prefixed imports (`as c`).
- Replace string-only tag matching with resolved `WireTag` canonical identity (supporting dot-shorthands, aliases, `const` variables, and opaque dynamic tags) and skip `InvalidType`/`DynamicType` to prevent false positives.
- Read resolved `typeArgumentTypes` in `.takes()` / `.takesTagged()`, bail out on `IfElement`/`ForElement`/`NullAwareElement`/opaque tags in `circuitry_missing_wire`, deduplicate repeated missing deps, and highlight tag arguments when the type exists under another tag.
- Exclude `async*` generators from `circuitry_avoid_async_in_wire` and report accurate `Future<T>`, `FutureOr<T>`, and widened return types.
- Convert `circuitry_prefer_trigger_wire` to `MultiAnalysisRule` with distinct synchronous `Wire` and synchronous-only `AsyncWire` diagnostics.

## 0.1.0

Initial release of `circuitry_analyzer_plugin`: the first-party Dart Analysis Server plugin for Circuitry.

### Features
- **Zero-Configuration Default Warning Rules** (built on `package:analysis_server_plugin`):
  - `circuitry_duplicate_wire`: Detects duplicate wire keys `(Type, Enum?)` within `Circuit.build([...])` and `CircuitProvider(wires: [...])`.
  - `circuitry_missing_wire`: Validates that `.takes<T>()` and `.takesTagged<T, K>()` dependencies are provided in static wire lists, safely skipping lists with spread elements (`...wires`) or dynamic expressions.
  - `circuitry_prefer_trigger_wire`: Flags classes implementing `CircuitAction` registered via `Wire` or `AsyncWire` instead of `TriggerWire`.
  - `circuitry_avoid_async_in_wire`: Warns when synchronous `Wire` factories return a `Future<T>`.
