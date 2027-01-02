import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter_session_app/actions/sign_in_action.dart';
import 'package:flutter_session_app/services/auth_store.dart';
import 'package:flutter_session_app/services/http_client.dart';

/// Builds the lightweight root dependency graph for `AppScope.global`.
///
/// Cache the returned list inside a `State` object so widget rebuilds never
/// allocate fresh wire instances or trigger unnecessary recompilation.
List<CircuitWire> buildGlobalWires() => [
  Wire<AppHttpClient>(AppHttpClient.new, onDispose: (client) => client.close()),
  Wire<AuthStore>(AuthStore.new, onDispose: (store) => store.dispose()),
  TriggerWire.takes<AuthStore>().takes<AppHttpClient>().to(
    (deps) => SignInAction(deps.$1, deps.$2),
  ),
  TriggerWire.takes<AuthStore>().to(SignOutAction.new),
];
