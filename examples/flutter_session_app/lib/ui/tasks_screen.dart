import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_session_app/actions/create_task_action.dart';
import 'package:flutter_session_app/actions/sign_in_action.dart';
import 'package:flutter_session_app/scopes/app_scope.dart';
import 'package:flutter_session_app/services/task_repository.dart';

/// Authenticated workspace screen reading session dependencies from the nearest
/// circuit and [SignOutAction] from the ancestor `AppScope.global` circuit.
///
/// Standalone widget tests can mount this screen directly beneath
/// `CircuitProvider.value` without running the sign-in flow or async startup.
final class const TasksScreen({super.key}) extends StatefulWidget {
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

final class _TasksScreenState extends State<TasksScreen> {
  final TextEditingController _taskController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _taskController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _handleAddTask(CreateTaskAction createTask) {
    final created = createTask(_taskController.text);
    if (created != null) {
      _taskController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0D1117),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const .all(24),
            child: CircuitBuilder<TaskRepository>(
              builder: (_, repository) => Column(
                crossAxisAlignment: .stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Text(
                              'Hello, ${repository.session.displayName}',
                              style: const TextStyle(
                                color: Color(0xFFE6EDF3),
                                fontSize: 22,
                                fontWeight: .bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Session: ${repository.session.userId}',
                              style: const TextStyle(
                                color: Color(0xFF9BA7B4),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      CircuitBuilder<SignOutAction>(
                        circuitTag: AppScope.global,
                        builder: (_, signOut) => GestureDetector(
                          key: const Key('sign_out_button'),
                          onTap: signOut.call,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: const Color(0xFF21262D),
                              borderRadius: const .all(.circular(8)),
                              border: Border.all(
                                color: const Color(0xFF30363D),
                              ),
                            ),
                            child: const Padding(
                              padding: .symmetric(horizontal: 14, vertical: 8),
                              child: Text(
                                'Sign Out',
                                style: TextStyle(
                                  color: Color(0xFFF87171),
                                  fontSize: 13,
                                  fontWeight: .w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  CircuitBuilder<CreateTaskAction>(
                    builder: (_, createTask) => Row(
                      children: [
                        Expanded(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: const Color(0xFF161B22),
                              borderRadius: const .all(.circular(8)),
                              border: Border.all(
                                color: const Color(0xFF30363D),
                              ),
                            ),
                            child: Padding(
                              padding: const .symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              child: EditableText(
                                key: const Key('task_input'),
                                controller: _taskController,
                                focusNode: _focusNode,
                                style: const TextStyle(
                                  color: Color(0xFFE6EDF3),
                                  fontSize: 14,
                                ),
                                cursorColor: const Color(0xFF58A6FF),
                                backgroundCursorColor: const Color(0xFF30363D),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        GestureDetector(
                          key: const Key('add_task_button'),
                          onTap: () => _handleAddTask(createTask),
                          child: const DecoratedBox(
                            decoration: BoxDecoration(
                              color: Color(0xFF1F6FEB),
                              borderRadius: .all(.circular(8)),
                            ),
                            child: Padding(
                              padding: .symmetric(horizontal: 16, vertical: 10),
                              child: Text(
                                'Add',
                                style: TextStyle(
                                  color: Color(0xFFFFFFFF),
                                  fontSize: 14,
                                  fontWeight: .w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Expanded(
                    child: CircuitBuilder<ToggleTaskAction>(
                      builder: (_, toggleTask) =>
                          ValueListenableBuilder<List<TaskItem>>(
                            valueListenable: repository.tasks,
                            builder: (_, tasks, _) {
                              if (tasks.isEmpty) {
                                return const Center(
                                  child: Text(
                                    'No tasks yet. Add one above.',
                                    style: TextStyle(
                                      color: Color(0xFF9BA7B4),
                                      fontSize: 14,
                                    ),
                                  ),
                                );
                              }
                              return ListView.separated(
                                itemCount: tasks.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (_, index) => _TaskRow(
                                  task: tasks[index],
                                  onToggle: () => toggleTask(tasks[index].id),
                                ),
                              );
                            },
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class const _TaskRow({
  required final TaskItem task,
  required final VoidCallback onToggle,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: Key('task_row_${task.id}'),
      onTap: onToggle,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFF161B22),
          borderRadius: const .all(.circular(8)),
          border: Border.all(color: const Color(0xFF30363D)),
        ),
        child: Padding(
          padding: const .symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Text(
                task.completed ? '[x]' : '[ ]',
                style: TextStyle(
                  color: task.completed
                      ? const Color(0xFF3FB950)
                      : const Color(0xFF9BA7B4),
                  fontSize: 13,
                  fontWeight: .bold,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  task.title,
                  style: TextStyle(
                    color: task.completed
                        ? const Color(0xFF9BA7B4)
                        : const Color(0xFFE6EDF3),
                    fontSize: 14,
                    decoration: task.completed ? .lineThrough : .none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
