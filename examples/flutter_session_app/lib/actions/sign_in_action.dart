import 'package:circuitry/circuitry.dart';
import 'package:flutter_session_app/services/auth_store.dart';
import 'package:flutter_session_app/services/http_client.dart';

/// Action that authenticates a user and updates the global [AuthStore].
final class SignInAction(final AuthStore _authStore, final AppHttpClient _http)
    implements CircuitAction {
  Future<UserSession> call(String email) async {
    final trimmed = email.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(email, 'email', 'Email cannot be empty.');
    }
    await _http.post('/auth/sign-in', {'email': trimmed});
    final userId = trimmed.toLowerCase();
    final session = UserSession(userId, trimmed);
    _authStore.signIn(session);
    return session;
  }
}
