import 'package:circuitry/circuitry.dart';

import 'actions.dart';
import 'storage.dart';

/// Builds the declarative wire list for the notes CLI.
///
/// Pass a custom [storeWire] (such as [InMemoryNotesStore.open]) to replace
/// JSON file storage without changing any action or consumer code.
List<CircuitWire> buildNotesWires({
  Environment env = .local,
  String filePath = 'notes.json',
  AsyncWire<NotesStore>? storeWire,
}) => [
  Wire.tag<NotesConfig, Environment>(() => NotesConfig(filePath), tag: env),
  storeWire ??
      AsyncWire.takesTagged<NotesConfig, Environment>(env).to<NotesStore>(
        FileNotesStore.open,
        onDispose: (store) => store.close(),
      ),
  TriggerWire.takes<NotesStore>().to(AddNoteAction.new),
  TriggerWire.takes<NotesStore>().to(ListNotesAction.new),
  TriggerWire.takes<NotesStore>().to(ClearNotesAction.new),
];

/// Compiles and initializes a [Circuit] for the notes CLI.
Future<Circuit> buildNotesCircuit({
  Environment env = .local,
  String filePath = 'notes.json',
  AsyncWire<NotesStore>? storeWire,
}) => Circuit.build(
  buildNotesWires(env: env, filePath: filePath, storeWire: storeWire),
  debugTag: 'notes_${env.name}',
);
