import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter_session_app/actions/create_task_action.dart';
import 'package:flutter_session_app/services/auth_store.dart';
import 'package:flutter_session_app/services/http_client.dart';
import 'package:flutter_session_app/services/task_repository.dart';

/// Builds the user-scoped dependency graph for `AppScope.session`.
///
/// [httpClient] is borrowed from `AppScope.global` without an `onDispose` hook
/// because the global scope owns its lifecycle and keeps it alive across
/// sign-out / sign-in cycles.
List<CircuitWire> buildSessionWires({
  required UserSession session,
  required AppHttpClient httpClient,
  TaskRepositoryOpener openRepository = TaskRepository.open,
}) => [
  Wire<UserSession>(() => session),
  Wire<AppHttpClient>(() => httpClient),
  AsyncWire.takes<UserSession>().takes<AppHttpClient>().to(
    (deps) => openRepository(deps.$1, deps.$2),
    onDispose: (repository) => repository.close(),
  ),
  TriggerWire.takes<TaskRepository>().to(CreateTaskAction.new),
  TriggerWire.takes<TaskRepository>().to(ToggleTaskAction.new),
];
