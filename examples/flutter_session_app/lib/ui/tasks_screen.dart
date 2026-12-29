import 'dart:async';

import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_session_app/actions/create_task_action.dart';
import 'package:flutter_session_app/scopes/app_scope.dart';
import 'package:flutter_session_app/services/auth_store.dart';
import 'package:flutter_session_app/services/task_repository.dart';

/// Session-scoped task screen reading [TaskRepository] via [CircuitBuilder].
final class const TasksScreen({super.key}) extends StatefulWidget {
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  final TextEditingController _taskController = TextEditingController();
  final FocusNode _taskFocusNode = FocusNode();

  @override
  void dispose() {
    _taskController.dispose();
    _taskFocusNode.dispose();
    super.dispose();
  }

  Future<void> _addTask() async {
    final text = _taskController.text;
    if (text.trim().isEmpty) return;
    final sessionCircuit = CircuitProvider.of(context, tag: AppScope.session);
    await sessionCircuit.get<CreateTaskAction>()(text);
    if (mounted) _taskController.clear();
  }

  void _signOut() {
    final globalCircuit = CircuitProvider.of(context, tag: AppScope.global);
    globalCircuit.get<AuthStore>().signOut();
  }

  @override
  Widget build(BuildContext context) {
    return CircuitBuilder<UserSession>(
      circuitTag: AppScope.session,
      builder: (context, session) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Tasks · ${session.email}',
                  style: const TextStyle(
                    fontSize: 18,
                    color: Color(0xFF000000),
                  ),
                ),
                GestureDetector(
                  key: const Key('sign_out_button'),
                  onTap: _signOut,
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Text(
                      'Sign out',
                      style: TextStyle(color: Color(0xFF3F51B5)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: EditableText(
                    key: const Key('task_input'),
                    controller: _taskController,
                    focusNode: _taskFocusNode,
                    style: const TextStyle(
                      fontSize: 16,
                      color: Color(0xFF000000),
                    ),
                    cursorColor: const Color(0xFF3F51B5),
                    backgroundCursorColor: const Color(0xFFCCCCCC),
                  ),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  key: const Key('add_task_button'),
                  onTap: () {
                    unawaited(_addTask());
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    color: const Color(0xFF3F51B5),
                    child: const Text(
                      'Add',
                      style: TextStyle(color: Color(0xFFFFFFFF)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: CircuitBuilder<TaskRepository>(
                circuitTag: AppScope.session,
                builder: (context, repo) =>
                    ValueListenableBuilder<List<TaskItem>>(
                      valueListenable: repo.tasks,
                      builder: (context, tasks, _) {
                        if (tasks.isEmpty) {
                          return const Center(
                            child: Text(
                              'No tasks yet.',
                              style: TextStyle(color: Color(0xFF666666)),
                            ),
                          );
                        }
                        return ListView.builder(
                          itemCount: tasks.length,
                          itemBuilder: (context, index) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(
                              tasks[index].title,
                              style: const TextStyle(color: Color(0xFF000000)),
                            ),
                          ),
                        );
                      },
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
