import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:circuitry/src/circuit.dart';
import 'package:circuitry/src/utils.dart';
import 'package:circuitry/src/wire.dart';

/// Lifecycle status of a [Circuit] instance tracked in [CircuitRegistry].
enum CircuitStatus {
  /// Async waves are still resolving during [Circuit.build].
  building,

  /// All async waves have resolved and the circuit is ready for use.
  ready,

  /// Async wave initialization failed during [Circuit.build].
  failed,

  /// The circuit has been disposed.
  disposed,
}

/// An immutable descriptor summarizing an active [Circuit] instance tracked in [CircuitRegistry].
final class const CircuitDescriptor({
  /// Unique monotonic identifier assigned to this circuit (e.g. `circuit_0`).
  required final String id,

  /// Optional debug tag or scope label.
  final String? debugTag,

  /// Total number of wires registered in this circuit's graph.
  required final int wireCount,

  /// Number of wires that have been instantiated.
  required final int initializedWireCount,

  /// The maximum topological wave depth of the circuit.
  required final int maxLevel,

  /// Whether this circuit has been disposed.
  required final bool isDisposed,

  /// Current lifecycle status of this circuit.
  final CircuitStatus status = .ready,
}) {
  /// Converts this descriptor into a JSON-serializable map.
  Map<String, Object?> toJson() => {
    'id': id,
    'debugTag': ?debugTag,
    'wireCount': wireCount,
    'initializedWireCount': initializedWireCount,
    'maxLevel': maxLevel,
    'isDisposed': isDisposed,
    'status': status.name,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CircuitDescriptor &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          debugTag == other.debugTag &&
          wireCount == other.wireCount &&
          initializedWireCount == other.initializedWireCount &&
          maxLevel == other.maxLevel &&
          isDisposed == other.isDisposed &&
          status == other.status;

  @override
  int get hashCode => Object.hash(
    id,
    debugTag,
    wireCount,
    initializedWireCount,
    maxLevel,
    isDisposed,
    status,
  );
}

final class _CircuitEntry(
  final Circuit circuit, {
  var String? debugTag,
  var CircuitStatus status = .building,
});

/// Ambient runtime registry tracking active [Circuit] instances exclusively in debug mode.
///
/// Automatically tracks circuits created via [Circuit.build] and disposed via [Circuit.dispose]
/// when assertions are enabled (`isDebugMode`).
///
/// **Profile and Release Modes:**
/// In profile and release modes (when assertions are disabled), [CircuitRegistry], its properties,
/// and all lifecycle methods are complete no-ops with zero memory or execution overhead:
/// * [descriptors] returns an empty unmodifiable list.
/// * [isEnabled] evaluates to `false`.
/// * [getCircuit], [getId], and [getDebugTag] return `null`.
/// * [register] and [unregister] perform no tracking and return an empty string or `null`.
/// * [setDebugTag], [clear], and all `on*` lifecycle callbacks immediately return without operation.
/// * Dart VM Service extensions (`ext.circuitry.*`) are never registered with `dart:developer`.
final class CircuitRegistry._() {
  /// The global singleton registry instance.
  static final CircuitRegistry instance = CircuitRegistry._();

  static const _getCircuitsExtension = 'ext.circuitry.getCircuits';
  static const _getCircuitGraphExtension = 'ext.circuitry.getCircuitGraph';
  static const _forceResolveWireExtension = 'ext.circuitry.forceResolveWire';

  final Map<String, _CircuitEntry> _entries = {};
  final Map<Circuit, String> _circuitIds = {};
  final Set<String> _registeredExtensions = {};
  int _counter = 0;
  bool _enabled = false;

  /// Whether the DevTools VM service extensions and telemetry events are currently active.
  ///
  /// Always returns `false` in profile and release modes or when not explicitly enabled.
  bool get isEnabled => _enabled;

  /// Whether the DevTools VM service extensions and telemetry events are currently active.
  ///
  /// Always returns `false` in profile and release modes or when not explicitly enabled.
  @Deprecated('Use isEnabled instead.')
  bool get areExtensionsRegistered => _enabled;

  /// Returns descriptors for all currently registered active circuits.
  ///
  /// Always returns an empty list in profile and release modes.
  List<CircuitDescriptor> get descriptors => !isDebugMode
      ? const <CircuitDescriptor>[]
      : _entries.entries
            .map((mapEntry) {
              final entry = mapEntry.value;
              final circuit = entry.circuit;
              return CircuitDescriptor(
                id: mapEntry.key,
                debugTag: entry.debugTag,
                wireCount: circuit.graph.wireMap.length,
                initializedWireCount: circuit.graph.wireMap.keys
                    .where(circuit.isKeyInitialized)
                    .length,
                maxLevel: circuit.graph.maxLevel,
                isDisposed: circuit.isDisposed,
                status: entry.status,
              );
            })
            .toList(growable: false);

  /// Retrieves an active circuit by its unique [id].
  ///
  /// Always returns `null` in profile and release modes.
  Circuit? getCircuit(String id) => isDebugMode ? _entries[id]?.circuit : null;

  /// Retrieves the unique identifier for an active [circuit].
  ///
  /// Always returns `null` in profile and release modes.
  String? getId(Circuit circuit) => isDebugMode ? _circuitIds[circuit] : null;

  /// Retrieves the debug tag for a given circuit [id].
  ///
  /// Always returns `null` in profile and release modes.
  String? getDebugTag(String id) => isDebugMode ? _entries[id]?.debugTag : null;

  /// Sets or updates the [debugTag] for an active [circuit].
  ///
  /// A complete no-op in profile and release modes.
  void setDebugTag(Circuit circuit, String? debugTag) {
    if (!isDebugMode) return;
    final id = _circuitIds[circuit];
    if (id != null) {
      _entries[id]?.debugTag = debugTag;
    }
  }

  /// Internal lifecycle hook that registers [circuit] with an optional [debugTag].
  ///
  /// Kept public only for package/test access because `circuitry` has zero
  /// `package:meta` dependency. If [circuit] is already registered, updates its
  /// stored debug tag to [debugTag] (including clearing it when `null`).
  ///
  /// Returns the assigned unique circuit ID (e.g. `circuit_0`).
  ///
  /// A complete no-op in profile and release modes, returning an empty string.
  String register(Circuit circuit, {String? debugTag}) {
    if (!isDebugMode) return '';

    final existingId = _circuitIds[circuit];
    if (existingId != null) {
      _entries[existingId]?.debugTag = debugTag;
      return existingId;
    }

    final id = 'circuit_${_counter++}';
    _entries[id] = _CircuitEntry(
      circuit,
      debugTag: debugTag,
      status: .building,
    );
    _circuitIds[circuit] = id;
    return id;
  }

  /// Internal lifecycle hook that unregisters [circuit] from the registry.
  ///
  /// Kept public only for package/test access because `circuitry` has zero
  /// `package:meta` dependency.
  ///
  /// A complete no-op in profile and release modes, returning `null`.
  String? unregister(Circuit circuit) => _removeEntry(circuit)?.$1;

  (String, _CircuitEntry?)? _removeEntry(Circuit circuit) {
    if (!isDebugMode) return null;
    final id = _circuitIds.remove(circuit);
    if (id == null) return null;
    return (id, _entries.remove(id));
  }

  /// Internal lifecycle hook that clears all registered circuits, resets the ID
  /// counter, and disables active extension responses (useful for unit tests).
  ///
  /// Kept public only for package/test access because `circuitry` has zero
  /// `package:meta` dependency. Tracked VM isolate extension registrations are
  /// retained because `dart:developer` has no `unregisterExtension` API.
  ///
  /// A complete no-op in profile and release modes.
  void clear() {
    if (!isDebugMode) return;
    _entries.clear();
    _circuitIds.clear();
    _counter = 0;
    _enabled = false;
  }

  /// Internal lifecycle hook called by [Circuit.build] to register a building
  /// container and emit a lifecycle event.
  ///
  /// Kept public only for package/test access because `circuitry` has zero
  /// `package:meta` dependency.
  ///
  /// A complete no-op in profile and release modes. Event emission is skipped
  /// when DevTools extensions are not enabled.
  void onCircuitBuilding(Circuit circuit, {String? debugTag}) {
    if (!isDebugMode) return;
    final id = register(circuit, debugTag: debugTag);
    final entry = _entries[id]!;
    entry.status = .building;
    if (!_enabled) return;
    developer.postEvent('Circuitry', {
      'type': 'circuit_building',
      'circuitId': id,
      'debugTag': ?entry.debugTag,
    });
  }

  /// Internal lifecycle hook called by [Circuit.build] when all async waves have
  /// resolved successfully.
  ///
  /// Kept public only for package/test access because `circuitry` has zero
  /// `package:meta` dependency. The [debugTag] parameter is retained for
  /// signature compatibility; emitted events use the entry's current tag.
  ///
  /// A complete no-op in profile and release modes. Event emission is skipped
  /// when DevTools extensions are not enabled.
  void onCircuitReady(Circuit circuit, {String? debugTag}) {
    if (!isDebugMode) return;
    final id = _circuitIds[circuit];
    if (id == null) return;
    final entry = _entries[id]!;
    entry.status = .ready;
    if (!_enabled) return;
    developer.postEvent('Circuitry', {
      'type': 'circuit_ready',
      'circuitId': id,
      'debugTag': ?entry.debugTag,
    });
  }

  /// Internal lifecycle hook called by [Circuit.build] when async wave
  /// compilation fails.
  ///
  /// Kept public only for package/test access because `circuitry` has zero
  /// `package:meta` dependency. The [debugTag] parameter is retained for
  /// signature compatibility; emitted events use the entry's current tag.
  ///
  /// A complete no-op in profile and release modes. Event emission is skipped
  /// when DevTools extensions are not enabled.
  void onCircuitFailed(Circuit circuit, Object error, {String? debugTag}) {
    if (!isDebugMode) return;
    final id = _circuitIds[circuit];
    if (id == null) return;
    final entry = _entries[id]!;
    entry.status = .failed;
    if (!_enabled) return;
    developer.postEvent('Circuitry', {
      'type': 'circuit_failed',
      'circuitId': id,
      'debugTag': ?entry.debugTag,
      'error': error.toString(),
    });
  }

  /// Internal lifecycle hook called when a wire resolves to an instance.
  ///
  /// Kept public only for package/test access because `circuitry` has zero
  /// `package:meta` dependency.
  ///
  /// A complete no-op in profile and release modes or when DevTools extension is not enabled.
  void onWireResolved(Circuit circuit, WireKey key, {required bool isAsync}) {
    if (!isDebugMode || !_enabled) return;
    final id = _circuitIds[circuit];
    if (id != null) {
      developer.postEvent('Circuitry', {
        'type': 'wire_resolved',
        'circuitId': id,
        'key': formatWireKey(key),
        'isAsync': isAsync,
      });
    }
  }

  /// Internal lifecycle hook called when a circuit is disposed.
  ///
  /// Kept public only for package/test access because `circuitry` has zero
  /// `package:meta` dependency.
  ///
  /// A complete no-op in profile and release modes. Event emission is skipped
  /// when DevTools extensions are not enabled.
  void onCircuitDisposed(Circuit circuit) {
    if (!isDebugMode) return;
    final removed = _removeEntry(circuit);
    if (removed != null && _enabled) {
      final (id, entry) = removed;
      developer.postEvent('Circuitry', {
        'type': 'circuit_disposed',
        'circuitId': id,
        'debugTag': ?entry?.debugTag,
      });
    }
  }

  /// Registers Dart VM Service extensions for Circuitry (`ext.circuitry.*`) and enables telemetry.
  ///
  /// Each extension is registered once per VM isolate; if an extension is already
  /// registered (raising [ArgumentError]), it is marked registered. Unexpected
  /// errors propagate without enabling telemetry.
  ///
  /// A complete no-op in profile and release modes.
  void registerVmServiceExtensions() {
    if (!isDebugMode) return;

    final extensions = <(String, developer.ServiceExtensionHandler)>[
      (_getCircuitsExtension, handleGetCircuits),
      (_getCircuitGraphExtension, handleGetCircuitGraph),
      (_forceResolveWireExtension, handleForceResolveWire),
    ];

    for (final (name, handler) in extensions) {
      if (_registeredExtensions.contains(name)) continue;
      try {
        developer.registerExtension(name, handler);
        _registeredExtensions.add(name);
      } on ArgumentError {
        // Already registered in this VM isolate; dart:developer has no
        // unregisterExtension API, so mark it registered and continue.
        _registeredExtensions.add(name);
      }
    }

    _enabled = true;
  }

  /// Disables active Circuitry DevTools VM service extension responses and telemetry events.
  ///
  /// Because `dart:developer` has no `unregisterExtension` API, the handlers remain
  /// registered in the VM isolate and return error responses while disabled.
  ///
  /// A complete no-op in profile and release modes.
  void unregisterVmServiceExtensions() {
    if (!isDebugMode) return;
    _enabled = false;
  }

  developer.ServiceExtensionResponse? _disabledError() =>
      !isDebugMode || !_enabled
      ? developer.ServiceExtensionResponse.error(
          developer.ServiceExtensionResponse.extensionError,
          'Circuitry DevTools extension is not registered or has been deregistered.',
        )
      : null;

  /// Handles VM service invocations for `ext.circuitry.getCircuits`.
  ///
  /// In profile and release modes or when disabled, returns an error response.
  Future<developer.ServiceExtensionResponse> handleGetCircuits(
    String method,
    Map<String, String> parameters,
  ) async {
    final disabled = _disabledError();
    if (disabled != null) return disabled;
    final circuitList = descriptors.map((d) => d.toJson()).toList();
    final json = jsonEncode({'circuits': circuitList});
    return developer.ServiceExtensionResponse.result(json);
  }

  (_CircuitEntry? entry, String? id, developer.ServiceExtensionResponse? error)
  _lookupCircuitForExtension(Map<String, String> parameters) {
    final disabled = _disabledError();
    if (disabled != null) return (null, null, disabled);

    final id = parameters['id'] ?? parameters['circuitId'];
    if (id == null || id.isEmpty) {
      return (
        null,
        null,
        developer.ServiceExtensionResponse.error(
          developer.ServiceExtensionResponse.invalidParams,
          'Missing required parameter "id" or "circuitId".',
        ),
      );
    }
    final entry = _entries[id];
    if (entry == null) {
      return (
        null,
        id,
        developer.ServiceExtensionResponse.error(
          developer.ServiceExtensionResponse.extensionError,
          'Circuit with id "$id" not found in registry.',
        ),
      );
    }
    return (entry, id, null);
  }

  /// Handles VM service invocations for `ext.circuitry.getCircuitGraph`.
  ///
  /// In profile and release modes or when disabled, returns an error response.
  Future<developer.ServiceExtensionResponse> handleGetCircuitGraph(
    String method,
    Map<String, String> parameters,
  ) async {
    final (entry, id, error) = _lookupCircuitForExtension(parameters);
    if (error != null) return error;

    final circuit = entry!.circuit;
    final data = <String, Object?>{
      'id': id!,
      'debugTag': ?entry.debugTag,
      'isDisposed': circuit.isDisposed,
      'wireCount': circuit.graph.wireMap.length,
      ...circuit.inspect().toJson(),
    };

    return developer.ServiceExtensionResponse.result(jsonEncode(data));
  }

  /// Handles VM service invocations for `ext.circuitry.forceResolveWire`.
  ///
  /// In profile and release modes or when disabled, returns an error response.
  Future<developer.ServiceExtensionResponse> handleForceResolveWire(
    String method,
    Map<String, String> parameters,
  ) async {
    final (entry, id, error) = _lookupCircuitForExtension(parameters);
    if (error != null) return error;

    final keyString = parameters['key'] ?? parameters['wireKey'];
    if (keyString == null || keyString.isEmpty) {
      return developer.ServiceExtensionResponse.error(
        developer.ServiceExtensionResponse.invalidParams,
        'Missing required parameter "key" or "wireKey".',
      );
    }

    final circuit = entry!.circuit;
    if (circuit.isDisposed) {
      return developer.ServiceExtensionResponse.error(
        developer.ServiceExtensionResponse.extensionError,
        'Circuit with id "$id" has been disposed.',
      );
    }

    if (entry.status != .ready) {
      return developer.ServiceExtensionResponse.error(
        developer.ServiceExtensionResponse.extensionError,
        'Circuit with id "$id" is not ready (status: ${entry.status.name}).',
      );
    }

    final matches = circuit.graph.wireMap.keys
        .where((k) => formatWireKey(k) == keyString)
        .toList();

    final WireKey targetKey;
    switch (matches) {
      case []:
        return developer.ServiceExtensionResponse.error(
          developer.ServiceExtensionResponse.extensionError,
          'Wire with key "$keyString" not found in circuit "$id".',
        );
      case [final single]:
        targetKey = single;
      default:
        return developer.ServiceExtensionResponse.error(
          developer.ServiceExtensionResponse.extensionError,
          'Wire key "$keyString" is ambiguous in circuit "$id" (${matches.length} matches).',
        );
    }

    try {
      circuit.resolveWireKey(targetKey);
      return developer.ServiceExtensionResponse.result(
        jsonEncode({
          'success': true,
          'key': formatWireKey(targetKey),
          'initialized': circuit.isKeyInitialized(targetKey),
        }),
      );
    } catch (err) {
      return developer.ServiceExtensionResponse.error(
        developer.ServiceExtensionResponse.extensionError,
        'Failed to resolve wire "$keyString": $err',
      );
    }
  }
}
