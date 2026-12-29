import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_session_app/main.dart';
import 'package:flutter_session_app/services/auth_store.dart';
import 'package:flutter_session_app/services/http_client.dart';
import 'package:flutter_session_app/services/task_repository.dart';
import 'package:flutter_session_app/ui/login_screen.dart';
import 'package:flutter_session_app/ui/tasks_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  testWidgets(
    'login -> add task -> sign out disposes session repo while keeping global client alive',
    (tester) async {
      final fakeHttp = FakeHttpClient();
      final authStore = AuthStore();
      final reposByUser = <String, FakeTaskRepository>{};
      final sessionDisposals = <Future<void>>[];

      await tester.pumpWidget(
        SessionApp(
          globalOverrides: () => [
            Wire<AppHttpClient>(() => fakeHttp, onDispose: (c) => c.close()),
            Wire<AuthStore>(() => authStore, onDispose: (s) => s.dispose()),
          ],
          sessionOverridesBuilder: (session, http) => [
            AsyncWire<TaskRepository>(
              () async => reposByUser.putIfAbsent(
                session.userId,
                () => FakeTaskRepository(session),
              ),
              onDispose: (repo) => repo.close(),
            ),
          ],
          onSessionDisposing: sessionDisposals.add,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);

      await tester.tap(find.byKey(const Key('sign_in_button')));
      await tester.pumpAndSettle();

      expect(find.byType(TasksScreen), findsOneWidget);
      final aliceRepo = reposByUser['alice@example.com']!;
      expect(aliceRepo.isClosed, isFalse);

      await tester.enterText(
        find.byKey(const Key('task_input')),
        'Ship examples',
      );
      await tester.tap(find.byKey(const Key('add_task_button')));
      await tester.pumpAndSettle();

      expect(find.text('Ship examples'), findsOneWidget);
      expect(aliceRepo.addedTitles, ['Ship examples']);

      await tester.tap(find.byKey(const Key('sign_out_button')));
      await tester.pumpAndSettle();
      await Future.wait(sessionDisposals);

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(aliceRepo.isClosed, isTrue);
      expect(aliceRepo.closeCompleted, isTrue);
      expect(fakeHttp.isClosed, isFalse);
      expect(fakeHttp.calls, hasLength(1));
      expect(fakeHttp.calls.single.$1, '/auth/sign-in');
    },
  );

  testWidgets(
    'switching directly from user A to user B disposes user A circuit and builds fresh user B circuit',
    (tester) async {
      final fakeHttp = FakeHttpClient();
      final authStore = AuthStore();
      final reposByUser = <String, FakeTaskRepository>{};
      final openOrder = <String>[];
      final sessionDisposals = <Future<void>>[];

      await tester.pumpWidget(
        SessionApp(
          globalOverrides: () => [
            Wire<AppHttpClient>(() => fakeHttp, onDispose: (c) => c.close()),
            Wire<AuthStore>(() => authStore, onDispose: (s) => s.dispose()),
          ],
          sessionOverridesBuilder: (session, http) => [
            AsyncWire<TaskRepository>(() async {
              openOrder.add(session.userId);
              return reposByUser[session.userId] = FakeTaskRepository(session);
            }, onDispose: (repo) => repo.close()),
          ],
          onSessionDisposing: sessionDisposals.add,
        ),
      );
      await tester.pumpAndSettle();

      // Sign in as User A
      authStore.signIn(const UserSession('user_a', 'a@example.com'));
      await tester.pumpAndSettle();

      final repoA = reposByUser['user_a']!;
      expect(find.text('Tasks · a@example.com'), findsOneWidget);
      expect(repoA.isClosed, isFalse);

      // Switch directly to User B without signing out first
      authStore.signIn(const UserSession('user_b', 'b@example.com'));
      await tester.pumpAndSettle();
      await Future.wait(sessionDisposals);

      final repoB = reposByUser['user_b']!;
      expect(find.text('Tasks · b@example.com'), findsOneWidget);
      expect(repoA.isClosed, isTrue);
      expect(repoA.closeCompleted, isTrue);
      expect(repoB.isClosed, isFalse);
      expect(identical(repoA, repoB), isFalse);
      expect(openOrder, ['user_a', 'user_b']);
      expect(fakeHttp.isClosed, isFalse);

      // Unmount tree and await user B's async teardown via onSessionDisposing.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await Future.wait(sessionDisposals);
      expect(repoB.isClosed, isTrue);
      expect(repoB.closeCompleted, isTrue);
      expect(fakeHttp.isClosed, isTrue);
    },
  );
}
