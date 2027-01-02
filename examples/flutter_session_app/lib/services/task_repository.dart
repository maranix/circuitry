import 'package:flutter/foundation.dart';
import 'package:flutter_session_app/services/auth_store.dart';
import 'package:flutter_session_app/services/http_client.dart';

/// Immutable task record displayed in the user's workspace.
final class const TaskItem({
  required final String id,
  required final String title,
  final bool completed = false,
}) {
  /// Returns a copy of this task with [completed] toggled.
  TaskItem toggle() => TaskItem(id: id, title: title, completed: !completed);
}

/// Signature for opening a user-scoped [TaskRepository].
typedef TaskRepositoryOpener = Future<TaskRepository> Function(
  UserSession session,
  AppHttpClient httpClient,
);

/// User-scoped repository created when a session circuit compiles and
/// automatically closed when the user signs out.
final class TaskRepository({
  required final UserSession session,
  required final AppHttpClient httpClient,
  List<TaskItem> initialTasks = const [],
}) {
  final ValueNotifier<List<TaskItem>> _tasks = ValueNotifier<List<TaskItem>>(
    .unmodifiable(initialTasks),
  );
  int _nextId = initialTasks.length + 1;
  bool _disposed = false;

  /// Reactive task list bound by UI widgets via [ValueListenableBuilder].
  ValueListenable<List<TaskItem>> get tasks => _tasks;

  /// Whether [close] has been invoked during session teardown.
  bool get isDisposed => _disposed;

  /// Opens a repository for [session] and loads initial tasks via [httpClient].
  static Future<TaskRepository> open(
    UserSession session,
    AppHttpClient httpClient,
  ) async {
    final titles = await httpClient.fetchInitialTasks(
      userId: session.userId,
      bearerToken: session.token,
    );
    final items = [
      for (var i = 0; i < titles.length; i++)
        TaskItem(id: 'task_${i + 1}', title: titles[i]),
    ];
    return TaskRepository(
      session: session,
      httpClient: httpClient,
      initialTasks: items,
    );
  }

  /// Appends a new task with [title] and notifies listeners.
  TaskItem addTask(String title) {
    final item = TaskItem(id: 'task_${_nextId++}', title: title);
    _tasks.value = .unmodifiable([..._tasks.value, item]);
    return item;
  }

  /// Toggles completion state for the task matching [taskId].
  void toggleTask(String taskId) {
    _tasks.value = .unmodifiable([
      for (final task in _tasks.value)
        if (task.id == taskId) task.toggle() else task,
    ]);
  }

  /// Releases the task notifier when the session circuit disposes.
  void close() {
    if (_disposed) return;
    _disposed = true;
    _tasks.dispose();
  }
}
