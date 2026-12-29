import 'package:circuitry/circuitry.dart';

/// Registers Dart VM Service extensions for Circuitry (`ext.circuitry.*`) and enables
/// live telemetry event streaming to the DevTools extension.
///
/// Prefer calling [CircuitRegistry.instance.registerVmServiceExtensions] directly
/// from `package:circuitry/circuitry.dart` (or `package:circuitry_flutter/circuitry_flutter.dart`)
/// so `circuitry_devtools_extension` can stay in `dev_dependencies` without being imported
/// from `lib/`.
@Deprecated(
  'Use CircuitRegistry.instance.registerVmServiceExtensions() from '
  'package:circuitry/circuitry.dart instead to avoid importing a dev_dependency in lib/.',
)
void registerCircuitryDevToolsExtension() {
  CircuitRegistry.instance.registerVmServiceExtensions();
}

/// Deregisters and disables Circuitry DevTools VM service extensions and telemetry events.
///
/// Prefer calling [CircuitRegistry.instance.unregisterVmServiceExtensions] directly
/// from `package:circuitry/circuitry.dart` (or `package:circuitry_flutter/circuitry_flutter.dart`).
@Deprecated(
  'Use CircuitRegistry.instance.unregisterVmServiceExtensions() from '
  'package:circuitry/circuitry.dart instead to avoid importing a dev_dependency in lib/.',
)
void unregisterCircuitryDevToolsExtension() {
  CircuitRegistry.instance.unregisterVmServiceExtensions();
}

/// Static namespace providing registration utilities for Circuitry DevTools.
///
/// Prefer calling [CircuitRegistry.instance.registerVmServiceExtensions] and
/// [CircuitRegistry.instance.unregisterVmServiceExtensions] directly.
@Deprecated(
  'Use CircuitRegistry.instance.registerVmServiceExtensions() and '
  'CircuitRegistry.instance.unregisterVmServiceExtensions() from '
  'package:circuitry/circuitry.dart instead.',
)
abstract final class CircuitryDevTools {
  /// Registers Dart VM Service extensions for Circuitry and enables live inspection.
  static void register() =>
      CircuitRegistry.instance.registerVmServiceExtensions();

  /// Deregisters and disables Circuitry DevTools VM service extensions.
  static void unregister() =>
      CircuitRegistry.instance.unregisterVmServiceExtensions();
}
