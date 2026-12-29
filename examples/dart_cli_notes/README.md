# dart_cli_notes

Minimal pure Dart CLI example demonstrating `circuitry` (`Wire.tag`, `AsyncWire` with `onDispose`, `TriggerWire`, and `circuit.inspect().toMermaid()`) with zero Flutter dependencies.

## Usage

```bash
cd examples/dart_cli_notes
dart run bin/notes.dart add "Ship v0.2"
dart run bin/notes.dart list
dart run bin/notes.dart --graph
```

## Test

```bash
dart test
```
