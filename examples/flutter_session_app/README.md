# flutter_session_app

Sign-in / sign-out task workspace demonstrating nested global and user-scoped `CircuitProvider` lifecycles with `circuitry_flutter` (pure `package:flutter/widgets.dart`, zero Material dependency).

## What It Demonstrates

- **Nested enum-tagged scopes**: `AppScope.global` owns `AppHttpClient`, `AuthStore`, `SignInAction`, and `SignOutAction`; `AppScope.session` mounts only while signed in with `ValueKey(session.userId)`.
- **Borrowing parent services safely**: `session_wires.dart` bridges the global `AppHttpClient` into `AppScope.session` without an `onDispose` hook so sign-out closes `TaskRepository` while keeping `AppHttpClient` alive.
- **Cached wire lists**: `_globalWires` and `_sessionWires` live on `State`, preventing accidental recompilation on rebuilds.
- **Listener safety**: `CircuitProvider.listener` pattern-matches `CircuitReady(:final circuit)` from `state` rather than calling `CircuitProvider.of(context)`.
- **Reactive state outside DI**: `AuthStore` and `TaskRepository` expose `ValueListenable` values consumed with `ValueListenableBuilder`.
- **Action singletons**: `SignInAction`, `SignOutAction`, `CreateTaskAction`, and `ToggleTaskAction` use `TriggerWire` and tear-offs.
- **Failure handling & DevTools**: Renders `CircuitErrorView(failure)` on `CircuitFailure` and registers VM service extensions under `kDebugMode`.
- **Standalone widget testing**: `test/session_flow_test.dart` mounts `TasksScreen` directly under `CircuitProvider.value`.

## Layout

- `lib/scopes/app_scope.dart` — `AppScope` enum tags.
- `lib/scopes/global_wires.dart` — Root app wire recipes.
- `lib/scopes/session_wires.dart` — Per-user session wire recipes.
- `lib/services/` — `AppHttpClient`, `AuthStore` (`UserSession`), and `TaskRepository` (`TaskItem`).
- `lib/actions/` — `SignInAction`, `SignOutAction`, `CreateTaskAction`, and `ToggleTaskAction`.
- `lib/ui/` — `LoginScreen` and `TasksScreen`.
- `lib/main.dart` — `SessionApp` and `_SessionProviderHost`.
- `test/session_flow_test.dart` — End-to-end session lifecycle, failure view, and standalone widget tests.

## Commands

```bash
cd examples/flutter_session_app
flutter test
flutter run
```
