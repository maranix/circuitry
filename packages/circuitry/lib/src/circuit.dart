import 'dart:async';

import 'package:circuitry/src/exceptions.dart';
import 'package:circuitry/src/graph.dart';
import 'package:circuitry/src/introspection.dart';
import 'package:circuitry/src/registry.dart';
import 'package:circuitry/src/utils.dart';
import 'package:circuitry/src/wire.dart';

/// A dependency injection container managing lazy synchronous singletons
/// and asynchronously resolved dependencies backed by a Directed Acyclic Graph (DAG).
final class Circuit._(final CircuitGraph _graph) {
  // Distinguishes a cached `null` instance from a cache miss in one lookup.
  static final Object _nullSentinel = Object();

  final Map<WireKey, Object?> _instances = {};
  final Map<Type, Object?> _untaggedInstances = {};
  final Set<WireKey> _creating = {};
  bool _isDisposed = false;
  Future<void>? _disposeFuture;

  /// The compiled read-only [CircuitGraphView] backing this container.
  CircuitGraphView get graph => _graph;

  /// Returns an on-demand [CircuitIntrospection] snapshot inspecting this circuit.
  CircuitIntrospection inspect() => CircuitIntrospection.of(this);

  /// Whether this circuit has been shut down via [dispose].
  bool get isDisposed => _isDisposed;

  /// Whether the wire for [key] has been instantiated on an active circuit.
  ///
  /// Returns `false` once [dispose] begins.
  bool isKeyInitialized(WireKey key) =>
      !_isDisposed &&
      (key.$2 == null
          ? _untaggedInstances.containsKey(key.$1)
          : _instances.containsKey(key));

  /// Whether the untagged wire of type [T] has been instantiated on an active circuit.
  ///
  /// Returns `false` once [dispose] begins.
  bool isInitialized<T>() => !_isDisposed && _untaggedInstances.containsKey(T);

  /// Whether the tagged wire of type [T] with [tag] has been instantiated on an active circuit.
  ///
  /// Returns `false` once [dispose] begins.
  bool isInitializedTagged<T, K extends Enum>(K tag) =>
      !_isDisposed && _instances.containsKey((T, tag));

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
  /// using [Future.wait]. All in-flight wires in a failing wave settle before
  /// rollback runs, and failures are reported via [AsyncInitializationException].
  static Future<Circuit> build(
    List<CircuitWire> wires, {
    String? debugTag,
  }) async {
    final graph = CircuitGraph(wires)..compile();
    final circuit = Circuit._(graph);

    if (isDebugMode) {
      CircuitRegistry.instance.onCircuitBuilding(circuit, debugTag: debugTag);
    }

    try {
      await circuit._resolveAsyncWaves();
      if (isDebugMode) {
        CircuitRegistry.instance.onCircuitReady(circuit, debugTag: debugTag);
      }
      return circuit;
    } catch (error) {
      // Emit the failure while the circuit is still registered; disposal below
      // unregisters it, which would otherwise suppress this event.
      if (isDebugMode) {
        CircuitRegistry.instance.onCircuitFailed(
          circuit,
          error,
          debugTag: debugTag,
        );
      }
      DisposalException? rollbackDisposalError;
      try {
        await circuit.dispose();
      } on DisposalException catch (disposalError, disposalStackTrace) {
        if (error is AsyncInitializationException) {
          rollbackDisposalError = disposalError;
        } else {
          // Preserve the original non-AsyncInitializationException build error
          // while forwarding the full DisposalException (keys + waveLevels).
          Zone.current.handleUncaughtError(disposalError, disposalStackTrace);
        }
      } catch (rollbackError, rollbackStackTrace) {
        // Non-DisposalException thrown by circuit.dispose() itself (wire
        // onDispose failures are already wrapped in DisposalException).
        Zone.current.handleUncaughtError(rollbackError, rollbackStackTrace);
      }
      if (error is AsyncInitializationException &&
          rollbackDisposalError != null &&
          rollbackDisposalError.entries.isNotEmpty) {
        final entries = rollbackDisposalError.entries;
        throw AsyncInitializationException(
          '${error.message} (${entries.length} rollback disposal error(s))',
          waveLevel: error.waveLevel,
          keys: error.keys,
          errors: error.errors,
          stackTraces: error.stackTraces,
          rollbackErrors: .unmodifiable(entries),
        );
      }
      rethrow;
    }
  }

