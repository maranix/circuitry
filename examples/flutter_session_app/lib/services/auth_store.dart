import 'package:flutter/foundation.dart';

/// Immutable authenticated session descriptor.
final class const UserSession({
  required final String userId,
  required final String displayName,
  required final String token,
});

/// Holds reactive authentication state outside the DI container.
///
/// Circuitry manages object construction and disposal, while reactive UI
/// updates flow through Flutter's [ValueNotifier] / [ValueListenableBuilder].
final class AuthStore() {
  final ValueNotifier<UserSession?> _session = ValueNotifier<UserSession?>(
    null,
  );
  bool _disposed = false;

  /// Emits the active [UserSession], or `null` when signed out.
  ValueListenable<UserSession?> get session => _session;

  /// The currently signed-in session, or `null`.
  UserSession? get currentSession => _session.value;

  /// Whether [dispose] has been called.
  bool get isDisposed => _disposed;

  /// Activates [next] as the signed-in session.
  void setSession(UserSession next) {
    _session.value = next;
  }

  /// Clears the active session, triggering session scope teardown.
  void clearSession() {
    _session.value = null;
  }

  /// Releases the underlying notifier when the global circuit disposes.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _session.dispose();
  }
}
