<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/maranix/circuitry/main/assets/circuitry_logo_horizontal_transparent.png">
    <img alt="Circuitry" src="https://raw.githubusercontent.com/maranix/circuitry/main/assets/circuitry_logo_horizontal_light.png" width="600">
  </picture>
</p>

<p align="center">
  <strong>Pure Dart 3.14+ zero-codegen, graph-based dependency injection engine backed by a Directed Acyclic Graph (DAG).</strong>
</p>

<p align="center">
  <a href="https://pub.dev/packages/circuitry"><img src="https://img.shields.io/pub/v/circuitry.svg" alt="Pub Package" /></a>
  <a href="https://github.com/maranix/circuitry/actions"><img src="https://img.shields.io/badge/build-passing-brightgreen.svg" alt="Build Status" /></a>
  <a href="https://opensource.org/licenses/MIT"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT" /></a>
</p>

---

## Architecture Overview

![Circuitry Architecture](https://raw.githubusercontent.com/maranix/circuitry/main/assets/circuitry_architecture.png)

---

## Features

- **Zero-Codegen & Reflection-Free**: Pure modern Dart 3.14+ utilizing primary constructors, pattern matching, and record tuples `(Type, Enum?)` as wire keys.
- **DAG Validation**: Validates the dependency graph at runtime during `Circuit.build(wires)` before instantiation:
  - Detects duplicate wire keys (`DuplicateWireException`)
  - Identifies missing dependencies (`MissingWireException`)
  - Detects dependency cycles with exact cycle paths (`CircularDependencyException`)
- **Parallel Topological Wave Resolution**: Resolves asynchronous singletons (`AsyncWire<T>`) concurrently level-by-level using `Future.wait` with fail-fast semantics (`eagerError: true`). Immediately rolls back and tears down partially created singletons if any wave fails.
- **Type-Safe Accumulator Chaining**: Declare dependencies using `takes<A>()` and `takesTagged<B, K>(tag)`. Finish with single-generic `.to<R>()` (direct tear-offs like `.to(UserService.new)` and clean interface binding) or `.toTagged<R, K>(..., tag: ...)`, and swap fakes strictly by key via `Circuit.build(..., overrides: [...])`.
- **Action Singletons (`TriggerWire<T extends CircuitAction>`)**: Dedicated recipe enforcing compile-time blueprint conformance with `CircuitAction`. Instantiated lazily on first read, memoized in container storage for O(1) subsequent access without recreation/GC churn, and callable using native Dart `call(...)` syntax with arbitrary parameters and return types (sync or async).
- **Dot-Shorthand Tagging**: Supports tagged dependencies with Dart enum dot-shorthands (e.g. `tag: .prod`, `tag: .fast`), enabling multiple distinct singletons of the same generic Dart type without collisions.
- **Reverse Topological Wave Disposal**: Idempotent teardown in reverse dependency waves (`leaves -> roots`), running parallel asynchronous `onDispose` callbacks and aggregating errors into `DisposalException`.
- **On-Demand Introspection & Exporters**: Query direct and transitive dependents (`circuit.inspect().dependentsOf(key)`), inspect topological waves, and generate Mermaid diagrams (`toMermaid()`) or JSON schemas (`toJson()`). Fully tree-shaken in release builds when unused.
- **DevTools Integration & Universal Extension Host**: Ambient `CircuitRegistry` tracks containers in debug mode and exposes VM Service endpoints (`ext.circuitry.getCircuits`, `ext.circuitry.getCircuitGraph`, `ext.circuitry.forceResolveWire`) when explicitly enabled via `CircuitRegistry.instance.registerVmServiceExtensions()`. In profile and release modes, registry tracking and `debugTag` are complete no-ops and tree-shaken with zero runtime or memory overhead. Preconfigured DevTools extension provides auto-discovery across CLI, backend, and Flutter apps.

---

## Installation

```bash
dart pub add circuitry
```

---

## Quickstart

### 1. Define Dependencies

```dart
import 'package:circuitry/circuitry.dart';

enum Environment { dev, prod }

final class const DatabaseConfig(final String path);

final class DatabaseService(final DatabaseConfig config) {
  Future<void> close() async {}
}

final class UserService(final DatabaseService db);

final class SendEmailAction implements CircuitAction {
  final UserService user;
  SendEmailAction(this.user);

  Future<bool> call(String recipient, {String? subject}) async {
    return true;
  }
}
```

### 2. Declare Wires

```dart
// Synchronous wire with tagged enum
final configWire = Wire.tag(
  () => const DatabaseConfig('app.db'),
  tag: Environment.prod,
);

// Asynchronous wire depending on tagged config with disposal hook
final dbWire = AsyncWire.takesTagged<DatabaseConfig, Environment>(Environment.prod).to(
  (config) async => DatabaseService(config),
  onDispose: (service) => service.close(),
);

// Synchronous wire depending on dbWire via tear-off
final userWire = Wire.takes<DatabaseService>().to(UserService.new);

// Action trigger wire depending on userWire
final sendEmailTrigger = TriggerWire.takes<UserService>().to(SendEmailAction.new);
```

### 3. Build & Consume Circuit

```dart
void main() async {
  final circuit = await Circuit.build(
    [
      configWire,
      dbWire,
      userWire,
      sendEmailTrigger,
    ],
    debugTag: 'main_circuit',
  );

  // Synchronous O(1) instance lookup
  final userService = circuit.get<UserService>();

  // Tagged lookup
  final config = circuit.getTagged<DatabaseConfig, Environment>(Environment.prod);

  // Retrieve and invoke action directly
  final sendEmail = circuit.get<SendEmailAction>();
  await sendEmail('alice@example.com', subject: 'Welcome');

  // On-demand DAG introspection (tree-shaken in release if unused)
  final introspection = circuit.inspect();
  print(introspection.toMermaid());

  // Reverse topological wave teardown (users -> db -> config)
  await circuit.dispose();
}
```

---

## DevTools Extension

To keep `circuitry` ultra-lightweight (~28 KB), the interactive visualizer is distributed as an optional companion package: [`circuitry_devtools_extension`](https://pub.dev/packages/circuitry_devtools_extension).

### Opt-in Setup

1. Add `circuitry_devtools_extension` to your `dev_dependencies` so DevTools discovers `extension/devtools/config.yaml` automatically:
```yaml
dev_dependencies:
  circuitry_devtools_extension: ^0.5.2
```

2. Enable the VM Service extensions in debug mode directly from `package:circuitry/circuitry.dart` (do **not** import `circuitry_devtools_extension` inside `lib/`, which triggers `depend_on_referenced_packages`):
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

3. Launch your app in debug mode and open Dart DevTools in your browser or IDE.
4. Select the **Circuitry** tab to explore the interactive DAG canvas, horizontal topological wave columns, cubic Bézier dependency edge splines, startup wave waterfall profiler with critical path calculation, and on-demand wire initialization.

In profile and release modes, DevTools VM Service extensions and ambient tracking are completely disabled and tree-shaken with zero runtime overhead.

---

## Analyzer Plugin

For real-time edit-time validation and best practice warnings inside your IDE and `dart analyze`, add [`circuitry_analyzer_plugin`](https://pub.dev/packages/circuitry_analyzer_plugin) to your `analysis_options.yaml`:

```yaml
plugins:
  circuitry_analyzer_plugin: ^0.1.0
```

All four warning rules (`circuitry_duplicate_wire`, `circuitry_missing_wire`, `circuitry_prefer_trigger_wire`, and `circuitry_avoid_async_in_wire`) are enabled by default with zero extra configuration. Circular dependency detection runs at runtime during `Circuit.build(wires)`.

---

## Flutter Integration

For Flutter applications, see [`circuitry_flutter`](https://pub.dev/packages/circuitry_flutter), which provides `CircuitProvider`, `CircuitState` pattern matching, and `InheritedWidget` scoping.

---

## License

MIT © [Raman Verma](https://github.com/maranix)
