import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_session_app/scopes/app_scope.dart';
import 'package:flutter_session_app/scopes/global_wires.dart';
import 'package:flutter_session_app/scopes/session_wires.dart';
import 'package:flutter_session_app/services/auth_store.dart';
import 'package:flutter_session_app/services/http_client.dart';
import 'package:flutter_session_app/services/task_repository.dart';
import 'package:flutter_session_app/ui/login_screen.dart';
import 'package:flutter_session_app/ui/tasks_screen.dart';

void main() {
  if (kDebugMode) {
    CircuitRegistry.instance.registerVmServiceExtensions();
  }
  runApp(const SessionApp());
}

/// Root widget hosting the lightweight `AppScope.global` circuit and mounting
/// an isolated `AppScope.session` sub-circuit whenever a user signs in.
final class const SessionApp({
  super.key,
  final TaskRepositoryOpener openRepository = TaskRepository.open,
  final CircuitStateListener? onGlobalStateChange,
  final CircuitStateListener? onSessionStateChange,
}) extends StatefulWidget {
  @override
  State<SessionApp> createState() => _SessionAppState();
}

final class _SessionAppState extends State<SessionApp> {
  // Cached on State so widget rebuilds never allocate fresh wire instances.
  late final List<CircuitWire> _globalWires = buildGlobalWires();

  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      color: const Color(0xFF1F6FEB),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (ctx, _, _) => builder(ctx),
      ),
      home: CircuitProvider(
        tag: AppScope.global,
        wires: _globalWires,
        listener: (context, state) {
          switch (state) {
            case CircuitBuilding():
              debugPrint('[GlobalScope] Compiling global circuit...');
            case CircuitReady(:final circuit):
              // Read from state rather than CircuitProvider.of(context).
              debugPrint(
                '[GlobalScope] Ready (${circuit.graph.wireMap.length} wires).',
              );
            case CircuitFailure(:final error):
              debugPrint('[GlobalScope] Failed: $error');
          }
          widget.onGlobalStateChange?.call(context, state);
        },
        builder: (_, state) => switch (state) {
          CircuitBuilding() => const _StatusScreen(message: 'Starting app...'),
          CircuitReady(:final circuit) => _SessionGate(
            authStore: circuit.get<AuthStore>(),
            httpClient: circuit.get<AppHttpClient>(),
            openRepository: widget.openRepository,
            onSessionStateChange: widget.onSessionStateChange,
          ),
          final CircuitFailure failure => CircuitErrorView(failure),
        },
      ),
    );
  }
}

final class const _SessionGate({
  required final AuthStore authStore,
  required final AppHttpClient httpClient,
  required final TaskRepositoryOpener openRepository,
  required final CircuitStateListener? onSessionStateChange,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<UserSession?>(
      valueListenable: authStore.session,
      builder: (_, session, _) => switch (session) {
        null => const LoginScreen(),
        final activeSession => _SessionProviderHost(
          key: ValueKey(activeSession.userId),
          session: activeSession,
          httpClient: httpClient,
          openRepository: openRepository,
          onSessionStateChange: onSessionStateChange,
        ),
      },
    );
  }
}

final class const _SessionProviderHost({
  super.key,
  required final UserSession session,
  required final AppHttpClient httpClient,
  required final TaskRepositoryOpener openRepository,
  required final CircuitStateListener? onSessionStateChange,
}) extends StatefulWidget {
  @override
  State<_SessionProviderHost> createState() => _SessionProviderHostState();
}

final class _SessionProviderHostState extends State<_SessionProviderHost> {
  late List<CircuitWire> _sessionWires = _createWires();

  List<CircuitWire> _createWires() => buildSessionWires(
    session: widget.session,
    httpClient: widget.httpClient,
    openRepository: widget.openRepository,
  );

  @override
  void didUpdateWidget(covariant _SessionProviderHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.session.userId != oldWidget.session.userId ||
        !identical(widget.httpClient, oldWidget.httpClient) ||
        widget.openRepository != oldWidget.openRepository) {
      _sessionWires = _createWires();
    }
  }

  @override
  Widget build(BuildContext context) {
    return CircuitProvider(
      tag: AppScope.session,
      wires: _sessionWires,
      listener: (context, state) {
        switch (state) {
          case CircuitBuilding():
            debugPrint(
              '[SessionScope] Compiling workspace for ${widget.session.userId}...',
            );
          case CircuitReady(:final circuit):
            // Read from state rather than CircuitProvider.of(context).
            debugPrint(
              '[SessionScope] Ready for ${circuit.get<UserSession>().userId}.',
            );
          case CircuitFailure(:final error):
            debugPrint('[SessionScope] Failed: $error');
        }
        widget.onSessionStateChange?.call(context, state);
      },
      builder: (_, state) => switch (state) {
        CircuitBuilding() => _StatusScreen(
          message: 'Opening workspace for ${widget.session.displayName}...',
        ),
        CircuitReady() => const TasksScreen(),
        final CircuitFailure failure => CircuitErrorView(failure),
      },
    );
  }
}

final class const _StatusScreen({required final String message})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0D1117),
      child: Center(
        child: Directionality(
          textDirection: .ltr,
          child: Text(
            message,
            style: const TextStyle(color: Color(0xFF9BA7B4), fontSize: 15),
          ),
        ),
      ),
    );
  }
}
