import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter_session_app/services/auth_store.dart';
import 'package:flutter_session_app/services/http_client.dart';

/// Action that authenticates an email address and activates a [UserSession].
final class SignInAction(
  final AuthStore _authStore,
  final AppHttpClient _httpClient,
) implements CircuitAction {
  /// Signs in [email] and stores the resulting session in [AuthStore].
  Future<UserSession> call({required String email}) async {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty) {
      throw ArgumentError.value(email, 'email', 'Email must not be empty.');
    }
    final localPart = normalized.split('@').first;
    final displayName = localPart.isEmpty
        ? 'Member'
        : '${localPart[0].toUpperCase()}${localPart.substring(1)}';
    final token = await _httpClient.postSignIn(normalized);
    final session = UserSession(
      userId: 'user_$localPart',
      displayName: displayName,
      token: token,
    );
    _authStore.setSession(session);
    return session;
  }
}

/// Action that clears the current [UserSession] and tears down the session scope.
final class SignOutAction(final AuthStore _authStore) implements CircuitAction {
  /// Ends the active session.
  void call() => _authStore.clearSession();
}
