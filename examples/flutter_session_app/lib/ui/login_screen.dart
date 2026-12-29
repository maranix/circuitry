import 'dart:async';

import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_session_app/actions/sign_in_action.dart';
import 'package:flutter_session_app/scopes/app_scope.dart';

/// Minimal sign-in screen invoking [SignInAction] from [AppScope.global].
final class const LoginScreen({super.key}) extends StatefulWidget {
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _emailController = TextEditingController(
    text: 'alice@example.com',
  );
  final FocusNode _emailFocusNode = FocusNode();

  @override
  void dispose() {
    _emailController.dispose();
    _emailFocusNode.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final globalCircuit = CircuitProvider.of(context, tag: AppScope.global);
    final signIn = globalCircuit.get<SignInAction>();
    await signIn(_emailController.text);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'Sign In',
            style: TextStyle(fontSize: 20, color: Color(0xFF000000)),
          ),
          const SizedBox(height: 16),
          EditableText(
            key: const Key('email_input'),
            controller: _emailController,
            focusNode: _emailFocusNode,
            style: const TextStyle(fontSize: 16, color: Color(0xFF000000)),
            cursorColor: const Color(0xFF3F51B5),
            backgroundCursorColor: const Color(0xFFCCCCCC),
          ),
          const SizedBox(height: 16),
          GestureDetector(
            key: const Key('sign_in_button'),
            onTap: () {
              unawaited(_signIn());
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: const Color(0xFF3F51B5),
              child: const Text(
                'Sign in',
                style: TextStyle(color: Color(0xFFFFFFFF)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
