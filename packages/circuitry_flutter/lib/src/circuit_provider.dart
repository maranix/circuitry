import 'dart:async';

import 'package:circuitry/circuitry.dart';
import 'package:circuitry_flutter/src/circuit_state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Signature for a builder callback that creates a widget tree based on the current [CircuitState].
///
/// Used by [CircuitProvider.new] to reactively render different UI representations
/// as the dependency graph transitions through [CircuitBuilding], [CircuitReady],
/// and [CircuitFailure].
typedef CircuitStateWidgetBuilder = Widget Function(
  BuildContext context,
  CircuitState state,
);

/// Signature for a listener callback that reacts to transitions in [CircuitState].
///
/// Used by [CircuitProvider.new] to execute one-off side effects (such as showing
/// snackbars, logging telemetry, or triggering navigation) when the dependency
/// graph enters [CircuitReady], [CircuitFailure], or restarts compilation.
///
/// Note that the [BuildContext] passed to this callback sits **above** the
/// [_CircuitScope] mounted by [CircuitProvider], so calling
/// `CircuitProvider.of(context)` inside the listener resolves an enclosing
/// ancestor provider (or throws if none exists). Pattern-match
/// `CircuitReady(:final circuit)` from [state] to access the newly compiled
/// container instead.
typedef CircuitStateListener = void Function(
  BuildContext context,
  CircuitState state,
);

