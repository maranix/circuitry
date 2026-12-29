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
| [`circuitry_flutter`](packages/circuitry_flutter) | [![pub](https://img.shields.io/pub/v/circuitry_flutter.svg)](https://pub.dev/packages/circuitry_flutter) | Flutter bridge with `CircuitProvider`, `CircuitBuilder`, `InheritedWidget` scoping, `CircuitState` matching, and unmount disposal. |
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
      wires: () => [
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
- **Parallel Wave Resolution & Reverse-Wave Disposal**: `AsyncWire<T>` resolves concurrently wave-by-wave via `Future.wait(eagerError: true)` with immediate rollback on failure; `circuit.dispose()` tears down active instances in reverse topological order (`leaves -> roots`), aggregating errors into `DisposalException`.
- **Type-Safe Chaining & Action Blueprints**: Chain dependencies with `.takes<A>()` / `.takesTagged<B, K>(tag)` and finish with single-generic `.to<R>()` (supports tear-offs like `.to(UserService.new)` and clean interface binding) or `.toTagged<R, K>(..., tag: ...)`. `TriggerWire<T extends CircuitAction>` lazily evaluates and retains callable action singletons for zero-churn invocations.
- **Scoped Flutter Integration**: `CircuitProvider` evaluates `wires: () => [...]` (and optional `overrides: () => [...]`) once per lifecycle—no recompilation on parent rebuilds—and manages `tag`-change rebuilds with epoch race prevention, unmount disposal (with optional `onDisposing`), and O(1) tagged ancestor lookups (`Map<Enum, Circuit>`). `CircuitBuilder<T>` localizes dependency reads to leaf widgets.
- **Zero-Overhead Introspection, DevTools & Static Analysis**: On-demand `circuit.inspect()` (`dependentsOf`, `dependenciesOf`, `topologicalOrder`, `toMermaid()`, `toJson()`) tree-shakes away when unused. Debug-only `CircuitRegistry` exposes VM Service endpoints (`ext.circuitry.*`) with zero overhead in profile/release, paired with the opt-in `circuitry_devtools_extension` UI bundle (`dev_dependencies`). `circuitry_analyzer_plugin` shifts duplicate key, missing wire, `CircuitAction`, and async-`Wire` checks to edit time (cycle detection remains runtime-only).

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

> **Benchmark Environment:** Dart **AOT** (`dart compile exe`, warmup + trimmed median of 7 rounds; retrieval net latency subtracts a calibrated `1.54 ns/iter` empty-loop baseline).
> **CPU:** `Intel(R) Xeon(R) CPU @ 2.00GHz` (4 vCPUs, `x86_64`) · **OS:** `Linux 6.18.65 x86_64` · **Dart SDK:** `3.14.0 (stable)`.

| Benchmark Operation | Throughput | Net Latency | Description |
| --- | --- | --- | --- |
| `circuit.get<T>()` (Untagged Root) | **55,875,286 ops/sec** | **17.90 ns/op** | Direct type-indexed lookup (gross: 19.44 ns/op) |
| `circuit.get<T>()` (Untagged Leaf) | **60,931,026 ops/sec** | **16.41 ns/op** | Leaf dependency hot-path retrieval (gross: 17.95 ns/op) |
| Polymorphic interleaved reads | **67,317,402 ops/sec** | **14.86 ns/op** | 5 distinct singletons in rotation (gross: 16.40 ns/op) |
| `circuit.getTagged<T, K>(tag)` | **19,000,209 ops/sec** | **52.63 ns/op** | Record tuple key `(Type, Enum)` lookup (gross: 54.17 ns/op) |
| `circuit.get<Action>()` | **51,140,432 ops/sec** | **19.55 ns/op** | Retained action singleton retrieval (gross: 21.09 ns/op) |
| Action direct invocation | *Timer floor* | **< 1.00 ns/op** | Direct `action(...)` call (gross: 1.54 ns/op, within loop baseline) |
| `circuit.get<Action>()(...)` | **48,372,273 ops/sec** | **20.67 ns/op** | Combined lookup + action invocation (gross: 22.21 ns/op) |
| Micro DAG Compilation (10 nodes) | **34,843 comp/sec** | **28.70 µs/comp** | Cycle detection, missing check, wave grouping |
| Feature DAG Compilation (35 nodes) | **11,161 comp/sec** | **89.60 µs/comp** | Multi-wave dependency compilation |
| Monolith DAG Compilation (100 nodes) | **4,592 comp/sec** | **217.77 µs/comp** | Large graph validation & topological ordering |
| Deep Chain Compilation (1,000 nodes) | **464 comp/sec** | **2,157.29 µs/comp** | Linear-time wave bucketing over a 999-deep chain |

---

## DevTools Extension Setup

To inspect your dependency graphs in Dart / Flutter DevTools without adding the ~15 MB web bundle to production builds:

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

   > `registerVmServiceExtensions()` is also internally guarded by assertions (`isDebugMode`) and is a complete no-op in profile and release modes. The `registerCircuitryDevToolsExtension()` helper in `circuitry_devtools_extension` is a `@Deprecated` thin wrapper around this call.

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
   - **`circuitry_duplicate_wire`**: Flags duplicate wire keys `(Type, Enum?)` within static `Circuit.build([...])` or `CircuitProvider(wires: () => [...])` lists.
   - **`circuitry_missing_wire`**: Validates that all `.takes<T>()` / `.takesTagged<T, K>()` dependencies are provided in static wire lists (skips lists with spread operators or non-wire expressions).
   - **`circuitry_prefer_trigger_wire`**: Enforces `TriggerWire` for domain services implementing `CircuitAction`.
   - **`circuitry_avoid_async_in_wire`**: Warns when synchronous `Wire` closures return a `Future<T>`.

> **Note:** Static circular dependency detection is **not** performed by the analyzer plugin. Cycles are detected at runtime during `Circuit.build(wires)` / `CircuitGraph.compile()`, which throws `CircularDependencyException` with the exact cycle path.

---

## Workspace Structure

```
circuitry/
├── .github/workflows/ci.yml       # Automated format, analyze, and test verification
├── docs/
│   ├── decisions.md               # Architectural decision records
│   ├── architecture.md            # System architecture, module tree, and seams
│   └── plan.md                    # Active roadmap and checklist
├── examples/
│   ├── dart_cli_notes/            # Minimal pure Dart CLI example (Wire, AsyncWire, TriggerWire, Mermaid export)
│   └── flutter_session_app/       # Scoped Flutter app example (nested CircuitProvider, overrides, widget tests)
├── packages/
│   ├── circuitry/                 # Pure Dart dependency injection engine (~28 KB)
│   │   ├── benchmark/             # Performance benchmark suite (hot-path retrieval & compilation)
│   │   │   ├── compilation_benchmark.dart
│   │   │   └── retrieval_benchmark.dart
│   │   ├── lib/
│   │   │   ├── circuitry.dart     # Public barrel export
│   │   │   └── src/               # Core engine implementation (circuit, graph, wire, registry, utils, extensions)
│   │   └── test/                  # Unit tests for DAG, waves, laziness, disposal, and registry
│   ├── circuitry_analyzer_plugin/ # First-party Dart Analysis Server plugin
│   │   ├── lib/
│   │   │   ├── circuitry_analyzer_plugin.dart # Public export of rules and utilities
│   │   │   ├── main.dart          # Plugin entry point (top-level plugin variable)
│   │   │   └── src/               # CircuitryPlugin, rules, and AST analysis utilities
│   │   └── test/                  # AnalysisRuleTest test suite (analyzer_testing)
│   ├── circuitry_devtools_extension/ # Standalone Flutter Web DevTools extension UI & companion package
│   │   ├── extension/             # Dart & Flutter DevTools extension configuration
│   │   │   └── devtools/
│   │   │       ├── build/         # Compiled Flutter Web extension bundle
│   │   │       └── config.yaml
│   │   ├── lib/
│   │   │   ├── circuitry_devtools_extension.dart # Public registration API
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
├── website/                       # VitePress documentation website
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

# Run example app tests
cd examples/dart_cli_notes && dart test --reporter expanded
cd examples/flutter_session_app && flutter test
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
