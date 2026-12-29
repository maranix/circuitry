import 'dart:convert';
import 'dart:io';

/// Deployment environments for tagging configuration wires.
enum Environment { local, test }

/// Storage configuration holding the backing notes file path.
final class const NotesConfig(final String filePath);

/// Persistence contract for storing and reading notes.
abstract interface class NotesStore {
  Future<void> add(String text);
  Future<List<String>> listAll();
  Future<void> close();
}

/// File-backed [NotesStore] storing notes as a JSON array.
final class FileNotesStore(final File _file) implements NotesStore {
  bool _isClosed = false;

  /// Whether [close] has completed on this store.
  bool get isClosed => _isClosed;

  /// Opens a [FileNotesStore] for [config]. Parent directories are created lazily on write.
  static Future<NotesStore> open(NotesConfig config) async {
    return FileNotesStore(File(config.filePath));
  }

  @override
  Future<void> add(String text) async {
    _checkOpen();
    final notes = await _readNotes();
    notes.add(text);
    await _file.parent.create(recursive: true);
    await _file.writeAsString(jsonEncode(notes), flush: true);
  }

  @override
  Future<List<String>> listAll() async {
    _checkOpen();
    return _readNotes();
  }

  @override
  Future<void> close() async {
    _isClosed = true;
  }

  Future<List<String>> _readNotes() async {
    if (!await _file.exists()) return [];
    final contents = await _file.readAsString();
    if (contents.trim().isEmpty) return [];
    final decoded = jsonDecode(contents);
    if (decoded is! List<Object?>) {
      throw FormatException('Expected a JSON array in ${_file.path}.');
    }
    return [for (final item in decoded) '$item'];
  }

  void _checkOpen() {
    if (_isClosed) {
      throw StateError('FileNotesStore has already been closed.');
    }
  }
}

/// In-memory [NotesStore] for unit testing with disposal tracking.
final class InMemoryNotesStore implements NotesStore {
  final List<String> _notes = [];
  bool isClosed = false;

  @override
  Future<void> add(String text) async {
    if (isClosed) {
      throw StateError('InMemoryNotesStore has already been closed.');
    }
    _notes.add(text);
  }

  @override
  Future<List<String>> listAll() async {
    if (isClosed) {
      throw StateError('InMemoryNotesStore has already been closed.');
    }
    return List<String>.unmodifiable(_notes);
  }

  @override
  Future<void> close() async {
    isClosed = true;
  }
}
