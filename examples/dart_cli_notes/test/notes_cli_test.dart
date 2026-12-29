import 'package:circuitry/circuitry.dart';
import 'package:dart_cli_notes/actions.dart';
import 'package:dart_cli_notes/circuit.dart';
import 'package:dart_cli_notes/storage.dart';
import 'package:test/test.dart';

void main() {
  test(
    'compiles DAG, executes actions, exports Mermaid, and disposes store',
    () async {
      final store = InMemoryNotesStore();
      final circuit = await Circuit.build(
        buildNotesWires(Environment.test),
        overrides: [
          AsyncWire.takesTagged<NotesConfig, Environment>(Environment.test)
              .to<NotesStore>((_) async => store, onDispose: (s) => s.close()),
        ],
        debugTag: 'notes_cli_test',
      );

      final addNote = circuit.get<AddNoteAction>();
      final listNotes = circuit.get<ListNotesAction>();

      await expectLater(addNote('   '), throwsA(isA<ArgumentError>()));
      await addNote('Ship v0.2');
      await addNote('Inspect DAG graph');

      expect(await listNotes(), ['Ship v0.2', 'Inspect DAG graph']);

      final mermaid = circuit.inspect().toMermaid();
      expect(mermaid, contains('flowchart TD'));
      expect(mermaid, contains('NotesConfig'));
      expect(mermaid, contains('NotesStore'));
      expect(mermaid, contains('AddNoteAction'));
      expect(mermaid, contains('ListNotesAction'));

      expect(store.isClosed, isFalse);
      await circuit.dispose();
      expect(store.isClosed, isTrue);
    },
  );
}
