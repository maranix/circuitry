import 'package:circuitry/circuitry.dart';
import 'package:dart_cli_notes/storage.dart';

/// Action that validates and appends a note to [NotesStore].
final class AddNoteAction(final NotesStore _store) implements CircuitAction {
  Future<void> call(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(text, 'text', 'Note text cannot be empty.');
    }
    await _store.add(trimmed);
  }
}

/// Action that reads all persisted notes from [NotesStore].
final class ListNotesAction(final NotesStore _store) implements CircuitAction {
  Future<List<String>> call() => _store.listAll();
}
