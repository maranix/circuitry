import 'dart:io';

import 'package:circuitry/circuitry.dart';
import 'package:dart_cli_notes/actions.dart';
import 'package:dart_cli_notes/circuit.dart';
import 'package:dart_cli_notes/storage.dart';

const _usage = '''
Usage: dart run bin/notes.dart [--file <path>] <command>

Commands:
  add "<text>"   Append a new note
  list           Print all stored notes
  clear          Remove all stored notes
  --graph        Print the dependency DAG as a Mermaid flowchart
  --help, -h     Show this help message
''';

Future<void> main(List<String> args) async {
  // Enable DevTools VM service inspection only when assertions are active.
  assert(() {
    CircuitRegistry.instance.registerVmServiceExtensions();
    return true;
  }());

  exitCode = await runNotesCli(args, out: stdout, err: stderr);
}

/// Runs the notes CLI against [args] and returns the process exit code.
Future<int> runNotesCli(
  List<String> args, {
  required StringSink out,
  required StringSink err,
  Environment env = .local,
  String defaultFilePath = 'notes.json',
  AsyncWire<NotesStore>? storeWire,
}) async {
  var filePath = defaultFilePath;
  final positional = <String>[];
  var showGraph = false;

  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--help' || '-h':
        out.write(_usage);
        return 0;
      case '--graph':
        showGraph = true;
      case '--file':
        if (i + 1 >= args.length) {
          err.writeln('Missing path after --file.');
          err.write(_usage);
          return 64;
        }
        filePath = args[++i];
      default:
        positional.add(args[i]);
    }
  }

  if (!showGraph && positional.isEmpty) {
    err.write(_usage);
    return 64;
  }

  final circuit = await buildNotesCircuit(
    env: env,
    filePath: filePath,
    storeWire: storeWire,
  );
  try {
    if (showGraph) {
      out.writeln(circuit.inspect().toMermaid());
      return 0;
    }

    switch (positional) {
      case ['add', ...final rest]:
        final addNote = circuit.get<AddNoteAction>();
        final note = await addNote(rest.join(' '));
        out.writeln('Added #${note.id}: ${note.text}');
        return 0;
      case ['list']:
        final listNotes = circuit.get<ListNotesAction>();
        final notes = listNotes();
        if (notes.isEmpty) {
          out.writeln('No notes yet.');
        } else {
          for (final note in notes) {
            out.writeln('#${note.id} ${note.text}');
          }
        }
        return 0;
      case ['clear']:
        final clearNotes = circuit.get<ClearNotesAction>();
        await clearNotes();
        out.writeln('Cleared all notes.');
        return 0;
      default:
        err.writeln('Unknown command: ${positional.join(' ')}');
        err.write(_usage);
        return 64;
    }
  } on ArgumentError catch (error) {
    err.writeln(error.message ?? error.toString());
    return 64;
  } on FormatException catch (error) {
    err.writeln('Failed to parse notes file: ${error.message}');
    return 1;
  } finally {
    await circuit.dispose();
  }
}
