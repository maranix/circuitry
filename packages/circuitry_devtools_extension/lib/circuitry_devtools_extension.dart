/// Documentation-only library entry point for the Circuitry DevTools Extension.
///
/// Add `circuitry_devtools_extension` to your `dev_dependencies` so Dart and Flutter
/// DevTools discover the extension tab automatically via `extension/devtools/config.yaml`.
/// Do not import this package from `lib/`.
///
/// To enable VM Service extensions (`ext.circuitry.*`), call
/// `CircuitRegistry.instance.registerVmServiceExtensions()` directly from
/// `package:circuitry/circuitry.dart` (or `package:circuitry_flutter/circuitry_flutter.dart`):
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
library;
