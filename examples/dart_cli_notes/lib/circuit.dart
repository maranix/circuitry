import 'package:circuitry/circuitry.dart';
import 'package:dart_cli_notes/actions.dart';
import 'package:dart_cli_notes/storage.dart';

/// Default file path used when running the notes CLI locally.
const defaultNotesFilePath = '.notes.json';

/// Builds the DAG wire definitions for the notes CLI.
List<CircuitWire> buildNotesWires(Environment env, {String? filePath}) {
  return [
    Wire.tag(() => NotesConfig(filePath ?? defaultNotesFilePath), tag: env),
    AsyncWire.takesTagged<NotesConfig, Environment>(env)
        .to(FileNotesStore.open, onDispose: (store) => store.close()),
    TriggerWire.takes<NotesStore>().to(AddNoteAction.new),
    TriggerWire.takes<NotesStore>().to(ListNotesAction.new),
  ];
}
