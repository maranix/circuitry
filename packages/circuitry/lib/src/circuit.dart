import 'dart:async';

import 'package:circuitry/src/exceptions.dart';
import 'package:circuitry/src/graph.dart';
import 'package:circuitry/src/introspection.dart';
import 'package:circuitry/src/registry.dart';
import 'package:circuitry/src/utils.dart';
import 'package:circuitry/src/wire.dart';

/// A dependency injection container managing lazy synchronous singletons
/// and asynchronously resolved dependencies backed by a Directed Acyclic Graph (DAG).
final class Circuit._(final CircuitGraph _graph, [final Circuit? _parent]) {
  final Map<WireKey, Object?> _instances = {};
  final Map<Type, Object?> _untaggedInstances = {};
  final Set<WireKey> _creating = {};
  final Set<Circuit> _children = {};
  final List<WireDisposalError> _lateDisposalErrors = [];
  bool _isDisposed = false;
  Future<void>? _disposeFuture;

  /// The compiled [CircuitGraph] backing this container.
  CircuitGraph get graph => _graph;

  /// The parent scope of this circuit, or `null` if this is a root circuit.
  Circuit? get parent => _parent;

  /// Returns an on-demand [CircuitIntrospection] snapshot inspecting this circuit.
  CircuitIntrospection inspect() => CircuitIntrospection.of(this);

  /// Whether this circuit has been shut down via [dispose].
  bool get isDisposed => _isDisposed;

  /// Whether the wire for [key] has been instantiated in this circuit or an ancestor scope.
  bool isKeyInitialized(WireKey key) =>
      !_isDisposed &&
      (_instances.containsKey(key) ||
          (_parent?.isKeyInitialized(key) ?? false));

  /// Whether the untagged wire of type [T] has been instantiated.
  bool isInitialized<T>() => isKeyInitialized((T, null));

  /// Whether the tagged wire of type [T] with [tag] has been instantiated.
  bool isInitializedTagged<T, K extends Enum>(K tag) =>
      isKeyInitialized((T, tag));

  /// Builds a [Circuit] from the provided [wires].
  ///
  /// Optionally accepts a [debugTag] string to label the container in DevTools
  /// and the ambient [CircuitRegistry]. In profile and release modes (when assertions
  /// are disabled), [debugTag] is a complete no-op and is stripped by the compiler.
  ///
  /// Validates the dependency graph for:
  /// - Duplicate keys -> throws [DuplicateWireException]
  /// - Missing dependencies -> throws [MissingWireException]
  /// - Circular dependencies -> throws [CircularDependencyException]
  ///
  /// Once validated, all [AsyncWire]s are resolved in parallel topological waves
  /// using [Future.wait] with fail-fast error handling. Any build failure throws
  /// [CircuitBuildException] containing the failing key, wave level, original cause,
  /// stack trace, and any disposal errors encountered during rollback.
  static Future<Circuit> build(List<CircuitWire> wires, {String? debugTag}) {
    final graph = CircuitGraph(wires)..compile();
    return _buildCompiled(graph, debugTag: debugTag);
  }

  /// Creates a child scope inheriting all wires from this circuit and its ancestors.
  ///
  /// Dependencies declared in [wires] are validated against `local ∪ ancestor` keys.
  /// Declaring a wire whose key already exists in an ancestor scope throws
  /// [DuplicateWireException] (no silent shadowing).
  ///
  /// Disposing the returned child scope disposes **only** instances owned by the child.
  /// Attempting to dispose this parent while the child is still active throws [StateError].
  Future<Circuit> scope(List<CircuitWire> wires, {String? debugTag}) {
    _checkNotDisposed();
    final graph = CircuitGraph(wires, parentKeys: _allKeys())..compile();
    return _buildCompiled(graph, parent: this, debugTag: debugTag);
  }

