# Circuitry Examples

Eight standalone, runnable, tested workspace examples (four pure Dart, four Flutter) demonstrating real-world Circuitry patterns and the [DOs & Don'ts](../website/src/content/docs/guides/dos-and-donts.mdx).

## Examples

| Example | Runtime | Scenario | Highlights |
| --- | --- | --- | --- |
| [`dart_cli_notes`](dart_cli_notes) | Pure Dart | JSON-backed CLI (`add`, `list`, `clear`, `--graph`) | `Wire.tag<NotesConfig, Environment>`, `AsyncWire.takesTagged` with `onDispose`, `TriggerWire` tear-offs, `inspect().toMermaid()`, swappable `InMemoryNotesStore` |
| [`dart_http_api`](dart_http_api) | Pure Dart | `dart:io` REST API (`/health`, `/users`, `/orders`, `/graph`) | Parallel Wave 1 async startup, `StoreRole` enum tags (`primary` vs `readReplica`), `TriggerWire` handlers, `inspect().toJson()`, graceful reverse-wave shutdown |
| [`dart_worker_pipeline`](dart_worker_pipeline) | Pure Dart | Concurrent ETL pipeline (sources -> transform -> sink) | Wave 1 parallel `AsyncWire` sources, collect-all `AsyncInitializationException` + `rollbackErrors`, `DisposalException` `WireDisposalError` wave reporting, transitive `dependentsOf` |
| [`dart_plugin_testing`](dart_plugin_testing) | Pure Dart | Multi-region payment processor & DAG validation | `GatewayRegion` tagged gateways (`us` vs `eu`), composable test overrides without mocks/codegen, `DuplicateWireException`, `MissingWireException`, `CircularDependencyException`, `DisposedCircuitException`, empty `maxLevel == -1` |
| [`flutter_session_app`](flutter_session_app) | Flutter | Authenticated task app with global + session scopes | Nested `CircuitProvider` (`global` + `session`), cached `wires` in `State`, `AuthStore` `ValueNotifier` reactivity, `listener` reading `CircuitReady(:final circuit)`, `onDispose` on sign-out, `CircuitErrorView`, `CircuitProvider.value` tests |
| [`flutter_ecommerce_checkout`](flutter_ecommerce_checkout) | Flutter | Storefront with deferred heavy checkout scope | Fast root startup + deferred checkout `AsyncWire` wave, `ApiTarget` tagged clients (`catalog` vs `payments`), `CircuitBuilder` with `circuitTag`, retry on failure, reverse-order teardown on exit |
| [`flutter_offline_sync`](flutter_offline_sync) | Flutter | Offline-first field notes sync engine | `Stream<ConnectivityStatus>` + `ValueNotifier` UI bindings, Wave 0 -> 1 -> 2 -> 3 DAG, `StreamSubscription` cleanup in `onDispose`, auto-sync on reconnect |
| [`flutter_analytics_dashboard`](flutter_analytics_dashboard) | Flutter | Multi-tenant analytics dashboard | Deferred heavy `AnalyticsEngine`, **same-tag lexical shadowing** (`DashboardScope.tenant`, including during `CircuitBuilding` and `CircuitFailure`), `InheritedModel` isolation, live `Circuit.graph` & Mermaid inspection |

## Conventions Applied Across Examples

- Match wire type to responsibility (`Wire`, `AsyncWire`, `TriggerWire` for `CircuitAction`).
- Use `Enum` tags instead of empty wrapper classes (`Wire.tag`, `takesTagged`, `getTagged`).
- Prefer constructor and static tear-offs over wrapper closures.
- Attach `onDispose` hooks to every managed resource (files, servers, clients, streams, subscriptions, notifiers).
- Keep `wires` lists cached on `State` (never allocate inline inside `build()`).
- Put side effects in `CircuitProvider.listener` reading `CircuitReady(:final circuit)` from `state` rather than `CircuitProvider.of(context)`.
- Treat `Circuit` as DI, not reactive state (`ValueNotifier` / `Stream` + `ValueListenableBuilder` / `StreamBuilder`).
- Keep heavy async initialization out of root circuits and render failures with `CircuitErrorView`.
- Register VM Service extensions with `assert` (pure Dart) or `if (kDebugMode)` (Flutter) without importing `circuitry_devtools_extension` from `lib/`.

## Verification

All examples are registered in the root workspace (`pubspec.yaml`) and inherit the strict root `analysis_options.yaml`.

```bash
# Resolve workspace dependencies, check formatting, and analyze everything
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos --fatal-warnings

# Run pure Dart example tests
(cd examples/dart_cli_notes && dart test) && \
(cd examples/dart_http_api && dart test) && \
(cd examples/dart_worker_pipeline && dart test) && \
(cd examples/dart_plugin_testing && dart test)

# Run Flutter example tests
(cd examples/flutter_session_app && flutter test) && \
(cd examples/flutter_ecommerce_checkout && flutter test) && \
(cd examples/flutter_offline_sync && flutter test) && \
(cd examples/flutter_analytics_dashboard && flutter test)
```
