import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter_session_app/services/task_repository.dart';

/// Action that adds a new task to the active user's [TaskRepository].
final class CreateTaskAction(final TaskRepository _repository)
    implements CircuitAction {
  /// Creates a task for [title], returning `null` when [title] is blank.
  TaskItem? call(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return null;
    return _repository.addTask(trimmed);
  }
}

/// Action that toggles the completion state of an existing task.
final class ToggleTaskAction(final TaskRepository _repository)
    implements CircuitAction {
  /// Toggles the task identified by [taskId].
  void call(String taskId) => _repository.toggleTask(taskId);
}
