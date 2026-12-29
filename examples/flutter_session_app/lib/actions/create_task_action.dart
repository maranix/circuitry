import 'package:circuitry/circuitry.dart';
import 'package:flutter_session_app/services/task_repository.dart';

/// Action that validates and creates a task inside the active session scope.
final class CreateTaskAction(final TaskRepository _repository)
    implements CircuitAction {
  Future<void> call(String title) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Task title cannot be empty.');
    }
    await _repository.addTask(trimmed);
  }
}
