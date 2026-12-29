/// Public registration and deregistration APIs for the Circuitry DevTools Extension.
///
/// Add `circuitry_devtools_extension` to your `dev_dependencies` so Dart and Flutter
/// DevTools discover the extension tab automatically via `extension/devtools/config.yaml`.
///
/// To enable VM Service extensions (`ext.circuitry.*`) without importing a `dev_dependency`
/// from `lib/`, call `CircuitRegistry.instance.registerVmServiceExtensions()` directly
/// from `package:circuitry/circuitry.dart` (or `package:circuitry_flutter/circuitry_flutter.dart`):
///
/// ```dart
/// import 'package:circuitry/circuitry.dart';
///
/// void main() {
///   assert(() {
///     CircuitRegistry.instance.registerVmServiceExtensions();
///     return true;
///   }());
///   // ...
/// }
/// ```
///
/// The exported [registerCircuitryDevToolsExtension], [unregisterCircuitryDevToolsExtension],
/// and [CircuitryDevTools] helpers are deprecated thin wrappers around `CircuitRegistry.instance`.
library;

export 'src/registration.dart';
