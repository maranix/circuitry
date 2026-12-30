# Circuitry Pre-1.0 (`0.x`) Redesign Spec

This document captures the design decisions settled during the pre-1.0 architectural review following [ARCHITECTURE_CRITIQUE.md](../ARCHITECTURE_CRITIQUE.md). It is intentionally **not** labeled `1.0`—versioning stays in `0.x` so breaking changes remain fair game until the API is proven in real apps.

---

## Settled Decisions

### 1. Single Synchronous Retrieval API (`get<T>()`)
- **Decision:** Keep `circuit.get<T>()` strictly synchronous. Do **not** add `getAsync<T>()`.
- **Rationale:** Callers asking for a dependency should not care whether it was constructed synchronously or asynchronously. Adding `getAsync<T>()` splits the retrieval API and recreates the same ergonomics bottleneck as `get_it`.
- **How slow async work is handled:** Push slow `AsyncWire`s into **child scopes** built on demand rather than placing them in the root `Circuit`.

### 2. First-Class Parent/Child Scoping in `packages/circuitry`
- **Decision:** Move scoping out of Flutter's `_CircuitScope` and make it a native primitive in `packages/circuitry`.
- **Creation API:** Child scopes are created **only** via `parent.scope(wires)` (fluent and unambiguous about ownership). No parallel `Circuit.build(wires, parent: parent)` entry point.
- **Cross-scope validation:** A child scope validates its declared dependencies against `local ∪ parent` keys, reusing already-initialized parent singletons without re-running them.
- **No silent shadowing:** If a child scope declares a wire whose key already exists in `parent`, throw an error rather than silently shadowing. Cross-scope collisions indicate either a mistake, an intent to inherit from the parent, or an intent to explicitly replace/swap a dependency.
- **Strict owner-discipline on disposal:** If a parent `Circuit` is disposed while any child scope created from it is still alive, **`parent.dispose()` throws `StateError`**. Lifetimes are loud and explicit—no silent cascade disposal of active children.

### 3. Keying: Untagged `Type` + Optional `WireToken<T>`
- **Decision:** Support **untagged `Type`** by default and **`WireToken<T>`** for multiple registrations of the same type.
- **Rationale:** `WireToken<T>` couples type and key identity in a single generic parameter, removing the duplicated `*Tagged` method surface (`takesTagged`, `toTagged`, `getTagged`, `isInitializedTagged`). Dart lacks Swift-style nested enums with associated values, so `WireToken<T>` provides stronger compile-time coupling than `(Type, Enum?)`.

```dart
const prodDbConfig = WireToken<DbConfig>('prodDb');
const prodRepo = WireToken<Repo>('prodRepo');

final circuit = await Circuit.build([
  Wire.keyed(prodDbConfig, () => const DbConfig('prod.db')),
  AsyncWire.takes(prodDbConfig).to<Database>(DatabaseImpl.open),
  Wire.takes<Database>().to(RepoImpl.new, key: prodRepo),
]);

final db = circuit.get<Database>();
final repo = circuit.get(prodRepo); // inferred as Repo
```

### 4. Structured Failure & Rollback Diagnostics
- **Decision:** Replace raw rethrows and silent `catch (_) {}` blocks with structured exceptions carrying:
  - Failing wire key
  - Topological wave level
  - Dependency path leading to the failure
  - Original cause and stack trace
  - Any disposal failures encountered during rollback (with wire key attribution in `DisposalException`)
- **Rationale:** Knowing *which* dependency failed, *where* it sat in the DAG, *why* it failed, and *whether rollback succeeded cleanly* is non-negotiable for debugging real graphs.

### 5. Drop `onDisposing` from `CircuitProvider`
- **Decision:** Remove the `onDisposing` callback from `CircuitProvider`.
- **Rationale:** It leaks a Flutter-specific test workaround onto the primary widget constructor. Tests that need to await async `circuit.dispose()` build the `Circuit` directly and pass it via `CircuitProvider.value`.

---

## Open / Deferred Decisions

These branches intentionally remain open for prototyping before code changes begin:

1. **`CircuitProvider` input shape** — *Deferred.*
   - Neither `wires: () => [...]`, `wires: [...]` (evaluated once in `initState`), `create: () => Circuit.build(...)`, nor a mandatory `Module`/`Blueprint` class felt great across both 1-wire injection and multi-wire apps.
   - Constraint to preserve: **one** clean way to declare wires (no two competing declaration primitives).

2. **`TriggerWire` / `CircuitAction` vs. `Wire<T>`** — *Open.*
   - Core question: keep `TriggerWire<T extends CircuitAction>` as a distinct 3rd wire kind, or fold callable (sync and async) actions into `Wire<T>` to minimize core primitives to just `Wire` and `AsyncWire`.

3. **Replacement API (`swap:` vs. explicit wiring)** — *Open.*
   - Putting `swap: [...]` on `parent.scope(...)` adds mental overhead when simply constructing a wire with a fake directly (`Wire<FeatureRepo>(() => FeatureRepo(MockApiClient()))`) is clearer.
   - Still to decide: whether `swap:` (or `overrides:`) belongs on `Circuit.build(...)` for test graphs at all, or should be dropped in favor of direct composition.

4. **Derived graphs / graph slicing** — *Not committed.*
   - Structural sharing (recomputing only `{changed} ∪ transitive dependents`) may be revisited only if native parent/child scoping proves insufficient for real-world reuse.

---

## Guiding Principles for `0.x` Exploration

- **Loud errors over silent magic:** Ownership violations, shadowing, build failures, and rollback failures must always surface clearly.
- **One way to do each thing:** Avoid parallel APIs (`*Tagged` variants, dual declaration primitives, redundant creation entry points).
- **Minimal core primitives:** Keep `packages/circuitry` small, pure Dart, zero-codegen, and easy to reason about.