  static Future<Circuit> _buildCompiled(
    CircuitGraph graph, {
    Circuit? parent,
    String? debugTag,
  }) async {
    final circuit = Circuit._(graph, parent);
    parent?._children.add(circuit);

    if (isDebugMode) {
      CircuitRegistry.instance.onCircuitBuilding(circuit, debugTag: debugTag);
    }

    try {
      await circuit._resolveAsyncWaves();
      if (isDebugMode) {
        CircuitRegistry.instance.onCircuitReady(circuit, debugTag: debugTag);
      }
      return circuit;
    } catch (error, stackTrace) {
      // Emit the failure while the circuit is still registered; disposal below
      // unregisters it, which would otherwise suppress this event.
      final failure = error is _WireBuildFailure
          ? error
          : _WireBuildFailure(
              key: (Circuit, null),
              waveLevel: 0,
              error: error,
              stackTrace: stackTrace,
            );
      if (isDebugMode) {
        CircuitRegistry.instance.onCircuitFailed(
          circuit,
          failure.error,
          debugTag: debugTag,
        );
      }

      final rollbackErrors = <WireDisposalError>[];
      try {
        await circuit.dispose();
      } on DisposalException catch (disposalError) {
        rollbackErrors.addAll(disposalError.entries);
      }
      rollbackErrors.addAll(circuit._lateDisposalErrors);
      circuit._lateDisposalErrors.clear();

      throw CircuitBuildException(
        'Failed to build wire ${formatWireKey(failure.key)} at wave ${failure.waveLevel}: ${failure.error}'
        '${rollbackErrors.isEmpty ? '' : ' (${rollbackErrors.length} rollback disposal error(s))'}',
        failingKey: failure.key,
        waveLevel: failure.waveLevel,
        dependencyPath: failure.dependencyPath,
        cause: failure.error,
        causeStackTrace: failure.stackTrace,
        rollbackErrors: .unmodifiable(rollbackErrors),
      );
    }
  }

  /// Synchronously retrieves the untagged dependency instance of type [T].
  ///
  /// Throws [DisposedCircuitException] if this circuit has been disposed.
  /// Throws [WireNotFoundException] if no wire is registered for [T].
  T get<T>() {
    _checkNotDisposed();
    final cached = _untaggedInstances[T];
    if (cached != null) return cached as T;
    if (_untaggedInstances.containsKey(T)) return cached as T;
    return _getByKey((T, null)) as T;
  }

  /// Synchronously retrieves the tagged dependency instance of type [T] with [tag].
  ///
  /// Throws [DisposedCircuitException] if this circuit has been disposed.
  /// Throws [WireNotFoundException] if no wire is registered for [T] with [tag].
  T getTagged<T, K extends Enum>(K tag) => _getByKey((T, tag)) as T;

  /// Synchronously resolves and returns the dependency instance registered for [key].
  ///
  /// Instantiates lazy synchronous singletons on-demand if not already created.
  /// Throws [DisposedCircuitException] if this circuit has been disposed.
  /// Throws [WireNotFoundException] if no wire is registered for [key].
  Object? resolveWireKey(WireKey key) => _getByKey(key);

  Object? _getByKey(WireKey key) {
    _checkNotDisposed();

    final cached = _instances[key];
    if (cached != null) return cached;
    if (_instances.containsKey(key)) return cached;

    final wire = _graph.wireMap[key];
    if (wire == null) {
      final parent = _parent;
      if (parent != null && parent._containsKey(key)) {
        return parent._getByKey(key);
      }
      throw WireNotFoundException(
        'Wire for key ${formatWireKey(key)} not found in circuit.',
        key: key,
      );
    }

    switch (wire) {
      case Wire<Object?>():
        return _resolveSyncWire(key, wire.connect);
      case TriggerWire<CircuitAction>():
        return _resolveSyncWire(key, wire.connect);
      case AsyncWire<Object?>():
        throw StateError(
          'Async wire ${formatWireKey(key)} was not resolved during circuit build.',
        );
    }
  }

  void _cacheInstance(WireKey key, Object? instance) {
    _instances[key] = instance;
    if (key.$2 == null) {
      _untaggedInstances[key.$1] = instance;
    }
  }

  Object? _resolveSyncWire(WireKey key, Object? Function(Circuit) connect) {
    if (_creating.contains(key)) {
      throw CircularDependencyException(
        'Circular dependency detected while creating ${formatWireKey(key)}.',
        cycle: [..._creating, key],
      );
    }

    _creating.add(key);
    try {
      final instance = connect(this);
      _cacheInstance(key, instance);
      if (isDebugMode) {
        CircuitRegistry.instance.onWireResolved(this, key, isAsync: false);
      }
      return instance;
    } finally {
      _creating.remove(key);
    }
  }

