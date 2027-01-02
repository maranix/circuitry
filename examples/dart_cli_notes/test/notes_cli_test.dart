import 'dart:io';

import 'package:circuitry/circuitry.dart';
import 'package:dart_cli_notes/actions.dart';
import 'package:dart_cli_notes/circuit.dart';
import 'package:dart_cli_notes/storage.dart';
import 'package:test/test.dart';

import '../bin/notes.dart';

void main() {
  late Directory tempDir;
  late String notesPath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('circuitry_notes_test_');
    notesPath = '${tempDir.path}${Platform.pathSeparator}notes.json';
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'persists added notes across separate circuit runs and clears',
    () async {
      final addOut = StringBuffer();
      final err = StringBuffer();

      final addCode = await runNotesCli(
        ['--file', notesPath, 'add', 'Ship Circuitry 0.6.0'],
        out: addOut,
        err: err,
        env: .test,
      );
      expect(addCode, 0);
      expect(addOut.toString(), contains('Added #1: Ship Circuitry 0.6.0'));
      expect(err.toString(), isEmpty);

      // New CLI invocation builds a fresh circuit and reads from disk.
      final listOut = StringBuffer();
      final listCode = await runNotesCli(
        ['--file', notesPath, 'list'],
        out: listOut,
        err: err,
        env: .test,
      );
      expect(listCode, 0);
      expect(listOut.toString(), contains('#1 Ship Circuitry 0.6.0'));

      final clearOut = StringBuffer();
      final clearCode = await runNotesCli(
        ['--file', notesPath, 'clear'],
        out: clearOut,
        err: err,
        env: .test,
      );
      expect(clearCode, 0);
      expect(clearOut.toString(), contains('Cleared all notes.'));

      final emptyListOut = StringBuffer();
      final emptyListCode = await runNotesCli(
        ['--file', notesPath, 'list'],
        out: emptyListOut,
        err: err,
        env: .test,
      );
      expect(emptyListCode, 0);
      expect(emptyListOut.toString(), contains('No notes yet.'));
    },
  );

  test('rejects empty and whitespace-only note text', () async {
    final out = StringBuffer();
    final err = StringBuffer();

    final emptyCode = await runNotesCli(
      ['--file', notesPath, 'add', '   '],
      out: out,
      err: err,
      env: .test,
    );
    expect(emptyCode, 64);
    expect(err.toString(), contains('cannot be empty'));
    expect(out.toString(), isEmpty);
  });

  test('outputs Mermaid DAG when --graph is passed', () async {
    final out = StringBuffer();
    final err = StringBuffer();

    final code = await runNotesCli(
      ['--file', notesPath, '--graph'],
      out: out,
      err: err,
      env: .test,
    );
    expect(code, 0);
    final mermaid = out.toString();
    expect(mermaid, contains('flowchart TD'));
    expect(mermaid, contains('NotesConfig#Environment.test'));
    expect(mermaid, contains('NotesStore'));
    expect(mermaid, contains('AddNoteAction'));
    expect(err.toString(), isEmpty);
  });

  test('swaps FileNotesStore for InMemoryNotesStore without mocks', () async {
    late InMemoryNotesStore capturedStore;

    final memoryStoreWire =
        AsyncWire.takesTagged<NotesConfig, Environment>(.test)
            .to<NotesStore>((config) async {
              final store = await InMemoryNotesStore.open(config);
              capturedStore = store;
              return store;
            }, onDispose: (store) => store.close());

    final circuit = await buildNotesCircuit(
      env: .test,
      filePath: notesPath,
      storeWire: memoryStoreWire,
    );
    try {
      final config = circuit.getTagged<NotesConfig, Environment>(.test);
      expect(config.filePath, notesPath);

      final added = await circuit.get<AddNoteAction>()('In-memory note');
      expect(added.id, 1);
      expect(circuit.get<ListNotesAction>()().single.text, 'In-memory note');
      expect(await File(notesPath).exists(), isFalse);
      expect(capturedStore.isClosed, isFalse);

      await circuit.get<ClearNotesAction>()();
      expect(circuit.get<ListNotesAction>()(), isEmpty);
    } finally {
      await circuit.dispose();
    }

    expect(capturedStore.isClosed, isTrue);
  });
}
