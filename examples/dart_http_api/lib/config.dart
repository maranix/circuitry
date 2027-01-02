/// Deployment environment tags for [ApiConfig] registrations.
enum Environment { dev, prod, test }

/// Role tags distinguishing primary and read-replica [UserStore] instances.
enum StoreRole { primary, readReplica }

/// Immutable runtime configuration for the HTTP API server.
final class const ApiConfig({
  required final Environment environment,
  required final String host,
  required final int port,
  final Duration startupDelay = .zero,
});

/// Injectable UTC clock for deterministic tests.
final class Clock(final DateTime Function() _now) {
  /// Creates a clock backed by [DateTime.now].
  new system() : this(_systemNow);

  static DateTime _systemNow() => DateTime.now().toUtc();

  /// Returns the current timestamp in UTC.
  DateTime now() => _now();
}

/// Lifecycle-aware log sink closed last during reverse-wave disposal.
final class Logger(final void Function(String line) _sink) {
  bool _isClosed = false;

  /// Whether [close] has been invoked.
  bool get isClosed => _isClosed;

  /// Writes [message] to the configured sink unless already closed.
  void log(String message) {
    if (_isClosed) return;
    _sink(message);
  }

  /// Emits a final shutdown line and stops accepting messages.
  Future<void> close() async {
    if (_isClosed) return;
    _sink('dispose:logger');
    _isClosed = true;
  }
}
