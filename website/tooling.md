# DevTools & Analyzer

Circuitry ships two optional first-party tooling packages.

## Analyzer Plugin

`circuitry_analyzer_plugin` runs inside the Dart Analysis Server to catch graph mistakes as you type.

Add it to your `analysis_options.yaml`:

```yaml
plugins:
  circuitry_analyzer_plugin: ^0.1.0
```

All four rules are enabled by default as warnings:

- **`circuitry_duplicate_wire`**: Flags duplicate `(Type, Enum?)` keys in static `Circuit.build([...])` or `CircuitProvider(wires: () => [...])` lists (including single-return block bodies).
- **`circuitry_missing_wire`**: Catches missing `.takes<T>()` / `.takesTagged<T, K>()` dependencies in static wire lists (skips lists with spread operators or non-wire expressions).
- **`circuitry_prefer_trigger_wire`**: Enforces `TriggerWire` for classes implementing `CircuitAction`.
- **`circuitry_avoid_async_in_wire`**: Warns when a synchronous `Wire` returns a `Future<T>`.

::: info Cycle detection
Static circular dependency detection is not performed by the analyzer plugin. Cycles are detected at runtime during `Circuit.build(wires)`, which throws `CircularDependencyException` with the exact cycle path.
:::

## DevTools Extension

`circuitry_devtools_extension` adds a **Circuitry** tab to Dart & Flutter DevTools with an interactive DAG canvas, wave waterfall profiler, and live wire inspector.

1. Add it to `dev_dependencies` so DevTools discovers `extension/devtools/config.yaml` automatically with zero weight in release builds:

```yaml
dev_dependencies:
  circuitry_devtools_extension: ^0.5.2
```

2. Enable the VM Service extensions in debug mode via `CircuitRegistry.instance.registerVmServiceExtensions()` from `package:circuitry/circuitry.dart` (also re-exported by `package:circuitry_flutter/circuitry_flutter.dart`). Do **not** import `package:circuitry_devtools_extension/...` inside `lib/`, which triggers `depend_on_referenced_packages`.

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
