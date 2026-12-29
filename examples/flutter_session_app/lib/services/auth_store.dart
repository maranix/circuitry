import 'package:flutter/foundation.dart';

/// Immutable snapshot describing the signed-in user.
final class const UserSession(final String userId, final String email);

/// Holds the active [UserSession] for the lifetime of the global circuit.
final class AuthStore {
  final ValueNotifier<UserSession?> session = ValueNotifier<UserSession?>(null);

  void signIn(UserSession nextSession) {
    session.value = nextSession;
  }

  void signOut() {
    session.value = null;
  }

  void dispose() {
    session.dispose();
  }
}
