import 'package:circuitry/circuitry.dart';

import 'storage.dart';

/// Validates and persists a new note.
final class AddNoteAction(final NotesStore _store) implements CircuitAction {
  /// Trims [rawText], rejects blank input, and returns the created [Note].
  Future<Note> call(String rawText) {
    final text = rawText.trim();
    if (text.isEmpty) {
      throw ArgumentError.value(rawText, 'text', 'Note text cannot be empty.');
    }
    return _store.addNote(text);
  }
}

/// Returns all currently stored notes.
final class ListNotesAction(final NotesStore _store) implements CircuitAction {
  /// Lists notes in insertion order.
  List<Note> call() => _store.listNotes();
}

/// Deletes all stored notes.
final class ClearNotesAction(final NotesStore _store) implements CircuitAction {
  /// Clears the backing store.
  Future<void> call() => _store.clearNotes();
}
