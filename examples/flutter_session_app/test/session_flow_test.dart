import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_session_app/actions/create_task_action.dart';
import 'package:flutter_session_app/actions/sign_in_action.dart';
import 'package:flutter_session_app/main.dart';
import 'package:flutter_session_app/scopes/app_scope.dart';
import 'package:flutter_session_app/services/auth_store.dart';
import 'package:flutter_session_app/services/http_client.dart';
import 'package:flutter_session_app/services/task_repository.dart';
import 'package:flutter_session_app/ui/tasks_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'sign in opens session scope, adds and toggles tasks, and sign out disposes session repository only',
    (tester) async {
      AppHttpClient? globalClient;
      AuthStore? authStore;
      TaskRepository? sessionRepo;

      await tester.pumpWidget(
        SessionApp(
          onGlobalStateChange: (_, state) {
            if (state case CircuitReady(:final circuit)) {
              globalClient = circuit.get<AppHttpClient>();
              authStore = circuit.get<AuthStore>();
            }
          },
          onSessionStateChange: (_, state) {
            if (state case CircuitReady(:final circuit)) {
              sessionRepo = circuit.get<TaskRepository>();
            }
          },
        ),
      );
      await tester.pump();

      expect(find.text('Session Workspace'), findsOneWidget);
      expect(globalClient, isNotNull);
      expect(sessionRepo, isNull);

      // Sign in via global TriggerWire.
      await tester.enterText(
        find.byKey(const Key('email_input')),
        'maya@example.com',
      );
      await tester.tap(find.byKey(const Key('sign_in_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      // Session circuit enters building skeleton while TaskRepository opens.
      expect(find.text('Opening workspace for Maya...'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();

      expect(find.text('Hello, Maya'), findsOneWidget);
      expect(sessionRepo, isNotNull);
      expect(sessionRepo!.isDisposed, isFalse);

      // Add a task via CreateTaskAction TriggerWire.
      await tester.enterText(
        find.byKey(const Key('task_input')),
        'Ship session scoping example',
      );
      await tester.tap(find.byKey(const Key('add_task_button')));
      await tester.pump();

      expect(find.text('Ship session scoping example'), findsOneWidget);

      // Toggle the newly added task via ToggleTaskAction.
      await tester.tap(find.byKey(const Key('task_row_task_3')));
      await tester.pump();
      expect(find.text('[x]'), findsOneWidget);

      // Sign out disposes TaskRepository while keeping AppHttpClient open.
      await tester.tap(find.byKey(const Key('sign_out_button')));
      await tester.pump();

      expect(find.text('Session Workspace'), findsOneWidget);
      expect(sessionRepo!.isDisposed, isTrue);
      expect(globalClient!.isClosed, isFalse);
      expect(authStore!.isDisposed, isFalse);

      // Unmounting the root disposes the global circuit resources.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(globalClient!.isClosed, isTrue);
      expect(authStore!.isDisposed, isTrue);
    },
  );

  testWidgets(
    'renders CircuitErrorView when session repository fails to open',
    (tester) async {
      await tester.pumpWidget(
        SessionApp(
          openRepository: (_, _) async => throw StateError('Backend offline'),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('sign_in_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();

      expect(find.byType(CircuitErrorView), findsOneWidget);
      expect(find.textContaining('Backend offline'), findsOneWidget);
    },
  );

  testWidgets('renders TasksScreen standalone with CircuitProvider.value', (
    tester,
  ) async {
    final authStore = AuthStore();
    final httpClient = AppHttpClient();
    const session = UserSession(
      userId: 'user_demo',
      displayName: 'Demo',
      token: 'tok_demo',
    );
    authStore.setSession(session);
    final repo = TaskRepository(
      session: session,
      httpClient: httpClient,
      initialTasks: const [TaskItem(id: 'task_1', title: 'Standalone check')],
    );

    final globalCircuit = await Circuit.build([
      Wire<AuthStore>(() => authStore),
      TriggerWire.takes<AuthStore>().to(SignOutAction.new),
    ]);
    final sessionCircuit = await Circuit.build([
      Wire<TaskRepository>(() => repo),
      TriggerWire.takes<TaskRepository>().to(CreateTaskAction.new),
      TriggerWire.takes<TaskRepository>().to(ToggleTaskAction.new),
    ]);

    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFF1F6FEB),
        pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (ctx, _, _) => builder(ctx),
        ),
        home: CircuitProvider.value(
          tag: AppScope.global,
          value: globalCircuit,
          child: CircuitProvider.value(
            tag: AppScope.session,
            value: sessionCircuit,
            child: const TasksScreen(),
          ),
        ),
      ),
    );

    expect(find.text('Hello, Demo'), findsOneWidget);
    expect(find.text('Standalone check'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sign_out_button')));
    await tester.pump();
    expect(authStore.currentSession, isNull);

    await sessionCircuit.dispose();
    await globalCircuit.dispose();
    repo.close();
    authStore.dispose();
    httpClient.close();
  });
}