/// A widget that provides a [Circuit] dependency injection container to its descendants.
///
/// [CircuitProvider] acts as the composition root bridge between Circuitry's
/// Directed Acyclic Graph (DAG) dependency injection engine and the Flutter widget tree.
/// It exposes the active [Circuit] to descendant widgets via [CircuitProvider.of]
/// and [CircuitProvider.maybeOf].
///
/// When [tag] is provided, the [Circuit] is also registered in an ambient registry map,
/// allowing deeply nested descendants to access ancestor circuits across nested scopes in O(1)
/// via `CircuitProvider.of(context, tag: ...)`.
///
/// ## Modes of Operation
///
/// 1. **Asynchronous DAG Compilation ([CircuitProvider])**:
///    Compiles a list of declarative [CircuitWire] recipes into a [Circuit]
///    container. This constructor manages the full asynchronous lifecycle:
///    it executes parallel topological wave resolution for [AsyncWire]s,
///    notifies its [builder] of state transitions ([CircuitBuilding],
///    [CircuitReady], [CircuitFailure]), and automatically disposes all
///    resolved singletons in reverse topological order when removed from the
///    widget tree or when [wires] change.
///
/// 2. **Synchronous Value Injection ([CircuitProvider.value])**:
///    Injects a pre-built [Circuit] directly into the widget subtree.
///    Useful for widget tests or apps that initialize dependencies prior to
///    [runApp]. This constructor does not track state, recompile graphs, or
///    dispose the container on unmount.
///
/// ## Examples
///
/// ### Asynchronous App Root Composition
///
/// ```dart
/// // Keep wires cached/stable across rebuilds (e.g. State or static final fields).
/// CircuitProvider(
///   wires: _appWires,
///   listener: (context, state) {
///     if (state case CircuitReady(:final circuit)) {
///       // Access the compiled circuit directly from `state`, not `CircuitProvider.of(context)`.
///     }
///   },
///   builder: (context, state) => switch (state) {
///     CircuitReady() => const MainApp(),
///     CircuitBuilding() => const SplashScreen(),
///     CircuitFailure() => CircuitErrorView(state),
///   },
/// );
/// ```
///
/// ### Nested Scopes and Tagged Circuits
///
/// When scoping dependencies hierarchically (e.g., global app vs. feature scope),
/// tag each provider to allow descendants to retrieve ancestor circuits in O(1):
///
/// ```dart
/// enum Scope { global, feature }
///
/// CircuitProvider(
///   tag: Scope.global,
///   wires: [Wire(GlobalAuthService.new)],
///   builder: (context, state) => switch (state) {
///     CircuitReady() => CircuitProvider(
///       tag: Scope.feature,
///       wires: [Wire(FeatureViewModel.new)],
///       builder: (context, state) => switch (state) {
///         CircuitReady() => const FeatureScreen(),
///         _ => const SizedBox(),
///       },
///     ),
///     _ => const SplashScreen(),
///   },
/// );
///
/// class FeatureScreen extends StatelessWidget {
///   const FeatureScreen({super.key});
///
///   @override
///   Widget build(BuildContext context) {
///     // Nearest circuit (feature):
///     final featureCircuit = CircuitProvider.of(context);
///     // Ancestor tagged circuit (global) in O(1):
///     final globalCircuit = CircuitProvider.of(context, tag: Scope.global);
///
///     return Text('Feature ready with global auth');
///   }
/// }
/// ```
///
/// ### Accessing Dependencies in Descendants
///
/// Descendants read singletons directly from the ambient [Circuit]:
///
/// ```dart
/// class UserProfileView extends StatelessWidget {
///   const UserProfileView({super.key});
///
///   @override
///   Widget build(BuildContext context) {
///     final circuit = CircuitProvider.of(context);
///     final userRepo = circuit.get<UserRepository>();
///
///     return Text('User repository ready: $userRepo');
///   }
/// }
/// ```
///
/// ### Synchronous Injection in Tests
///
/// ```dart
/// testWidgets('renders profile with mock circuit', (tester) async {
///   final mockCircuit = await Circuit.build([
///     Wire<UserRepository>(MockUserRepository.new),
///   ]);
///
///   await tester.pumpWidget(
///     CircuitProvider.value(
///       value: mockCircuit,
///       child: const MaterialApp(home: UserProfileView()),
///     ),
///   );
///
///   expect(find.byType(UserProfileView), findsOneWidget);
///   await mockCircuit.dispose();
/// });
/// ```
///
/// See also:
///
/// * [Circuit], the underlying pure Dart dependency injection engine.
/// * [CircuitWire], the base class for synchronous and asynchronous wire recipes.
/// * [CircuitState], the sealed state hierarchy yielded to [builder].
/// * [CircuitErrorView], a pure-widgets view for rendering [CircuitFailure] states.
sealed class const CircuitProvider._({super.key}) extends StatefulWidget {
  /// Asynchronously compiles [wires] into a [Circuit] and yields reactive [CircuitState] to [builder].
  ///
  /// Optionally accepts a [listener] callback invoked whenever [CircuitState] transitions
  /// (e.g. entering [CircuitReady], [CircuitFailure], or restarting compilation). Callbacks are
  /// dispatched outside the widget build phase, so listeners may safely show snackbars, trigger
  /// navigation, or emit telemetry. Because [listener]'s [BuildContext] sits **above** this
  /// provider's internal scope, pattern-match `CircuitReady(:final circuit)` from `state`
  /// rather than calling [CircuitProvider.of] inside [listener].
  ///
  /// Optionally associates this provider's [Circuit] with [tag] for scoped O(1) retrieval
  /// across nested [CircuitProvider] hierarchies via [CircuitProvider.of] or [CircuitProvider.maybeOf].
  /// While a tagged provider is in [CircuitBuilding] or [CircuitFailure], it shadows any
  /// outer ancestor sharing the same [tag].
  /// In debug mode (`kDebugMode`), [tag] also labels the container in DevTools and the ambient
  /// [CircuitRegistry] using its fully-qualified enum name (e.g. `AppScope.global`). In profile and
  /// release modes, DevTools labeling in [CircuitRegistry] is a complete no-op and is stripped by
  /// the compiler.
  ///
  /// During initialization, [AsyncWire] singletons are resolved concurrently in
  /// topological waves. While compilation is in flight, [builder] receives a
  /// [CircuitBuilding] state. Once all wave dependencies settle, [builder] receives
  /// [CircuitReady] carrying the active [Circuit]. If any factory throws or DAG validation
  /// fails (e.g., circular dependencies or missing wires), [builder] receives [CircuitFailure].
  ///
  /// When this widget is unmounted from the tree or when [wires] changes, the
  /// resolved [Circuit] is automatically disposed in reverse topological order,
  /// executing all registered `onDispose` hooks. Disposal errors are reported to
  /// [FlutterError.reportError].
  ///
  /// [CircuitWire] compares by object identity. Keep [wires] and its recipe instances
  /// cached or stable across rebuilds (for example on a `State` object or `static final`
  /// field) rather than allocating new wire instances inline inside `build()`. Each
  /// compiled [Circuit] owns isolated singleton instances even if two circuits share the
  /// same [Wire] recipe variable.
  ///
  /// If [wires] changes (including in-place mutations to a previously passed mutable list)
  /// while compilation is still in flight, the superseded build is cancelled and any
  /// partially resolved singletons are safely disposed. If [wires] contains the same wire
  /// elements (compared against a snapshot using [listEquals]), compilation is not
  /// restarted and the existing circuit is preserved.
  const factory({
    Key? key,
    Enum? tag,
    required List<CircuitWire> wires,
    CircuitStateListener? listener,
    required CircuitStateWidgetBuilder builder,
  }) = _CircuitWireProvider;

