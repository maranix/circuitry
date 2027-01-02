<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/maranix/circuitry/main/assets/circuitry_logo_horizontal_transparent.png">
    <img alt="Circuitry Flutter" src="https://raw.githubusercontent.com/maranix/circuitry/main/assets/circuitry_logo_horizontal_light.png" width="600">
  </picture>
</p>

# Circuitry Flutter

> **Flutter bridge for Circuitry — providing `InheritedModel` per-tag scoping, reactive `CircuitState` pattern matching, and automatic unmount disposal.**

<p align="center">
  <a href="https://pub.dev/packages/circuitry_flutter"><img src="https://img.shields.io/pub/v/circuitry_flutter.svg" alt="Pub Package" /></a>
  <a href="https://github.com/maranix/circuitry/actions"><img src="https://img.shields.io/badge/build-passing-brightgreen.svg" alt="Build Status" /></a>
  <a href="https://opensource.org/licenses/MIT"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT" /></a>
</p>

---

## Architecture Overview

![Circuitry Architecture](https://raw.githubusercontent.com/maranix/circuitry/main/assets/circuitry_architecture.png)

---

## Features

- **Sealed `CircuitState` Hierarchy**: Pattern match `CircuitBuilding`, `CircuitReady`, and `CircuitFailure` using Dart 3 switch expressions.
- **Asynchronous Build Lifecycle (`CircuitProvider`)**: Compiles `CircuitWire` recipes asynchronously, displays loading/splash state while resolving, and wraps children in an internal `InheritedModel` scope once ready.
- **Monotonic Epoch Race Prevention**: Handles dynamic widget wire updates (`didUpdateWidget`) without race conditions, snapshots `_lastWires` to detect in-place list mutations, and safely disposes superseded in-flight builds.
- **Automatic Unmount Cleanup**: Automatically calls `circuit.dispose()` when the provider is unmounted from the widget tree, reporting disposal errors via `FlutterError.reportError`.
- **Side-Effect Listener (`CircuitProvider.listener`)**: Execute one-off side effects (snackbars, navigation, error telemetry) on state transitions outside the widget build phase, with `CircuitBuilding` microtasks guarded against duplicate or stale transitions. Its `BuildContext` sits above `_CircuitScope`, so pattern-match `CircuitReady(:final circuit)` from `state` rather than calling `CircuitProvider.of(context)`.
- **Localized Leaf Reads (`CircuitBuilder<T>`)**: Extract dependencies in leaf widgets via `CircuitBuilder<T>` and `CircuitBuilder<T>.tagged`, with per-tag rebuild isolation via `InheritedModel`.
- **Synchronous Value Injection (`CircuitProvider.value`)**: Injects an already resolved `Circuit` synchronously for test harnesses or sub-trees without managing lifecycle disposal or re-registering it in `CircuitRegistry`.
- **Taggable Scopes & O(1) Nested Lookup**: Associate providers with tags (`tag: Scope.global`) to retrieve ancestor containers in **O(1)** via `CircuitProvider.of(context, tag: Scope.global)` without widget tree walking. Same-tag lexical shadowing holds during `CircuitBuilding` and `CircuitFailure`, and `CircuitProvider.of` distinguishes absent, building, and failed containers.
- **Debug-Only Error View (`CircuitErrorView`)**: Pure-widgets (zero Material dependency) error panel rendering structured diagnostics for every `CircuitException` subtype in `kDebugMode`, tree-shaken to a generic fallback in profile and release builds.
- **DevTools Integration & Tag Labels**: Associate providers with a `tag` (e.g. `tag: AppScope.global`) to label containers with their fully-qualified enum name and inspect their DAG, topological waves, and live wire states in the DevTools extension.
- **Explicit Accessors**: Retrieve dependencies via `CircuitProvider.of(context)` and `CircuitProvider.maybeOf(context)` without `BuildContext` extension pollution.

---

## Installation

```bash
flutter pub add circuitry_flutter
```

---

## Quickstart

```dart
import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';

enum AppScope { root }

final class const DatabaseConfig(final String path);

final class DatabaseService(final DatabaseConfig config) {
  static Future<DatabaseService> open(DatabaseConfig config) async =>
      DatabaseService(config);

  Future<void> close() async {}
}

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  static final _defaultWires = [
    Wire(() => const DatabaseConfig('app.db')),
    AsyncWire.takes<DatabaseConfig>().to(
      DatabaseService.open,
      onDispose: (service) => service.close(),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return CircuitProvider(
      tag: AppScope.root,
      wires: _defaultWires,
      builder: (context, state) => switch (state) {
        CircuitReady() => const HomeScreen(),
        CircuitBuilding() => const SplashScreen(),
        final CircuitFailure failure => CircuitErrorView(failure),
      },
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final circuit = CircuitProvider.of(context);
    final db = circuit.get<DatabaseService>();

    return Center(
      child: Text('Database active: ${db.config.path}'),
    );
  }
}
```

> **Wire Identity & Recipe Isolation**
>
> - **Cache `List<CircuitWire>` / `Wire` recipes across rebuilds** (e.g., `static final` or a `State` field). `CircuitWire` uses object identity, so allocating inline `wires: [...]` inside `build()` recompiles and disposes the circuit on every parent rebuild. `CircuitProvider` also snapshots the list internally to detect in-place mutations.
> - **`Wire` is a stateless recipe, not a shared instance.** Placing the same `Wire` variable in two circuits creates two separate owned instances (disposing a child circuit never disposes the root's instance). To share one instance, register it only in a tagged ancestor `CircuitProvider` and read it via `CircuitProvider.of(context, tag: ...)` or `CircuitBuilder(circuitTag: ...)`.

---

## Localized Reads, Listener & Error View

Use `CircuitBuilder<T>` for leaf dependency reads, `CircuitProvider.listener` for one-off side effects, and `CircuitErrorView` for `CircuitFailure` states:

```dart
enum Environment { dev, prod }

class AppShell extends StatelessWidget {
  const AppShell({super.key});

  static final _wires = [
    Wire(() => const DatabaseConfig('app.db')),
    Wire.tag(() => const DatabaseConfig('analytics.db'), tag: Environment.prod),
    AsyncWire.takes<DatabaseConfig>().to(
      DatabaseService.open,
      onDispose: (service) => service.close(),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return CircuitProvider(
      tag: AppScope.root,
      wires: _wires,
      // `context` is ABOVE _CircuitScope: never call CircuitProvider.of(context) here.
      // Pattern-match `CircuitReady(:final circuit)` from `state` instead.
      listener: (context, state) => switch (state) {
        CircuitReady(:final circuit) => debugPrint('Ready: ${circuit.graph.wireMap.length} wires'),
        CircuitFailure(:final error) => debugPrint('Failed: $error'),
        CircuitBuilding() => debugPrint('Building...'),
      },
      builder: (context, state) => switch (state) {
        CircuitReady() => const DatabaseStatus(),
        CircuitBuilding() => const SplashScreen(),
        final CircuitFailure failure => CircuitErrorView(failure),
      },
    );
  }
}

class DatabaseStatus extends StatelessWidget {
  const DatabaseStatus({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Rebuilds only when the nearest untagged circuit changes (InheritedModel).
        CircuitBuilder<DatabaseService>(
          builder: (context, db) => Text('Primary: ${db.config.path}'),
        ),
        // Tagged wire inside an ancestor tagged circuit.
        CircuitBuilder<DatabaseConfig>.tagged(
          tag: Environment.prod,
          circuitTag: AppScope.root,
          builder: (context, cfg) => Text('Analytics: ${cfg.path}'),
        ),
      ],
    );
  }
}
```

`CircuitErrorView` uses only `package:flutter/widgets.dart` and `package:flutter/foundation.dart` (no Material dependency). In `kDebugMode` it renders a scrollable dark diagnostic panel covering every `CircuitException` subtype (including `AsyncInitializationException` wave failures and rollback errors, cycles, and missing/duplicate keys); in profile and release builds it is tree-shaken to a minimal `'Initialization failed.'` fallback with zero dependency names, wire keys, cycle paths, or stack traces.

---

## Nested Scopes & Tagged Circuit Providers

When nesting providers (e.g. global app scope wrapping feature-specific modules), tag each `CircuitProvider` to allow descendants to access ancestor containers in **O(1)**. `_CircuitScope` is an `InheritedModel` keyed by tag, so updating one scope only rebuilds widgets that depend on that tag (or the nearest untagged scope). While an inner provider is in `CircuitBuilding` or `CircuitFailure`, it lexically shadows both untagged lookups and any ancestor sharing the same `tag`:

```dart
enum AppScope { global, feature }

class AppRoot extends StatelessWidget {
  const AppRoot({super.key});

  static final _globalWires = [Wire(GlobalAuthService.new)];
  static final _featureWires = [Wire(FeatureViewModel.new)];

  @override
  Widget build(BuildContext context) {
    return CircuitProvider(
      tag: AppScope.global,
      wires: _globalWires,
      builder: (context, state) => switch (state) {
        CircuitReady() => CircuitProvider(
          tag: AppScope.feature,
          wires: _featureWires,
          builder: (context, state) => switch (state) {
            CircuitReady() => const FeatureScreen(),
            _ => const SplashScreen(),
          },
        ),
        _ => const SplashScreen(),
      },
    );
  }
}

class FeatureScreen extends StatelessWidget {
  const FeatureScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // 1. Nearest circuit (feature):
    final featureCircuit = CircuitProvider.of(context);

    // 2. Ancestor tagged circuit (global) in O(1):
    final globalCircuit = CircuitProvider.of(context, tag: AppScope.global);

    return Text('Feature ready with global auth');
  }
}
```

---

## DevTools Extension

To inspect your Flutter application's dependency graphs in DevTools without bloating production app size, add the optional companion package: [`circuitry_devtools_extension`](https://pub.dev/packages/circuitry_devtools_extension).

### Opt-in Setup

1. Add `circuitry_devtools_extension` to your Flutter app's `dev_dependencies` so DevTools discovers `extension/devtools/config.yaml` automatically:
```yaml
dev_dependencies:
  circuitry_devtools_extension: ^0.6.0
```

2. Enable the VM Service extensions in your `main()` function during debug mode using `CircuitRegistry.instance.registerVmServiceExtensions()` (re-exported by `circuitry_flutter`). Do **not** import `circuitry_devtools_extension` inside `lib/`, which triggers `depend_on_referenced_packages`:
```dart
import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

void main() {
  if (kDebugMode) {
    CircuitRegistry.instance.registerVmServiceExtensions();
  }
  runApp(const MyApp());
}
```

> Pure Dart entry points can use `assert(() { CircuitRegistry.instance.registerVmServiceExtensions(); return true; }());` instead of `kDebugMode`.

3. Launch your Flutter app in debug mode and open Flutter DevTools.
4. Switch to the **Circuitry** tab to inspect active containers (labeled by `tag`), visualize the dependency graph across topological waves, review async resolution durations, and force resolve lazy wires on demand.

---

## Analyzer Plugin

For real-time edit-time validation and best practice warnings across your Flutter project (including `CircuitProvider(wires: [...])` and `Circuit.build(...)`), add [`circuitry_analyzer_plugin`](https://pub.dev/packages/circuitry_analyzer_plugin) to your `analysis_options.yaml`:

```yaml
plugins:
  circuitry_analyzer_plugin: ^0.6.0
```

All four warning rules (`circuitry_duplicate_wire`, `circuitry_missing_wire`, `circuitry_prefer_trigger_wire`, and `circuitry_avoid_async_in_wire`) are enabled by default with zero extra configuration. Circular dependency detection runs at runtime during `Circuit.build(wires)`.

---

## License

MIT © [Raman Verma](https://github.com/maranix)
