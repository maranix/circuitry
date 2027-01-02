/// Lightweight simulated HTTP client owned by the global scope.
final class AppHttpClient() {
  final List<String> _requestLog = [];
  bool _closed = false;

  /// Recorded request paths issued through this client.
  List<String> get requestLog => .unmodifiable(_requestLog);

  /// Whether [close] has been invoked during scope disposal.
  bool get isClosed => _closed;

  /// Simulates signing in and returning an opaque bearer token.
  Future<String> postSignIn(String email) async {
    _ensureOpen();
    _requestLog.add('POST /auth/sign-in ($email)');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return 'tok_${email.hashCode.abs()}';
  }

  /// Simulates fetching initial tasks for an authenticated user.
  Future<List<String>> fetchInitialTasks({
    required String userId,
    required String bearerToken,
  }) async {
    _ensureOpen();
    _requestLog.add('GET /users/$userId/tasks (token=$bearerToken)');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    return const ['Review architecture notes', 'Verify session cleanup'];
  }

  /// Releases underlying client resources when the global circuit disposes.
  void close() {
    _closed = true;
  }

  void _ensureOpen() {
    if (_closed) {
      throw StateError('AppHttpClient has already been closed.');
    }
  }
}