  /// Injects an existing [value] into the widget subtree without managing its lifecycle.
  ///
  /// Optionally associates [value] with [tag] for scoped O(1) retrieval
  /// across nested [CircuitProvider] hierarchies via [CircuitProvider.of] or [CircuitProvider.maybeOf].
  /// This constructor does not re-register or re-label [value] in [CircuitRegistry]
  /// (because `Circuit.build` already registered it); pass `debugTag` to `Circuit.build`
  /// when pre-building the container if you want a DevTools label.
  ///
  /// Descendant widgets can immediately access [value] via [CircuitProvider.of] or
  /// [CircuitProvider.maybeOf].
  ///
  /// Unlike [CircuitProvider.new], this constructor does not perform asynchronous compilation,
  /// emit [CircuitState] updates, or dispose [value] when unmounted. The caller remains
  /// responsible for managing the lifecycle and disposing [value].
  const factory value({
    Key? key,
    Enum? tag,
    required Circuit value,
    required Widget child,
  }) = _CircuitValueProvider;

  /// Finds the nearest [Circuit] ancestor provided by a [CircuitProvider], or the [Circuit]
  /// associated with the specified [tag] if provided.
  ///
  /// When [tag] is `null` (default), returns the nearest [Circuit] in O(1).
  /// When [tag] is provided, returns the [Circuit] registered with that [tag] in O(1).
  ///
  /// Calling this method registers a granular [InheritedModel] dependency for the
  /// requested [tag] (or the untagged nearest circuit when [tag] is `null`), so the
  /// calling [context] only rebuilds when that specific scope's state changes.
  ///
  /// Throws a [StateError] distinguishing whether no matching [CircuitProvider] exists,
  /// the matching provider is still in [CircuitBuilding], or it entered [CircuitFailure].
  /// In debug mode (`kDebugMode`), failure errors include the underlying error details.
  ///
  /// To safely query the [Circuit] without throwing when it is unavailable, use [maybeOf].
  static Circuit of(BuildContext context, {Enum? tag}) {
    final scope = InheritedModel.inheritFrom<_CircuitScope>(
      context,
      aspect: tag ?? _CircuitScope._untaggedAspect,
    );
    if (tag == null) {
      return switch (scope?.state) {
        CircuitReady(:final circuit) => circuit,
        CircuitBuilding() => throw StateError(
          'The nearest CircuitProvider is still building and not yet ready.',
        ),
        CircuitFailure(:final error) => throw StateError(
          kDebugMode
              ? 'The nearest CircuitProvider failed to build: $error'
              : 'The nearest CircuitProvider failed to build.',
        ),
        null => throw StateError(
          'No CircuitProvider found in context. Ensure that CircuitProvider '
          'or CircuitProvider.value wraps this widget tree.',
        ),
      };
    }
    return switch (scope?.taggedStates[tag]) {
      CircuitReady(:final circuit) => circuit,
      CircuitBuilding() => throw StateError(
        'CircuitProvider with tag $tag is still building and not yet ready.',
      ),
      CircuitFailure(:final error) => throw StateError(
        kDebugMode
            ? 'CircuitProvider with tag $tag failed to build: $error'
            : 'CircuitProvider with tag $tag failed to build.',
      ),
      null => throw StateError(
        'No CircuitProvider found with tag $tag in context.',
      ),
    };
  }

