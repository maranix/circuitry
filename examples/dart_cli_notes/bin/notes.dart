import 'dart:io';

import 'package:circuitry/circuitry.dart';
import 'package:dart_cli_notes/actions.dart';
import 'package:dart_cli_notes/circuit.dart';
import 'package:dart_cli_notes/storage.dart';

Future<void> main(List<String> args) async {
  final circuit = await Circuit.build(
    buildNotesWires(Environment.local),
    debugTag: 'notes_cli',
  );

  try {
    switch (args) {
      case ['--help'] || ['-h']:
        _printUsage(stdout);
      case ['--graph']:
        stdout.writeln(circuit.inspect().toMermaid());
      case ['add', final text]:
        await circuit.get<AddNoteAction>()(text);
        stdout.writeln('Added note: $text');
      case ['list'] || []:
        final notes = await circuit.get<ListNotesAction>()();
        if (notes.isEmpty) {
          stdout.writeln('No notes yet.');
        } else {
          for (var i = 0; i < notes.length; i++) {
            stdout.writeln('${i + 1}. ${notes[i]}');
          }
        }
      default:
        _printUsage(stderr);
        exitCode = 64;
    }
  } on ArgumentError catch (error) {
    stderr.writeln('Error: ${error.message}');
    exitCode = 64;
  } finally {
    await circuit.dispose();
  }
}

void _printUsage(IOSink sink) {
  sink.writeln('''
Usage: dart run bin/notes.dart <command>

Commands:
  add "<text>"   Add a note to .notes.json
  list           List all notes (default when omitted)
  --graph        Print the Circuitry DAG as a Mermaid flowchart
  --help, -h     Show this help message''');
}
