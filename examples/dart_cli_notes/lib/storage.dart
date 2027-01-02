import 'dart:convert';
import 'dart:io';

/// Deployment environment tags used to scope [NotesConfig] registrations.
enum Environment { local, test }

/// Configuration for the notes backing store.
final class const NotesConfig(final String filePath);

/// A single persisted note entry.
final class Note({
  required final int id,
  required final String text,
  required final DateTime createdAt,
}) {
  /// Serializes this note into a JSON-compatible map.
  Map<String, Object?> toJson() => {
    'id': id,
    'text': text,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  /// Decodes a [Note] from a validated JSON object.
  factory fromJson(Map<String, Object?> json) => switch (json) {
    {
      'id': final int id,
      'text': final String text,
      'createdAt': final String createdAt,
    } =>
      Note(id: id, text: text, createdAt: DateTime.parse(createdAt).toUtc()),
    _ => throw const FormatException(
      'Invalid note entry; expected id, text, and createdAt fields.',
    ),
  };
}

/// Persistence contract consumed by note actions.
abstract interface class NotesStore {
  /// Returns an unmodifiable snapshot of stored notes.
  List<Note> listNotes();

  /// Appends a new note with [text] and persists it.
  Future<Note> addNote(String text);

  /// Removes all stored notes and persists the empty state.
  Future<void> clearNotes();

  /// Flushes pending writes and releases in-memory state.
  Future<void> close();
}

/// JSON-file-backed [NotesStore] implementation.
final class FileNotesStore._(final File _file, final List<Note> _notes)
    implements NotesStore {
  bool _isClosed = false;
  Future<void> _pendingWrite = .value();

  /// Whether [close] has completed on this store.
  bool get isClosed => _isClosed;

  /// Opens [config.filePath], creating parent directories when needed.
  static Future<FileNotesStore> open(NotesConfig config) async {
    final file = File(config.filePath);
    await file.parent.create(recursive: true);

    final notes = <Note>[];
    if (await file.exists()) {
      final raw = await file.readAsString();
      if (raw.trim().isNotEmpty) {
        final Object? decoded = jsonDecode(raw);
        if (decoded is! List<Object?>) {
          throw FormatException('Expected a JSON array in ${config.filePath}.');
        }
        for (final entry in decoded) {
          if (entry is! Map<Object?, Object?>) {
            throw FormatException(
              'Expected JSON objects inside ${config.filePath}.',
            );
          }
          notes.add(Note.fromJson(Map<String, Object?>.from(entry)));
        }
      }
    }

    return FileNotesStore._(file, notes);
  }

  @override
  List<Note> listNotes() {
    _checkOpen();
    return .unmodifiable(_notes);
  }

  @override
  Future<Note> addNote(String text) async {
    _checkOpen();
    final nextId = _notes.isEmpty ? 1 : _notes.last.id + 1;
    final note = Note(
      id: nextId,
      text: text,
      createdAt: DateTime.now().toUtc(),
    );
    _notes.add(note);
    await _persist();
    return note;
  }

  @override
  Future<void> clearNotes() async {
    _checkOpen();
    _notes.clear();
    await _persist();
  }

  @override
  Future<void> close() async {
    if (_isClosed) return;
    _isClosed = true;
    await _pendingWrite;
    _notes.clear();
  }

  Future<void> _persist() {
    final snapshot = jsonEncode([for (final note in _notes) note.toJson()]);
    final write = _pendingWrite.then((_) => _writeAtomically(snapshot));
    _pendingWrite = write.catchError((Object _) {});
    return write;
  }

  Future<void> _writeAtomically(String payload) async {
    final tempFile = File('${_file.path}.tmp');
    await tempFile.writeAsString('$payload\n', flush: true);
    await tempFile.rename(_file.path);
  }

  void _checkOpen() {
    if (_isClosed) {
      throw StateError('FileNotesStore has already been closed.');
    }
  }
}

/// In-memory [NotesStore] used to swap storage wires without mocks in tests.
final class InMemoryNotesStore implements NotesStore {
  final List<Note> _notes = [];
  bool _isClosed = false;

  /// Whether [close] has been invoked on this store.
  bool get isClosed => _isClosed;

  /// Async factory matching [FileNotesStore.open]'s wire signature.
  static Future<InMemoryNotesStore> open(NotesConfig _) async =>
      InMemoryNotesStore();

  @override
  List<Note> listNotes() {
    _checkOpen();
    return .unmodifiable(_notes);
  }

  @override
  Future<Note> addNote(String text) async {
    _checkOpen();
    final nextId = _notes.isEmpty ? 1 : _notes.last.id + 1;
    final note = Note(
      id: nextId,
      text: text,
      createdAt: DateTime.now().toUtc(),
    );
    _notes.add(note);
    return note;
  }

  @override
  Future<void> clearNotes() async {
    _checkOpen();
    _notes.clear();
  }

  @override
  Future<void> close() async {
    _isClosed = true;
    _notes.clear();
  }

  void _checkOpen() {
    if (_isClosed) {
      throw StateError('InMemoryNotesStore has already been closed.');
    }
  }
}
