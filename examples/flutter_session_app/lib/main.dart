import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_session_app/scopes/app_scope.dart';
import 'package:flutter_session_app/scopes/global_wires.dart';
import 'package:flutter_session_app/scopes/session_wires.dart';
import 'package:flutter_session_app/services/auth_store.dart';
import 'package:flutter_session_app/services/http_client.dart';
import 'package:flutter_session_app/ui/login_screen.dart';
import 'package:flutter_session_app/ui/tasks_screen.dart';

/// Builder signature allowing tests to supply session-scope overrides.
typedef SessionOverridesBuilder = List<CircuitWire> Function(
  UserSession session,
  AppHttpClient http,
);

void main() {
  runApp(const SessionApp());
}

/// Root widget demonstrating nested [CircuitProvider] scopes (`global` -> `session`).
///
/// Because [CircuitProvider] evaluates `wires` and `overrides` once in `initState`,
/// no manual wire-list memoization is needed in parent widgets.
final class const SessionApp({
  super.key,
  final CircuitWiresBuilder? globalOverrides,
  final SessionOverridesBuilder? sessionOverridesBuilder,
  final CircuitDisposalCallback? onSessionDisposing,
  final CircuitDisposalCallback? onGlobalDisposing,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      color: const Color(0xFF3F51B5),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (ctx, _, _) => builder(ctx),
      ),
      home: Container(
        color: const Color(0xFFFFFFFF),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: CircuitProvider(
            tag: AppScope.global,
            wires: buildGlobalWires,
            overrides: globalOverrides,
            onDisposing: onGlobalDisposing,
            builder: (context, state) => switch (state) {
              CircuitBuilding() => const Center(child: Text('Loading...')),
              CircuitFailure(:final error) => Center(
                child: Text('Global init failed: $error'),
              ),
              CircuitReady() => CircuitBuilder<AuthStore>(
                circuitTag: AppScope.global,
                builder: (context, authStore) =>
                    ValueListenableBuilder<UserSession?>(
                      valueListenable: authStore.session,
                      builder: (context, session, _) {
                        if (session == null) {
                          return const LoginScreen();
                        }
                        final http = CircuitProvider.of(
                          context,
                          tag: AppScope.global,
                        ).get<AppHttpClient>();
                        return CircuitProvider(
                          key: ValueKey(session.userId),
                          tag: AppScope.session,
                          wires: () => buildSessionWires(session, http),
                          overrides: sessionOverridesBuilder == null
                              ? null
                              : () => sessionOverridesBuilder!(session, http),
                          onDisposing: onSessionDisposing,
                          builder: (context, state) => switch (state) {
                            CircuitBuilding() => const Center(
                              child: Text('Opening session...'),
                            ),
                            CircuitFailure(:final error) => Center(
                              child: Text('Session init failed: $error'),
                            ),
                            CircuitReady() => const TasksScreen(),
                          },
                        );
                      },
                    ),
              ),
            },
          ),
        ),
      ),
    );
  }
}
