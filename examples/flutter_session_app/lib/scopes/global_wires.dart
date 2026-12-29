import 'package:circuitry/circuitry.dart';
import 'package:flutter_session_app/actions/sign_in_action.dart';
import 'package:flutter_session_app/services/auth_store.dart';
import 'package:flutter_session_app/services/http_client.dart';

/// Builds the global app-lifetime DAG wires.
List<CircuitWire> buildGlobalWires() {
  return [
    Wire<AppHttpClient>(
      StubHttpClient.new,
      onDispose: (client) => client.close(),
    ),
    Wire<AuthStore>(AuthStore.new, onDispose: (store) => store.dispose()),
    TriggerWire.takes<AuthStore>().takes<AppHttpClient>().to(
      (deps) => SignInAction(deps.$1, deps.$2),
    ),
  ];
}
