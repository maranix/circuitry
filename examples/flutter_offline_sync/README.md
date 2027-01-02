# flutter_offline_sync

Offline-first field notes sync example built with pure `package:flutter/widgets.dart` and `circuitry_flutter`.

## What It Demonstrates

- **Multi-wave async DAG**:
  - **Wave 0**: `ConnectivityMonitor` (broadcast `StreamController<ConnectivityStatus>`)
  - **Wave 1 (parallel)**: `LocalNoteStore` and `RemoteSyncApi` initialized concurrently as `AsyncWire`s with `onDispose` hooks
  - **Wave 2**: `SyncEngine` subscribing to `ConnectivityMonitor.status`, exposing `ValueNotifier<List<NoteRecord>>` and `ValueNotifier<SyncBannerState>`, and canceling its `StreamSubscription` in `onDispose`
  - **Wave 3 (lazy actions)**: `SaveNoteOfflineAction`, `SyncNowAction`, and `ToggleOnlineAction` wired via `TriggerWire`
- **Circuit as DI, not reactive state**: UI binds to `StreamBuilder` (connectivity) and `ValueListenableBuilder` (notes and sync banner) while `CircuitBuilder` retrieves services and actions.
- **Reverse topological disposal**: Unmounting disposes `SyncEngine` before `LocalNoteStore` / `RemoteSyncApi` and `ConnectivityMonitor`, preventing late stream events or resource leaks.
- **Lifecycle discipline**: Cached `wires` list in `State`, side effects inside `CircuitProvider.listener` (reading `CircuitReady(:final circuit)` from `state`), `CircuitErrorView(failure)` for errors, and debug-only `CircuitRegistry.instance.registerVmServiceExtensions()`.

## Run

From the repository root:

```bash
flutter pub get
cd examples/flutter_offline_sync
flutter run
```

## Test

```bash
cd examples/flutter_offline_sync
flutter test
```