  /// Synchronously retrieves the untagged dependency instance of type [T].
  ///
  /// Throws [DisposedCircuitException] if this circuit has been disposed.
  /// Throws [WireNotFoundException] if no wire is registered for [T].
  T get<T>() {
    _checkNotDisposed();
    final cached = _untaggedInstances[T];
    if (cached != null) {
      return identical(cached, _nullSentinel) ? null as T : cached as T;
    }
    return _getByKeyUnchecked((T, null)) as T;
  }

  /// Synchronously retrieves the tagged dependency instance of type [T] with [tag].
  ///
  /// Throws [DisposedCircuitException] if this circuit has been disposed.
  /// Throws [WireNotFoundException] if no wire is registered for [T] with [tag].
  T getTagged<T, K extends Enum>(K tag) {
    _checkNotDisposed();
    return _getByKeyUnchecked((T, tag)) as T;
  }

  /// Synchronously resolves and returns the dependency instance registered for [key].
  ///
  /// Instantiates lazy synchronous singletons on-demand if not already created.
  /// Throws [DisposedCircuitException] if this circuit has been disposed.
  /// Throws [WireNotFoundException] if no wire is registered for [key].
  Object? resolveWireKey(WireKey key) {
    _checkNotDisposed();
    return _getByKeyUnchecked(key);
  }

  Object? _lookupStored(WireKey key) =>
      key.$2 == null ? _untaggedInstances[key.$1] : _instances[key];

  Object? _getByKeyUnchecked(WireKey key) {
    final cached = _lookupStored(key);
    if (cached != null) {
      return identical(cached, _nullSentinel) ? null : cached;
    }

    final wire = _graph.wireMap[key];
    if (wire == null) {
      throw WireNotFoundException(
        'Wire for key ${formatWireKey(key)} not found in circuit.',
        key: key,
      );
    }

    return _resolveSyncWire(wire);
  }

  void _cacheInstance(WireKey key, Object? instance) {
    final stored = instance ?? _nullSentinel;
    if (key.$2 == null) {
      _untaggedInstances[key.$1] = stored;
    } else {
      _instances[key] = stored;
    }
  }