  /// Finds the nearest [Circuit] ancestor provided by a [CircuitProvider], or the [Circuit]
  /// associated with the specified [tag] if provided, or `null` if none exists.
  ///
  /// When [tag] is `null` (default), returns the nearest [Circuit] in O(1).
  /// When [tag] is provided, returns the [Circuit] registered with that [tag] in O(1).
  ///
  /// Returns `null` if no matching [CircuitProvider] encloses [context], or if the matching
  /// [CircuitProvider.new] is currently in the [CircuitBuilding] or [CircuitFailure] state.
  ///
  /// Calling this method registers a granular [InheritedModel] dependency for the
  /// requested [tag] (or the untagged nearest circuit when [tag] is `null`), so the
  /// calling [context] only rebuilds when that specific scope's state changes.
  static Circuit? maybeOf(BuildContext context, {Enum? tag}) {
    final scope = InheritedModel.inheritFrom<_CircuitScope>(
      context,
      aspect: tag ?? _CircuitScope._untaggedAspect,
    );
    if (scope == null) return null;
    if (tag == null) {
      return switch (scope.state) {
        CircuitReady(:final circuit) => circuit,
        _ => null,
      };
    }
    return switch (scope.taggedStates[tag]) {
      CircuitReady(:final circuit) => circuit,
      _ => null,
    };
  }
}

/// Memoizes the merged `taggedStates` map for a single [CircuitProvider] state object
/// so unrelated rebuilds reuse the previous unmodifiable map without allocating.
final class _TaggedStatesCache {
  Map<Enum, CircuitState>? _lastParent;
  Enum? _lastTag;
  CircuitState? _lastState;
  Map<Enum, CircuitState> _lastResult = const {};

  Map<Enum, CircuitState> resolve(
    Map<Enum, CircuitState> parent,
    Enum? tag,
    CircuitState state,
  ) {
    if (tag == null) return parent;
    if (identical(parent, _lastParent) &&
        tag == _lastTag &&
        state == _lastState) {
      return _lastResult;
    }
    final merged = Map<Enum, CircuitState>.unmodifiable({
      ...parent,
      tag: state,
    });
    _lastParent = parent;
    _lastTag = tag;
    _lastState = state;
    _lastResult = merged;
    return merged;
  }
}

void _disposeCircuitSafely(Circuit? circuit) {
  if (circuit == null) return;
  unawaited(
    circuit.dispose().catchError((Object error, StackTrace stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'circuitry_flutter',
          context: ErrorDescription('while disposing a Circuit'),
        ),
      );
    }),
  );
}

/// Internal [CircuitProvider] implementation that synchronously injects an existing [Circuit].
///
/// Backs the [CircuitProvider.value] factory constructor. It mounts a [_CircuitScope]
/// directly with [value] and renders [child] without executing asynchronous DAG compilation,
/// tracking compilation transitions, or disposing [value] when unmounted from the tree.
final class const _CircuitValueProvider({
  super.key,
  final Enum? tag,
  required final Circuit value,
  required final Widget child,
}) extends CircuitProvider {
  this : super._();

  @override
  State<_CircuitValueProvider> createState() => _CircuitValueProviderState();
}

final class _CircuitValueProviderState extends State<_CircuitValueProvider> {
  final _cache = _TaggedStatesCache();
  late CircuitReady _readyState = .new(widget.value);

  @override
  void didUpdateWidget(covariant _CircuitValueProvider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.value, oldWidget.value)) {
      _readyState = .new(widget.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final parentScope = context
        .dependOnInheritedWidgetOfExactType<_CircuitScope>();
    final taggedStates = _cache.resolve(
      parentScope?.taggedStates ?? const {},
      widget.tag,
      _readyState,
    );

    return _CircuitScope(
      state: _readyState,
      taggedStates: taggedStates,
      child: widget.child,
    );
  }
}

/// Internal [CircuitProvider] implementation that manages asynchronous compilation of [wires].
///
/// Backs the default [CircuitProvider.new] constructor. Its state object manages
/// asynchronous DAG compilation, cancellation on input updates, and automatic reverse
/// topological disposal on unmount.
final class const _CircuitWireProvider({
  super.key,
  final Enum? tag,
  required final List<CircuitWire> wires,
  final CircuitStateListener? listener,
  required final CircuitStateWidgetBuilder builder,
}) extends CircuitProvider {
  this : super._();

  @override
  State<_CircuitWireProvider> createState() => _CircuitWireProviderState();
}

/// State object managing asynchronous DAG compilation, race condition prevention, and disposal.
///
/// Maintains a `_compilationEpoch` counter to detect and discard stale compilation results
/// when [widget.wires] changes in [didUpdateWidget] or when this state is unmounted, and
/// snapshots `_lastWires` to detect in-place mutations of a caller-owned mutable list.
final class _CircuitWireProviderState extends State<_CircuitWireProvider> {
  final _cache = _TaggedStatesCache();
  CircuitState _state = const .building();
  Circuit? _circuit;
  int _compilationEpoch = 0;
  late List<CircuitWire> _lastWires;

