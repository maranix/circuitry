# dart_cli_notes

A pure Dart CLI example backed by a local JSON file, demonstrating `circuitry` in a zero-codegen command-line application.

## What It Showcases

- **Enum-tagged configuration**: `Environment.local` and `Environment.test` tag `NotesConfig` via `Wire.tag<NotesConfig, Environment>`.
- **Async resource lifecycle**: `FileNotesStore.open` is wired with `AsyncWire.takesTagged` and paired with `onDispose: (store) => store.close()` for reverse-wave teardown.
- **Action blueprints**: `AddNoteAction`, `ListNotesAction`, and `ClearNotesAction` implement `CircuitAction` and are wired as `TriggerWire` singletons via constructor tear-offs.
- **Graph inspection**: `--graph` prints the DAG as a Mermaid flowchart via `circuit.inspect().toMermaid()`.
- **Debug-only DevTools registration**: `bin/notes.dart` guards `CircuitRegistry.instance.registerVmServiceExtensions()` inside `assert(...)` without importing `circuitry_devtools_extension`.
- **Swap-ability without mocks**: Tests replace the storage wire with `InMemoryNotesStore` by passing an alternate `storeWire` to `buildNotesCircuit`.

## Commands

Run from `examples/dart_cli_notes`:

```bash
# Show usage
dart run bin/notes.dart --help

# Add, list, and clear notes (defaults to notes.json)
dart run bin/notes.dart add "Buy coffee beans"
dart run bin/notes.dart list
dart run bin/notes.dart clear

# Use a custom JSON file
dart run bin/notes.dart --file /tmp/my_notes.json add "Try Circuitry"
dart run bin/notes.dart --file /tmp/my_notes.json list

# Print the dependency DAG as Mermaid
dart run bin/notes.dart --graph

# Run tests
dart test
```