  /// Resolves all [AsyncWire]s in parallel topological waves.
  ///
  /// Fails fast upon the first error in any wave using [Future.wait] with `eagerError: true`.
  /// Cleanup of already-initialized instances is performed by [Circuit.build], which
  /// disposes this circuit before rethrowing the failure.
  Future<void> _resolveAsyncWaves() async {
    for (var level = 0; level <= _graph.maxLevel; level++) {
      final asyncWires = _graph.asyncWiresAtLevel(level);
      if (asyncWires.isEmpty) continue;

      await Future.wait(
        asyncWires.map((wire) async {
          final Object? instance;
          try {
            instance = await wire.connect(this);
          } catch (error, stackTrace) {
            throw _WireBuildFailure(
              key: wire.key,
              waveLevel: level,
              dependencyPath: _buildDependencyPath(wire.key),
              error: error,
              stackTrace: stackTrace,
            );
          }
          if (_isDisposed) {
            try {
              await wire.disposeInstance(instance);
            } catch (error, stackTrace) {
              _lateDisposalErrors.add(
                WireDisposalError(
                  key: wire.key,
                  waveLevel: level,
                  error: error,
                  stackTrace: stackTrace,
                ),
              );
            }
          } else {
            _cacheInstance(wire.key, instance);
            if (isDebugMode) {
              CircuitRegistry.instance.onWireResolved(
                this,
                wire.key,
                isAsync: true,
              );
            }
          }
        }),
        eagerError: true,
      );
    }
  }

  List<WireKey> _buildDependencyPath(WireKey key) {
    final wire = _graph.wireMap[key];
    if (wire == null || wire.dependencies.isEmpty) return const [];
    return .unmodifiable([...wire.dependencies, key]);
  }

  /// Disposes this circuit in idempotent reverse topological waves (leaves -> roots),
  /// awaiting [onDispose] callbacks in parallel waves.
  ///
  /// Throws [StateError] if any child scopes created via [scope] are still active.
  /// Aggregates all disposal failures into a [DisposalException] with exact [WireKey]
  /// and wave attribution.
  /// Repeated calls after completion are safe no-ops.
  Future<void> dispose() async {
    if (_disposeFuture != null) {
      try {
        await _disposeFuture;
      } catch (_) {
        // If already disposed, subsequent calls are safe no-ops.
      }
      return;
    }
    if (_children.isNotEmpty) {
      throw StateError(
        'Cannot dispose Circuit while ${_children.length} child scope(s) are still active. '
        'Dispose all child scopes before disposing their parent.',
      );
    }
    return _disposeFuture = _performDispose();
  }

  Future<void> _performDispose() async {
    _isDisposed = true;
    _parent?._children.remove(this);
    if (isDebugMode) {
      CircuitRegistry.instance.onCircuitDisposed(this);
    }

    final entries = <WireDisposalError>[];

    try {
      for (var level = _graph.maxLevel; level >= 0; level--) {
        final wiresAtLevel = _graph
            .wiresAtLevel(level)
            .where((w) => _instances.containsKey(w.key))
            .toList();

        if (wiresAtLevel.isEmpty) continue;

        await Future.wait(
          wiresAtLevel.map((wire) async {
            try {
              final instance = _instances[wire.key];
              await wire.disposeInstance(instance);
            } catch (error, stackTrace) {
              entries.add(
                WireDisposalError(
                  key: wire.key,
                  waveLevel: level,
                  error: error,
                  stackTrace: stackTrace,
                ),
              );
            }
          }),
        );
      }
    } finally {
      _untaggedInstances.clear();
      _instances.clear();
    }

    if (entries.isNotEmpty) {
      throw DisposalException(
        'Circuit disposal encountered ${entries.length} error(s): '
        '${entries.map((e) => '${formatWireKey(e.key)} (wave ${e.waveLevel})').join(', ')}.',
        entries: .unmodifiable(entries),
      );
    }
  }

  Set<WireKey> _allKeys() {
    final keys = <WireKey>{};
    Circuit? current = this;
    while (current != null) {
      keys.addAll(current._graph.wireMap.keys);
      current = current._parent;
    }
    return keys;
  }

  bool _containsKey(WireKey key) {
    Circuit? current = this;
    while (current != null) {
      if (current._graph.wireMap.containsKey(key)) return true;
      current = current._parent;
    }
    return false;
  }

  void _checkNotDisposed() {
    if (_isDisposed) {
      throw const DisposedCircuitException(
        'The Circuit has been disposed and cannot be used.',
      );
    }
  }
}

final class const _WireBuildFailure({
  required final WireKey key,
  required final int waveLevel,
  final List<WireKey> dependencyPath = const [],
  required final Object error,
  required final StackTrace stackTrace,
});