  @override
  void initState() {
    super.initState();
    _lastWires = .unmodifiable(widget.wires);
    _startCompilation();
  }

  @override
  void didUpdateWidget(covariant _CircuitWireProvider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(widget.wires, _lastWires)) {
      _lastWires = .unmodifiable(widget.wires);
      final wasBuilding = _state is CircuitBuilding;
      _disposeCircuitSafely(_circuit);
      _circuit = null;
      _state = const .building();
      final scheduledEpoch = _compilationEpoch + 1;
      if (!wasBuilding) {
        // Defer the callback until after the current build phase so listeners may
        // safely navigate, show snackbars, or otherwise mutate UI state.
        // Schedule before _startCompilation so CircuitBuilding precedes any
        // fast-completing compilation's CircuitReady or CircuitFailure callback.
        scheduleMicrotask(() {
          if (mounted &&
              scheduledEpoch == _compilationEpoch &&
              _state is CircuitBuilding) {
            widget.listener?.call(context, const .building());
          }
        });
      }
      _startCompilation();
    } else if (widget.tag != oldWidget.tag) {
      final circuit = _circuit;
      if (circuit != null && kDebugMode) {
        CircuitRegistry.instance.setDebugTag(circuit, _debugTag);
      }
    }
  }

  String? get _debugTag => kDebugMode ? widget.tag?.toString() : null;

  void _startCompilation() {
    final currentEpoch = ++_compilationEpoch;
    Circuit.build(_lastWires, debugTag: _debugTag).then(
      (circuit) {
        if (!mounted || currentEpoch != _compilationEpoch) {
          _disposeCircuitSafely(circuit);
          return;
        }
        _circuit = circuit;
        if (kDebugMode) {
          CircuitRegistry.instance.setDebugTag(circuit, _debugTag);
        }
        setState(() {
          _state = .ready(circuit);
        });
        widget.listener?.call(context, _state);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!mounted || currentEpoch != _compilationEpoch) return;
        setState(() {
          _state = .failure(error, stackTrace);
        });
        widget.listener?.call(context, _state);
      },
    );
  }

  @override
  void dispose() {
    _compilationEpoch++;
    _disposeCircuitSafely(_circuit);
    _circuit = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parentScope = context
        .dependOnInheritedWidgetOfExactType<_CircuitScope>();
    final taggedStates = _cache.resolve(
      parentScope?.taggedStates ?? const {},
      widget.tag,
      _state,
    );

    return _CircuitScope(
      state: _state,
      taggedStates: taggedStates,
      child: Builder(builder: (context) => widget.builder(context, _state)),
    );
  }
}

/// Internal [InheritedModel] carrying the nearest and tagged [CircuitState]s through the tree.
///
/// Inserted into the widget hierarchy by [_CircuitValueProviderState] or
/// [_CircuitWireProviderState]. Using [taggedStates] as the single source of truth ensures
/// inner tagged providers shadow outer providers with the same tag even while building or
/// after failing.
///
/// Descendants register either [_untaggedAspect] or their target [Enum] tag so
/// [updateShouldNotifyDependent] only notifies widgets whose subscribed scope changed.
final class const _CircuitScope({
  required super.child,
  required final CircuitState state,
  final Map<Enum, CircuitState> taggedStates = const {},
}) extends InheritedModel<Object> {
  static const Object _untaggedAspect = Object();

  @override
  bool updateShouldNotify(_CircuitScope oldWidget) =>
      state != oldWidget.state ||
      (!identical(taggedStates, oldWidget.taggedStates) &&
          !mapEquals(taggedStates, oldWidget.taggedStates));

  @override
  bool updateShouldNotifyDependent(
    _CircuitScope oldWidget,
    Set<Object> dependencies,
  ) {
    for (final aspect in dependencies) {
      if (identical(aspect, _untaggedAspect)) {
        if (state != oldWidget.state) return true;
      } else if (aspect is Enum) {
        if (taggedStates[aspect] != oldWidget.taggedStates[aspect]) {
          return true;
        }
      }
    }
    return false;
  }
}
