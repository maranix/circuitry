import 'package:circuitry/circuitry.dart';
import 'package:flutter_session_app/actions/create_task_action.dart';
import 'package:flutter_session_app/services/auth_store.dart';
import 'package:flutter_session_app/services/http_client.dart';
import 'package:flutter_session_app/services/task_repository.dart';

/// Builds the authenticated user-session DAG wires.
List<CircuitWire> buildSessionWires(UserSession session, AppHttpClient http) {
  return [
    Wire<UserSession>(() => session),
    Wire<AppHttpClient>(() => http),
    AsyncWire.takes<UserSession>().takes<AppHttpClient>().to(
      (deps) => SessionTaskRepository.open(deps.$1, deps.$2),
      onDispose: (repo) => repo.close(),
    ),
    TriggerWire.takes<TaskRepository>().to(CreateTaskAction.new),
  ];
}
