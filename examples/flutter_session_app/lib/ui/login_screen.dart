import 'dart:async';

import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_session_app/actions/sign_in_action.dart';
import 'package:flutter_session_app/scopes/app_scope.dart';

/// Pure-widgets sign-in screen reading [SignInAction] from `AppScope.global`.
final class const LoginScreen({super.key}) extends StatefulWidget {
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

final class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _emailController = TextEditingController(
    text: 'alice@example.com',
  );
  final FocusNode _focusNode = FocusNode();
  bool _submitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _handleSignIn(SignInAction signIn) async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    try {
      await signIn(email: _emailController.text);
    } on ArgumentError catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = '${error.message}';
      });
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0D1117),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const .all(24),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF161B22),
                borderRadius: const .all(.circular(12)),
                border: Border.all(color: const Color(0xFF30363D)),
              ),
              child: Padding(
                padding: const .all(24),
                child: Column(
                  mainAxisSize: .min,
                  crossAxisAlignment: .stretch,
                  children: [
                    const Text(
                      'Session Workspace',
                      style: TextStyle(
                        color: Color(0xFFE6EDF3),
                        fontSize: 22,
                        fontWeight: .bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Sign in to compile an isolated AppScope.session circuit.',
                      style: TextStyle(color: Color(0xFF9BA7B4), fontSize: 13),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Email',
                      style: TextStyle(
                        color: Color(0xFF9BA7B4),
                        fontSize: 12,
                        fontWeight: .w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D1117),
                        borderRadius: const .all(.circular(8)),
                        border: Border.all(color: const Color(0xFF30363D)),
                      ),
                      child: Padding(
                        padding: const .symmetric(horizontal: 12, vertical: 10),
                        child: EditableText(
                          key: const Key('email_input'),
                          controller: _emailController,
                          focusNode: _focusNode,
                          style: const TextStyle(
                            color: Color(0xFFE6EDF3),
                            fontSize: 14,
                          ),
                          cursorColor: const Color(0xFF58A6FF),
                          backgroundCursorColor: const Color(0xFF30363D),
                        ),
                      ),
                    ),
                    if (_errorMessage case final message?) ...[
                      const SizedBox(height: 8),
                      Text(
                        message,
                        style: const TextStyle(
                          color: Color(0xFFF87171),
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    CircuitBuilder<SignInAction>(
                      circuitTag: AppScope.global,
                      builder: (_, signIn) => GestureDetector(
                        key: const Key('sign_in_button'),
                        onTap: _submitting
                            ? null
                            : () => unawaited(_handleSignIn(signIn)),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: _submitting
                                ? const Color(0xFF30363D)
                                : const Color(0xFF238636),
                            borderRadius: const .all(.circular(8)),
                          ),
                          child: Padding(
                            padding: const .symmetric(vertical: 12),
                            child: Text(
                              _submitting ? 'Signing in...' : 'Sign In',
                              textAlign: .center,
                              style: const TextStyle(
                                color: Color(0xFFFFFFFF),
                                fontSize: 14,
                                fontWeight: .w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
