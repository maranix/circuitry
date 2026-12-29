import 'package:flutter/foundation.dart';
import 'package:flutter_session_app/services/auth_store.dart';
import 'package:flutter_session_app/services/http_client.dart';
import 'package:flutter_session_app/services/task_repository.dart';

/// Test double recording outgoing calls and disposal state for [AppHttpClient].
final class FakeHttpClient implements AppHttpClient {
  final List<(String path, Map<String, Object?> body)> calls = [];
  bool isClosed = false;

  @override
  Future<String> post(String path, Map<String, Object?> body) async {
    calls.add((path, body));
    return 'fake:$path';
  }

  @override
  Future<void> close() async {
    isClosed = true;
  }
}

/// Test double tracking created tasks and async teardown for [TaskRepository].
final class FakeTaskRepository(final UserSession session)
    implements TaskRepository {
  final ValueNotifier<List<TaskItem>> _tasks = ValueNotifier<List<TaskItem>>(
    const [],
  );
  final List<String> addedTitles = [];
  bool isClosed = false;
  bool closeCompleted = false;

  @override
  ValueListenable<List<TaskItem>> get tasks => _tasks;

  @override
  Future<void> addTask(String title) async {
    addedTitles.add(title);
    _tasks.value = [
      ..._tasks.value,
      TaskItem('fake_${addedTitles.length}', title),
    ];
  }

  @override
  Future<void> close() async {
    isClosed = true;
    await Future<void>.delayed(Duration.zero);
    closeCompleted = true;
    _tasks.dispose();
  }
}
