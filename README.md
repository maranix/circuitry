<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/maranix/circuitry/main/assets/circuitry_logo_horizontal_transparent.png">
    <img alt="Circuitry" src="https://raw.githubusercontent.com/maranix/circuitry/main/assets/circuitry_logo_horizontal_light.png" width="600">
  </picture>
</p>

<p align="center">
  <strong>Pure Dart 3.14+ zero-codegen, graph-based dependency injection engine backed by a Directed Acyclic Graph (DAG), with Flutter bindings.</strong>
</p>

<p align="center">
  <a href="https://pub.dev/packages/circuitry"><img src="https://img.shields.io/pub/v/circuitry.svg" alt="Pub Package" /></a>
  <a href="https://github.com/maranix/circuitry/actions"><img src="https://img.shields.io/badge/build-passing-brightgreen.svg" alt="Build Status" /></a>
  <a href="https://opensource.org/licenses/MIT"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT" /></a>
</p>

---

## Monorepo Packages

| Package | Version | Description |
| --- | --- | --- |
| [`circuitry`](packages/circuitry) | [![pub](https://img.shields.io/pub/v/circuitry.svg)](https://pub.dev/packages/circuitry) | Pure Dart dependency injection engine (~28 KB). Zero Flutter dependencies; runs on CLI, server, web, and mobile. |
| [`circuitry_flutter`](packages/circuitry_flutter) | [![pub](https://img.shields.io/pub/v/circuitry_flutter.svg)](https://pub.dev/packages/circuitry_flutter) | Flutter bridge with `CircuitProvider`, `CircuitBuilder`, `InheritedModel` per-tag scoping, `CircuitState` matching, `CircuitErrorView`, and unmount disposal. |
| [`circuitry_devtools_extension`](packages/circuitry_devtools_extension) | [![pub](https://img.shields.io/pub/v/circuitry_devtools_extension.svg)](https://pub.dev/packages/circuitry_devtools_extension) | Optional opt-in DevTools extension UI (`dev_dependencies`, auto-discovered via `config.yaml`). Interactive DAG canvas, wave waterfall profiler, and live wire inspector. |
| [`circuitry_analyzer_plugin`](packages/circuitry_analyzer_plugin) | [![pub](https://img.shields.io/pub/v/circuitry_analyzer_plugin.svg)](https://pub.dev/packages/circuitry_analyzer_plugin) | First-party Dart Analysis Server plugin. Zero-config, default-enabled duplicate key, missing wire, action blueprint, and async-factory lints. |

---

## Architecture Overview

![Circuitry Architecture](https://raw.githubusercontent.com/maranix/circuitry/main/assets/circuitry_architecture.png)

---

## Quickstart

### 1. Pure Dart Engine

Add `circuitry` to your `pubspec.yaml`:
```bash
dart pub add circuitry
```

#### Define Services & Action Blueprints
```dart
import 'package:circuitry/circuitry.dart';

enum Environment { dev, prod }

final class const DatabaseConfig(final String path);

final class DatabaseService(final DatabaseConfig config) {
  static Future<DatabaseService> open(DatabaseConfig config) async =>
      DatabaseService(config);

  Future<void> close() async {}
}

final class UserService(final DatabaseService db) {
  String get currentUser => 'Alice';
}

/// Actions implement the CircuitAction blueprint marker interface.
final class SendEmailAction implements CircuitAction {
  final UserService user;
  SendEmailAction(this.user);

  Future<bool> call(String recipient, {String? subject}) async {
    return true;
  }
}
```

#### Declare Wire Recipes & Build Circuit
```dart
void main() async {
  final circuit = await Circuit.build(
    [
      // Synchronous wire with tagged enum
      Wire.tag(
        () => const DatabaseConfig('app.db'),
        tag: Environment.prod,
      ),

      // Asynchronous wire depending on tagged config with disposal hook
      AsyncWire.takesTagged<DatabaseConfig, Environment>(Environment.prod).to(
        DatabaseService.open,
        onDispose: (service) => service.close(),
      ),

      // Synchronous wire depending on DatabaseService via constructor tear-off
      Wire.takes<DatabaseService>().to(UserService.new),

      // Action singleton wire evaluated lazily and retained for zero-churn invocations
      TriggerWire.takes<UserService>().to(SendEmailAction.new),
    ],
    debugTag: 'main_circuit',
  );

  // Synchronous O(1) instance retrieval (~15–18 ns net in AOT)
  final userService = circuit.get<UserService>();

  // Tagged dependency retrieval
  final config = circuit.getTagged<DatabaseConfig, Environment>(Environment.prod);

  // Retrieve and invoke action using native call() syntax
  final sendEmail = circuit.get<SendEmailAction>();
  await sendEmail('alice@example.com', subject: 'Welcome');

  // Reverse topological wave teardown (users -> db -> config)
  await circuit.dispose();
}
```

---

### 2. Flutter Integration

Add `circuitry_flutter` to your `pubspec.yaml`:
```bash
flutter pub add circuitry_flutter
```

#### Application Composition with `CircuitProvider` & `CircuitBuilder`
Reuses `DatabaseConfig`, `DatabaseService`, and `UserService` from Quickstart #1:

```dart
import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return CircuitProvider(
      wires: [
        Wire(() => const DatabaseConfig('app.db')),
        AsyncWire.takes<DatabaseConfig>().to(
          DatabaseService.open,
          onDispose: (service) => service.close(),
        ),
        Wire.takes<DatabaseService>().to(UserService.new),
      ],
      builder: (context, state) => switch (state) {
        CircuitReady() => const MainScreen(),
        CircuitBuilding() => const SplashScreen(),
        CircuitFailure(:final error) => ErrorScreen(error: error),
      },
    );
  }
}

class MainScreen extends StatelessWidget {
  const MainScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      // Localized leaf read: rebuilds only this widget, not the whole screen
      child: CircuitBuilder<UserService>(
        builder: (context, user) => Text('Welcome, ${user.currentUser}'),
      ),
    );
  }
}
```

---

## Architectural Principles

- **Zero Codegen on Dart 3.14+**: No `build_runner` or reflection—uses primary constructors, switch expressions, and `(Type, Enum?)` record tuple keys with a type-indexed fast path for untagged `circuit.get<T>()` lookups.
- **DAG Validation & Runtime Cycle Detection**: `Circuit.build(wires)` validates the graph before instantiating singletons—throwing `DuplicateWireException`, `MissingWireException`, or `CircularDependencyException` (with exact cycle paths).
- **Parallel Wave Resolution & Reverse-Wave Disposal**: `AsyncWire<T>` resolves concurrently wave-by-wave via `Future.wait(eagerError: false)`, settling all in-flight wires before rolling back initialized instances in reverse topological order and throwing `AsyncInitializationException` with all wave failures; `circuit.dispose()` tears down active instances in reverse topological order (`leaves -> roots`), aggregating errors into `DisposalException`.
- **Type-Safe Chaining & Action Blueprints**: Chain dependencies with `.takes<A>()` / `.takesTagged<B, K>(tag)` and constructor tear-offs (`.to(UserService.new)`). `Wire.tag` / `takesTagged` infer `K` from the enum argument (dot-shorthands require an explicit concrete enum context type), and builder `.to<T>` accepts `{Enum? tag}` so single explicit type arguments compile. `TriggerWire<T extends CircuitAction>` lazily evaluates and retains callable action singletons for zero-churn invocations.
- **Scoped Flutter Integration**: `CircuitProvider` manages async build lifecycles, `didUpdateWidget` epoch race prevention, unmount disposal, `InheritedModel` per-tag scoping with same-tag lexical shadowing, and O(1) tagged ancestor lookups (`Map<Enum, CircuitState>`). `CircuitBuilder<T>` localizes dependency reads to leaf widgets, and `CircuitErrorView` tree-shakes diagnostics out of release builds.
- **Zero-Overhead Introspection, DevTools & Static Analysis**: `Circuit.graph` exposes read-only `CircuitGraphView` (`maxLevel == -1` on empty graphs, lazy `reverseDependencies`), and `circuit.inspect()` returns an immutable point-in-time snapshot (`dependentsOf`, `dependenciesOf`, `topologicalOrder`, `toMermaid()`, `toJson()`) that tree-shakes away when unused. Debug-only `CircuitRegistry` tracks `CircuitStatus` and exposes VM Service endpoints (`ext.circuitry.*`, gated by `CircuitRegistry.instance.isEnabled`) with zero overhead in profile/release, paired with the opt-in `circuitry_devtools_extension` UI bundle (`dev_dependencies`). `circuitry_analyzer_plugin` shifts duplicate key, missing wire, `CircuitAction`, and async-`Wire` checks to edit time (cycle detection remains runtime-only).

---

## Performance Benchmarks

Circuitry includes a reproducible micro-benchmarking suite calibrated against empty-loop baselines. AOT compilation (`dart compile exe`) is preferred to match release builds:

```bash
# Compile and run hot-path retrieval benchmarks (AOT)
cd packages/circuitry
dart compile exe benchmark/retrieval_benchmark.dart -o /tmp/retrieval_bench && /tmp/retrieval_bench

# Compile and run DAG compilation benchmarks (AOT)
dart compile exe benchmark/compilation_benchmark.dart -o /tmp/compilation_bench && /tmp/compilation_bench
```

*(You can also run in JIT mode with `dart run benchmark/retrieval_benchmark.dart` and `dart run benchmark/compilation_benchmark.dart`.)*

### Measured Throughput & Latency

> **Benchmark Environment:** Dart **AOT** (`dart compile exe`, warmup + trimmed median of 7 rounds; retrieval net latency subtracts a calibrated `2.82 ns/iter` empty-loop baseline).
> **CPU:** `Intel(R) Core(TM) i5-5350U CPU @ 1.80GHz` (4 logical CPUs, `x86_64`) · **OS:** `Darwin 25.6.0 x86_64` · **Dart SDK:** `3.14.4 (stable)`.

| Benchmark Operation | Throughput | Net Latency | Description |
| --- | --- | --- | --- |
| `circuit.get<T>()` (Untagged Root) | **52,537,564 ops/sec** | **19.03 ns/op** | Direct type-indexed lookup (gross: 21.85 ns/op) |
| `circuit.get<T>()` (Untagged Leaf) | **57,100,440 ops/sec** | **17.51 ns/op** | Leaf dependency hot-path retrieval (gross: 20.33 ns/op) |
| Polymorphic interleaved reads | **52,737,053 ops/sec** | **18.96 ns/op** | 5 distinct singletons in rotation (gross: 21.78 ns/op) |
| `circuit.getTagged<T, K>(tag)` | **15,124,932 ops/sec** | **66.12 ns/op** | Record tuple key `(Type, Enum)` lookup (gross: 68.94 ns/op) |
| `circuit.get<Action>()` | **61,931,009 ops/sec** | **16.15 ns/op** | Retained action singleton retrieval (gross: 18.97 ns/op) |
| Action direct invocation | *Timer floor* | **< 1.00 ns/op** | Direct `action(...)` call (gross: 1.23 ns/op, within loop baseline) |
| `circuit.get<Action>()(...)` | **46,844,990 ops/sec** | **21.35 ns/op** | Combined lookup + action invocation (gross: 24.17 ns/op) |
| Micro DAG Compilation (10 nodes) | **55,639 comp/sec** | **17.97 µs/comp** | Cycle detection, missing check, wave grouping |
| Feature DAG Compilation (35 nodes) | **14,970 comp/sec** | **66.80 µs/comp** | Multi-wave dependency compilation |
| Monolith DAG Compilation (100 nodes) | **6,506 comp/sec** | **153.70 µs/comp** | Large graph validation & topological ordering |
| Deep Chain Compilation (1,000 nodes) | **597 comp/sec** | **1,674.26 µs/comp** | Linear-time wave bucketing over a 999-deep chain |

---

## DevTools Extension Setup

To inspect your dependency graphs in Dart / Flutter DevTools without adding the ~44 MB uncompressed web bundle to production builds:

1. Add `circuitry_devtools_extension` to `dev_dependencies` so DevTools discovers `extension/devtools/config.yaml` automatically via `package_config.json`:
```yaml
dev_dependencies:
  circuitry_devtools_extension: ^0.5.2
```

2. Enable the VM Service extensions in debug mode using `CircuitRegistry.instance.registerVmServiceExtensions()` from `package:circuitry/circuitry.dart` (also re-exported by `package:circuitry_flutter/circuitry_flutter.dart`). **Do not** import `package:circuitry_devtools_extension/...` inside `lib/`—importing a `dev_dependency` from `lib/` triggers `depend_on_referenced_packages` and breaks release builds / `pub publish`.

   **Pure Dart (CLI / server / web):**
   ```dart
   import 'package:circuitry/circuitry.dart';

   void main() async {
     assert(() {
       CircuitRegistry.instance.registerVmServiceExtensions();
       return true;
     }());

     final circuit = await Circuit.build([/* ... */], debugTag: 'main_circuit');
     // ...
   }
   ```

   **Flutter:**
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

   > `registerVmServiceExtensions()` is also internally guarded by assertions (`isDebugMode`) and is a complete no-op in profile and release modes.

3. Launch your app in debug mode and open DevTools. Select the **Circuitry** tab to access:
   - **Interactive DAG Canvas**: Horizontal topological wave columns, Bézier splines, action badges, and dependency illumination.
   - **Startup Wave Waterfall**: Visual timeline showing parallel wave concurrency, initialization latencies, and critical path highlighting.
   - **Live Wire Inspector**: Metadata inspection, dependency links, and on-demand force initialization via VM Service.

---

## Analyzer Plugin Setup

To get real-time in-editor validation and best practice warnings across your project:

1. Add `circuitry_analyzer_plugin` under the top-level `plugins` section of your `analysis_options.yaml`:
```yaml
plugins:
  circuitry_analyzer_plugin: ^0.1.0
```

2. All four warning rules are **enabled by default** with zero configuration required:
   - **`circuitry_duplicate_wire`**: Flags duplicate wire keys `(Type, Enum?)` within static `Circuit.build([...])` or `CircuitProvider(wires: [...])` lists.
   - **`circuitry_missing_wire`**: Validates that all `.takes<T>()` / `.takesTagged<T, K>()` dependencies are provided in static wire lists (skips lists with spread operators, `if`/`for`/null-aware elements, non-wire expressions, or opaque dynamic tags).
   - **`circuitry_prefer_trigger_wire`**: `MultiAnalysisRule` enforcing `TriggerWire` for domain services implementing `CircuitAction` (noting `TriggerWire` is synchronous-only for `AsyncWire` recipes).
   - **`circuitry_avoid_async_in_wire`**: Warns when synchronous `Wire` closures return a `Future<T>`, `FutureOr<T>`, or widened async return type (excludes `async*` generators returning `Stream<T>`).

> **Note:** Static circular dependency detection is **not** performed by the analyzer plugin. Cycles are detected at runtime during `Circuit.build(wires)`, which throws `CircularDependencyException` with the exact cycle path.

---

## Workspace Structure

```
circuitry/
├── .github/workflows/ci.yml       # Automated format, analyze, and test verification
├── examples/                      # 8 runnable pure Dart & Flutter workspace examples (see examples/README.md)
├── docs/
│   ├── decisions.md               # Architectural decision records
│   ├── architecture.md            # System architecture, module tree, and seams
│   └── plan.md                    # Active roadmap and checklist
├── packages/
│   ├── circuitry/                 # Pure Dart dependency injection engine (~28 KB)
│   │   ├── benchmark/             # Performance benchmark suite (hot-path retrieval & compilation)
│   │   │   ├── compilation_benchmark.dart
│   │   │   └── retrieval_benchmark.dart
│   │   ├── lib/
│   │   │   ├── circuitry.dart     # Public barrel export
│   │   │   └── src/               # Core engine implementation (circuit, exceptions, graph, introspection, registry, utils, wire)
│   │   └── test/                  # Unit tests for DAG, waves, laziness, disposal, and registry
│   ├── circuitry_analyzer_plugin/ # First-party Dart Analysis Server plugin
│   │   ├── lib/
│   │   │   ├── circuitry_analyzer_plugin.dart # Public export of plugin and rules
│   │   │   ├── main.dart          # Plugin entry point (top-level plugin variable)
│   │   │   └── src/               # CircuitryPlugin, rules, and AST analysis utilities
│   │   └── test/                  # AnalysisRuleTest test suite (analyzer_testing)
│   ├── circuitry_devtools_extension/ # Standalone Flutter Web DevTools extension UI & companion package
│   │   ├── extension/             # Dart & Flutter DevTools extension configuration
│   │   │   └── devtools/
│   │   │       ├── build/         # Compiled Flutter Web extension bundle
│   │   │       └── config.yaml
│   │   ├── lib/
│   │   │   ├── circuitry_devtools_extension.dart # Doc-only library entry point
│   │   │   ├── main.dart          # DevToolsExtension web entry point
│   │   │   └── src/               # UI controllers, models, screens, services, widgets
│   │   └── test/                  # Model, controller, widget, and registration unit tests
│   └── circuitry_flutter/         # Flutter companion package
│       ├── lib/
│       │   ├── circuitry_flutter.dart # Public barrel export
│       │   └── src/               # Flutter bridge implementation (provider, scope, state, builder)
│       │       ├── circuit_builder.dart  # CircuitBuilder widget for localized leaf reads
│       │       ├── circuit_provider.dart # CircuitProvider widget declarations and internal _CircuitScope
│       │       └── circuit_state.dart    # CircuitState sealed hierarchy
│       └── test/                  # Widget, lifecycle, and integration tests
├── analysis_options.yaml          # Strict static analysis rules
├── pubspec.yaml                   # Root pub workspace
├── website/                       # Astro Starlight + Vite+ documentation website
└── README.md
```

---

## Verification & Commands

### Code Formatting

```bash
# Check formatting across all packages
dart format --output=none --set-exit-if-changed .

# Apply formatting
dart format .
```

### Static Analysis

```bash
# Run strict linter across workspace
flutter analyze --fatal-infos --fatal-warnings
```

### Run Tests

```bash
# Run pure Dart tests in circuitry
cd packages/circuitry && dart test

# Run analyzer plugin tests in circuitry_analyzer_plugin
cd packages/circuitry_analyzer_plugin && dart test

# Run Flutter tests in circuitry_flutter
cd packages/circuitry_flutter && flutter test

# Run DevTools extension tests in circuitry_devtools_extension
cd packages/circuitry_devtools_extension && flutter test
```

### Run Benchmarks

```bash
# Compile and run hot-path dependency retrieval benchmarks (AOT)
cd packages/circuitry
dart compile exe benchmark/retrieval_benchmark.dart -o /tmp/retrieval_bench && /tmp/retrieval_bench

# Compile and run DAG compilation and validation benchmarks (AOT)
dart compile exe benchmark/compilation_benchmark.dart -o /tmp/compilation_bench && /tmp/compilation_bench

# Or run in JIT mode
dart run benchmark/retrieval_benchmark.dart
dart run benchmark/compilation_benchmark.dart
```

---

## License

Copyright © 2026 [Raman Verma](https://github.com/maranix). Released under the [MIT License](LICENSE).
