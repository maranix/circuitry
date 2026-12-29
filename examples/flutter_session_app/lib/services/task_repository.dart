import 'package:flutter/foundation.dart';
import 'package:flutter_session_app/services/auth_store.dart';
import 'package:flutter_session_app/services/http_client.dart';

/// Immutable task entry scoped to an authenticated user session.
final class const TaskItem(final String id, final String title);

/// Session-scoped repository contract for managing user tasks.
abstract interface class TaskRepository {
  ValueListenable<List<TaskItem>> get tasks;
  Future<void> addTask(String title);
  Future<void> close();
}

/// Default in-memory [TaskRepository] initialized asynchronously per session.
final class SessionTaskRepository(
  final UserSession session,
  final AppHttpClient http,
) implements TaskRepository {
  final ValueNotifier<List<TaskItem>> _tasks = ValueNotifier<List<TaskItem>>(
    const [],
  );
  int _nextId = 1;
  bool isClosed = false;

  static Future<TaskRepository> open(
    UserSession session,
    AppHttpClient http,
  ) async {
    return SessionTaskRepository(session, http);
  }

  @override
  ValueListenable<List<TaskItem>> get tasks => _tasks;

  @override
  Future<void> addTask(String title) async {
    if (isClosed) {
      throw StateError('SessionTaskRepository has already been closed.');
    }
    await http.post('/users/${session.userId}/tasks', {'title': title});
    final task = TaskItem('task_${_nextId++}', title);
    _tasks.value = List<TaskItem>.unmodifiable([..._tasks.value, task]);
  }

  @override
  Future<void> close() async {
    if (isClosed) return;
    isClosed = true;
    _tasks.dispose();
  }
}