  Object? _resolveSyncWire(CircuitWire wire) {
    final key = wire.key;
    if (_creating.contains(key)) {
      final stack = _creating.toList();
      final cycleStartIndex = stack.indexOf(key);
      final List<WireKey> cycle = .unmodifiable([
        ...stack.sublist(cycleStartIndex),
        key,
      ]);
      throw CircularDependencyException(
        'Circular dependency detected: ${cycle.map(formatWireKey).join(' -> ')}',
        cycle: cycle,
      );
    }

    _creating.add(key);
    try {
      final instance = switch (wire) {
        Wire<Object?>() => wire.connect(this),
        TriggerWire<CircuitAction>() => wire.connect(this),
        AsyncWire<Object?>() => throw StateError(
          'Async wire ${formatWireKey(key)} was not resolved during circuit build.',
        ),
      };
      // If the factory re-entrantly called dispose(), do not cache an
      // undisposed instance on the disposed circuit; best-effort dispose it
      // and route any disposal failure to the current zone instead of dropping it.
      if (_isDisposed) {
        final zone = Zone.current;
        try {
          final disposed = wire.disposeInstance(instance);
          if (disposed is Future<Object?>) {
            unawaited(
              disposed.then<void>(
                (_) {},
                onError: (Object error, StackTrace stackTrace) {
                  zone.handleUncaughtError(error, stackTrace);
                },
              ),
            );
          }
        } catch (error, stackTrace) {
          zone.handleUncaughtError(error, stackTrace);
        }
        return instance;
      }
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
  /// Waits for all in-flight wires in each wave to settle (`eagerError: false`)
  /// before throwing [AsyncInitializationException] with all wave failures.
  /// Cleanup of already-initialized instances is performed by [Circuit.build],
  /// which disposes this circuit in reverse topological order before rethrowing.
  Future<void> _resolveAsyncWaves() async {
    for (var level = 0; level <= _graph.maxLevel; level++) {
      final asyncWires = _graph.asyncWiresAtLevel(level);
      if (asyncWires.isEmpty) continue;

      final failures = <(WireKey, Object, StackTrace)>[];

      await Future.wait(
        asyncWires.map((wire) async {
          try {
            final instance = await wire.connect(this);
            if (_isDisposed) {
              // Avoid caching an instance if dispose() ran while awaiting;
              // route teardown failures to the zone without turning them into
              // AsyncInitializationException failures.
              try {
                await wire.disposeInstance(instance);
              } catch (error, stackTrace) {
                Zone.current.handleUncaughtError(error, stackTrace);
              }
              return;
            }
            _cacheInstance(wire.key, instance);
            if (isDebugMode) {
              CircuitRegistry.instance.onWireResolved(
                this,
                wire.key,
                isAsync: true,
              );
            }
          } catch (error, stackTrace) {
            failures.add((wire.key, error, stackTrace));
          }
        }),
        eagerError: false,
      );

      if (failures.isNotEmpty) {
        throw AsyncInitializationException(
          'Failed to initialize ${failures.length} async wire(s) in wave $level.',
          waveLevel: level,
          keys: .unmodifiable([for (final f in failures) f.$1]),
          errors: .unmodifiable([for (final f in failures) f.$2]),
          stackTraces: .unmodifiable([for (final f in failures) f.$3]),
        );
      }
    }
  }

  /// Disposes this circuit in idempotent reverse topological waves (leaves -> roots),
  /// awaiting `onDispose` callbacks in parallel waves.
  ///
  /// Aggregates all disposal failures into a [DisposalException].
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
    await (_disposeFuture = _performDispose());
  }

  Future<void> _performDispose() async {
    _isDisposed = true;
    if (isDebugMode) {
      CircuitRegistry.instance.onCircuitDisposed(this);
    }

    final entries = <WireDisposalError>[];
    final failedKeys = <WireKey>[];
    final errors = <Object>[];
    final stackTraces = <StackTrace>[];

    try {
      for (var level = _graph.maxLevel; level >= 0; level--) {
        final initializedAtLevel = <(CircuitWire, Object?)>[];
        for (final wire in _graph.wiresAtLevel(level)) {
          final stored = _lookupStored(wire.key);
          if (stored != null) {
            initializedAtLevel.add((
              wire,
              identical(stored, _nullSentinel) ? null : stored,
            ));
          }
        }

        if (initializedAtLevel.isEmpty) continue;

        await Future.wait(
          initializedAtLevel.map((entry) async {
            final (wire, instance) = entry;
            try {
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
              failedKeys.add(wire.key);
              errors.add(error);
              stackTraces.add(stackTrace);
            }
          }),
        );
      }
    } finally {
      _untaggedInstances.clear();
      _instances.clear();
    }

    if (errors.isNotEmpty) {
      throw DisposalException(
        'Circuit disposal encountered ${errors.length} error(s).',
        keys: .unmodifiable(failedKeys),
        errors: .unmodifiable(errors),
        stackTraces: .unmodifiable(stackTraces),
        entries: .unmodifiable(entries),
      );
    }
  }

  void _checkNotDisposed() {
    if (_isDisposed) {
      throw const DisposedCircuitException(
        'The Circuit has been disposed and cannot be used.',
      );
    }
  }
}
