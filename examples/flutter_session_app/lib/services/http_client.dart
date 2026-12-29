/// Minimal HTTP client contract used across global and session scopes.
abstract interface class AppHttpClient {
  Future<String> post(String path, Map<String, Object?> body);
  Future<void> close();
}

/// Lightweight in-process stub client (no real network calls).
final class StubHttpClient implements AppHttpClient {
  bool isClosed = false;

  @override
  Future<String> post(String path, Map<String, Object?> body) async {
    if (isClosed) {
      throw StateError('StubHttpClient has already been closed.');
    }
    return 'ok:$path';
  }

  @override
  Future<void> close() async {
    isClosed = true;
  }
}
