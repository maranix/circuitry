# Circuitry Pre-1.0 Architectural Critique

A candid review of the structural bottlenecks, failure-handling gaps, and API friction in the current `0.6.x` architecture of Circuitry, intended as a clean-slate reference before designing `1.0`.

> **Core takeaway:** Circuitry's fundamental idea—a zero-codegen, DAG-backed dependency graph with topological waves, reverse-wave disposal, and pure-Dart portability—is genuinely rare in the Dart/Flutter ecosystem. The problems below are **architectural trade-offs**, not surface bugs. Addressing them before `1.0` gives a clean path to a much simpler, sharper, and more reliable engine.

---

## 1. Core Architectural Bottlenecks

### 1.1 Eager `AsyncWire` Resolution Blocks Entire Graph Startup
- **Where:** `Circuit._resolveAsyncWaves()` in [circuit.dart](packages/circuitry/lib/src/circuit.dart#L186-L214)
- **What happens:** `Circuit.build()` awaits **every** `AsyncWire` across every topological wave before returning the `Circuit`.
- **Why it hurts:** If any single `AsyncWire` takes 1–2 seconds to initialize (e.g., opening a secondary cache, warming analytics, connecting a feature-specific database), the entire container—and any Flutter UI waiting on `CircuitBuilding`—halts until it completes, even if the user never visits that feature.
- **Root cause:** This is the direct cost of guaranteeing that `circuit.get<T>()` is **100% synchronous**. Because `get<T>()` cannot return a `Future<T>`, every `AsyncWire` must finish before the circuit is exposed.
- **Design options for v1:**
  - **Native scoping** (move slow async wires into child scopes built only when needed).
  - **Lazy async resolution** (introduce an explicit async retrieval path such as `getAsync<T>()` or lazy async wires) if relaxing the sync-only retrieval invariant is acceptable.
  - **Optional eager vs. lazy policy** per wire so startup-critical resources resolve during build and everything else resolves on demand.

### 1.2 No Native Scoping in `packages/circuitry`
- **Where:** `_CircuitScope` in [circuit_provider.dart](packages/circuitry_flutter/lib/src/circuit_provider.dart)
- **What happens:** Scoping exists **only** inside `circuitry_flutter` via `Map<Enum, Circuit> taggedCircuits` on an `InheritedWidget`. Pure Dart `packages/circuitry` has zero concept of parent/child circuits.
- **Consequences:**
  1. Pure Dart apps (CLI tools, Shelf/Dart Frog servers with per-request scopes, game scenes, tests) get no scoping at all.
  2. Child wires cannot declare compile-time-validated dependencies on parent wires; consumers must manually thread instances or reach upward with `CircuitProvider.of(context, tag: ...)`.
  3. Flutter scope ergonomics leak `Enum` tag management into widget trees.
  4. Slow feature-level `AsyncWire`s cannot naturally live in a child scope backed by an already-ready root `Circuit`.
- **Design direction for v1:** Make parent/child scopes a first-class primitive in `packages/circuitry`. A child scope should validate its wires against `local ∪ parent` keys, reuse parent singletons without re-initializing them, and dispose *only* the instances it created.

### 1.3 Weak Build Failure Context & Silent Rollback Errors
- **Where:** `Circuit.build()` ([circuit.dart](packages/circuitry/lib/src/circuit.dart#L78-L96)), `_resolveAsyncWaves()` ([circuit.dart](packages/circuitry/lib/src/circuit.dart#L186-L214)), and [exceptions.dart](packages/circuitry/lib/src/exceptions.dart#L40-L44)
- **What actually happens today:**
  1. **Raw errors without wire context:** When an `AsyncWire` (or a synchronous dependency it pulls in) throws during `_resolveAsyncWaves()`, Circuitry rethrows the raw error directly. It does not attach the failing `WireKey`, topological wave level, or dependency chain.
  2. **Rollback disposal errors are silently swallowed:** On build failure, `Circuit.build()` calls `await circuit.dispose()` inside `catch (_) {}`. If teardown of a partially initialized wire fails during rollback, that failure disappears completely.
  3. **Late-resolving sibling errors are silently swallowed:** With `Future.wait(..., eagerError: true)`, siblings still in flight continue after the first failure. When they resolve on a disposed circuit, `wire.disposeInstance(instance)` is also wrapped in `catch (_) {}`.
  4. **`DisposalException` drops wire identity:** [DisposalException](packages/circuitry/lib/src/exceptions.dart#L40-L44) collects `List<Object> errors` and `List<StackTrace> stackTraces`, but does **not** record which `WireKey` (or wave level) threw each error.
- **Why it matters:** In production and complex graphs, knowing *which* dependency failed, *where* it sat in the DAG, *why* it failed, and *whether rollback succeeded cleanly* is essential for debugging.
- **Design direction for v1:**
  - Introduce structured error records (e.g., `WireFailure` / `DisposalErrorEntry`) carrying `key`, `waveLevel`, `error`, and `stackTrace`.
  - Wrap build failures with the failing `WireKey`, wave level, dependency path, original error/stack trace, and any rollback disposal failures.
  - Guarantee deterministic cleanup reporting during rollback instead of silent `catch (_) {}`.

### 1.4 Static Graph Rigidity vs. Structural Sharing (Graph Slicing)
- **Where:** `Circuit.build(wires, overrides: ...)` and `_mergeOverrides` in [circuit.dart](packages/circuitry/lib/src/circuit.dart#L59-L68) and [circuit.dart](packages/circuitry/lib/src/circuit.dart#L276-L309)
- **What happens:** `overrides` is only a pre-compile list merge helper. It validates internal duplicates, rejects unregistered keys, replaces matching entries, and compiles a brand-new `Circuit` from scratch—re-initializing every `AsyncWire` even when 95% of the graph is unchanged.
- **Important nuance:**
  - Re-running **CPU validation** (cycle detection / topological sort) is already cheap (~0.22 ms for 100 nodes in AOT).
  - The real waste is **re-running expensive `AsyncWire` initializers** (database connections, network handshakes, auth bootstrap) when only a subset of the graph changes.
- **Why simple reactive slicing is tricky:**
  - `CircuitGraph` already precomputes `reverseDependencies`, which gives the affected closure (`{overridden} ∪ transitive dependents`).
  - However, mutating or slicing live graphs introduces hard ownership questions: who disposes shared parent instances, what happens to stale references to replaced dependents, and how cycles introduced across the reused/replaced boundary are validated.
- **Design direction for v1:** Decide cleanly between:
  - **Immutable parent/child scopes** (much simpler lifetime ownership; handles most real-world reuse without reactive invalidation), **or**
  - **Explicit structural sharing / derived circuits** where derived circuits borrow unaffected singletons from a parent and own only newly created nodes in the affected closure.

---

## 2. API & Ergonomics Friction

### 2.1 `CircuitProvider(wires: () => [...])` Callback Syntax
- **Where:** `CircuitWiresBuilder` in [circuit_provider.dart](packages/circuitry_flutter/lib/src/circuit_provider.dart#L8-L13)
- **Why it exists:** `0.6.0` replaced `wires: List<CircuitWire>` with `wires: () => [...]` because the earlier `listEquals(widget.wires, oldWidget.wires)` triggered full teardown and recompilation whenever a parent widget rebuilt with an inline list literal.
- **Why it hurts DX:** Wrapping every declarative wire list in `() => [...]` looks awkward, feels unlike idiomatic Flutter widgets, and forces analyzer plugin workarounds (`_unwrapWiresList` in [wire_analysis_utils.dart](packages/circuitry_analyzer_plugin/lib/src/utils/wire_analysis_utils.dart#L368-L386)).
- **Alternatives for v1:**
  - A reusable `const`-constructible blueprint/module object (e.g., `CircuitModule` / `CircuitBlueprint`) with stable identity and zero allocations during `build()`, usable directly in both pure Dart and Flutter.
  - Plain `List<CircuitWire>` evaluated once on mount (reset via widget `Key`), or pre-built circuits passed via `CircuitProvider.value`.

### 2.2 Flutter `State.dispose()` Sync Constraint & `onDisposing`
- **Where:** `CircuitDisposalCallback` in [circuit_provider.dart](packages/circuitry_flutter/lib/src/circuit_provider.dart#L35-L42)
- **Context:** In Flutter's `StatefulElement.unmount()` (`packages/flutter/lib/src/widgets/framework.dart`), `state.dispose()` is called synchronously and immediately asserted to have called `super.dispose()`. Flutter never awaits an `async` `dispose()`.
  - Writing `await x.dispose(); super.dispose();` triggers a debug assertion failure once an `await` yields before `super.dispose()`.
  - Writing `super.dispose(); await x.dispose();` avoids the assertion, but everything after the first `await` is still detached/fire-and-forget.
- **Why it feels awkward:** `onDisposing` leaks a testing/lifecycle workaround (`void Function(Future<void> disposal)`) onto the primary `CircuitProvider` constructor simply because widget unmount cannot return a `Future<void>`.
- **Design direction for v1:** Keep the default Flutter lifecycle minimal (or expose disposal observability through an explicit controller/scope handle rather than cluttering `CircuitProvider`'s constructor).

### 2.3 Two-Generic `.to<T, K>()` vs. Split `.to<T>()` / `.toTagged<T, K>()`
- **Where:** `WireBuilder`, `AsyncWireBuilder`, and `TriggerWireBuilder` in [wire.dart](packages/circuitry/lib/src/wire.dart#L382-L403)
- **What happened:** Because Dart does not allow passing only the first type argument of a 2-generic method, `.to<T, K extends Enum>(..., {K? tag})` forced callers binding an interface to write `.to<MyRepo, Enum>(...)`. Splitting into `.to<T>()` and `.toTagged<T, K extends Enum>(..., {required K tag})` fixed that real Dart constraint.
- **Note for v1:** Keep the single-generic untagged finalizer (or rethink wire identity / tagging altogether so tags don't fork every API method into `foo` and `fooTagged`).

---

## 3. Summary Table

| Issue | Severity | Area | Root Cause |
| --- | --- | --- | --- |
| Eager `AsyncWire` blocks `Circuit.build()` | High | Core engine | Strict synchronous-only `get<T>()` invariant |
| No native scoping in `packages/circuitry` | High | Core / Flutter seam | Scoping lives only in `_CircuitScope` (`InheritedWidget`) |
| Missing wire context & swallowed rollback errors | High | Diagnostics / Lifecycle | Raw rethrows in `_resolveAsyncWaves()`, `catch (_) {}` on rollback, untagged `DisposalException` |
| Pre-compile `overrides` vs. true reuse/slicing | Medium | Core engine | No structural sharing or derived-graph ownership model |
| `wires: () => [...]` DX friction | Medium | Flutter API | Workaround for `listEquals` recompilation on inline lists |
| `onDisposing` API surface | Low–Medium | Flutter API | Flutter's synchronous `State.dispose()` contract |
| `foo` / `fooTagged` method duplication | Low–Medium | Core API | `(Type, Enum?)` record key paired with Dart generic inference |

---

## 4. Clean-Slate Questions for `1.0`

Before writing new code, answer these foundational questions:

1. **Sync-only vs. sync + lazy async:** Should `Circuit` keep strictly synchronous `get<T>()` (pushing slow async work into child scopes), or support both eager startup wires and lazy `getAsync<T>()` wires?
2. **Scope model:** Should every `Circuit` optionally accept a `parent` scope with cross-scope DAG validation and non-owning parent references?
3. **Failure & rollback contract:** What structured exception model should represent build failures, dependency chains, and partial rollback/disposal failures with exact `WireKey` attribution?
4. **Declaration unit:** Should graphs be declared as reusable `CircuitModule`/`CircuitBlueprint` objects (eliminating `wires: () => [...]` callbacks and making Flutter a thin wrapper)?
5. **Tags vs. qualifiers:** Is `(Type, Enum?)` still the right key shape, or is there a single-type-parameter qualifier token that removes the `foo` / `fooTagged` API split?
6. **Overrides:** Is simple pre-compile replacement enough once native scoping exists, or is structural sharing (derived circuits reusing unaffected subgraphs) worth the ownership complexity?
