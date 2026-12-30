import 'package:circuitry/src/wire.dart';

/// Formats a [WireKey] into a human-readable string representation (e.g. `Type` or `Type#name`).
String formatWireKey(WireKey key) {
  final token = key.$2;
  return token == null ? key.$1.toString() : token.toString();
}

/// Whether assertions are enabled in the current runtime environment.
///
/// Evaluates to `true` exclusively in debug mode with assertions enabled (`dart --enable-asserts`).
/// In profile and release modes, assertions are disabled by the runtime/compiler and this getter
/// evaluates to `false`, allowing callers to tree-shake telemetry logic.
bool get isDebugMode {
  var debug = false;
  assert(debug = true);
  return debug;
}
