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
/// CircuitProvider(
///   wires: [
///     Wire(DatabaseConfig.new),
///     AsyncWire.takes<DatabaseConfig>().to(DatabaseService.connect),
///     Wire.takes<DatabaseService>().to(UserRepository.new),
///   ],
///   builder: (context, state) => switch (state) {
///     CircuitReady() => const MainApp(),
///     CircuitBuilding() => const SplashScreen(),
///     CircuitFailure(:final error, :final stackTrace) =>
///       ErrorScreen(error: error, stackTrace: stackTrace),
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
sealed class const CircuitProvider._({super.key}) extends StatelessWidget {
  /// Asynchronously compiles [wires] into a [Circuit] and yields reactive [CircuitState] to [builder].
  ///
  /// Optionally accepts a [listener] callback invoked whenever [CircuitState] transitions
  /// (e.g. entering [CircuitReady], [CircuitFailure], or restarting compilation). Callbacks are
  /// dispatched outside the widget build phase, so listeners may safely show snackbars, trigger
  /// navigation, or emit telemetry.
  ///
  /// Optionally associates this provider's [Circuit] with [tag] for scoped O(1) retrieval
  /// across nested [CircuitProvider] hierarchies via [CircuitProvider.of] or [CircuitProvider.maybeOf].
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
  /// executing all registered `onDispose` hooks.
  ///
  /// If [wires] changes while compilation is still in flight, the superseded build
  /// is cancelled and any partially resolved singletons are safely discarded. If the
  /// new [wires] list contains the same wire elements (compared using [listEquals]),
  /// compilation is not restarted and the existing circuit is preserved.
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
  /// This constructor does not register [value] with [CircuitRegistry] or label it in DevTools;
  /// pass a `debugTag` to `Circuit.build` directly when pre-building the container.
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
  /// Calling this method creates a dependency on the nearest [CircuitProvider],
  /// causing the calling [context] to rebuild if the active [Circuit] or tagged circuits change.
  ///
  /// Throws a [StateError] if no matching [CircuitProvider] is found in [context], or if
  /// the enclosing [CircuitProvider.new] has not finished building and is not yet
  /// in the [CircuitReady] state.
  ///
  /// To safely query the [Circuit] without throwing when it is unavailable, use [maybeOf].
  static Circuit of(BuildContext context, {Enum? tag}) {
    final circuit = maybeOf(context, tag: tag);
    if (circuit == null) {
      if (tag != null) {
        throw StateError('No CircuitProvider found with tag $tag in context.');
      }
      throw StateError(
        'No CircuitProvider found in context. Ensure that CircuitProvider or '
        'CircuitProvider.value wraps this widget tree and that the circuit is ready.',
      );
    }
    return circuit;
  }

  /// Finds the nearest [Circuit] ancestor provided by a [CircuitProvider], or the [Circuit]
  /// associated with the specified [tag] if provided, or `null` if none exists.
  ///
  /// When [tag] is `null` (default), returns the nearest [Circuit] in O(1).
  /// When [tag] is provided, returns the [Circuit] registered with that [tag] in O(1).
  ///
  /// Returns `null` if no matching [CircuitProvider] encloses [context], or if the enclosing
  /// [CircuitProvider.new] is currently in the [CircuitBuilding] or [CircuitFailure] state.
  ///
  /// Calling this method creates a dependency on the nearest [CircuitProvider],
  /// causing the calling [context] to rebuild if the active [Circuit] or tagged circuits change.
  static Circuit? maybeOf(BuildContext context, {Enum? tag}) {
    final scope = context.dependOnInheritedWidgetOfExactType<_CircuitScope>();
    if (scope == null) return null;
    if (tag == null) return scope.circuit;
    return scope.taggedCircuits[tag];
  }
}

Map<Enum, Circuit> _mergeTaggedCircuits(
  Map<Enum, Circuit> parent,
  Enum? tag,
  Circuit? circuit,
) {
  if (tag != null && circuit != null) {
    return Map<Enum, Circuit>.unmodifiable({...parent, tag: circuit});
  }
  return parent;
}

/// Internal [CircuitProvider] implementation that synchronously injects an existing [Circuit].
///
/// Backs the [CircuitProvider.value] factory constructor. It mounts a [_CircuitScope]
/// directly with [value] and renders [child] without executing asynchronous DAG compilation,
/// tracking state transitions, or disposing [value] when unmounted from the tree.
final class const _CircuitValueProvider({
  super.key,
  final Enum? tag,
  required final Circuit value,
  required final Widget child,
}) extends CircuitProvider {
  this : super._();

  @override
  Widget build(BuildContext context) {
    final parentScope = context
        .dependOnInheritedWidgetOfExactType<_CircuitScope>();
    final taggedCircuits = _mergeTaggedCircuits(
      parentScope?.taggedCircuits ?? const {},
      tag,
      value,
    );

    return _CircuitScope(
      tag: tag,
      circuit: value,
      taggedCircuits: taggedCircuits,
      child: child,
    );
  }
}

/// Internal [CircuitProvider] implementation that manages asynchronous compilation of [wires].
///
/// Backs the default [CircuitProvider.new] constructor. It delegates to the stateful
/// [_CircuitWireStateful] widget to handle asynchronous DAG compilation, cancellation on input
/// updates, and automatic reverse topological disposal on unmount.
final class const _CircuitWireProvider({
  super.key,
  final Enum? tag,
  required final List<CircuitWire> wires,
  final CircuitStateListener? listener,
  required final CircuitStateWidgetBuilder builder,
}) extends CircuitProvider {
  this : super._();

  @override
  Widget build(BuildContext context) {
    return _CircuitWireStateful(
      tag: tag,
      wires: wires,
      listener: listener,
      builder: builder,
    );
  }
}

/// Internal stateful host widget that tracks compilation lifecycle and epoch state for [wires].
final class const _CircuitWireStateful({
  final Enum? tag,
  required final List<CircuitWire> wires,
  final CircuitStateListener? listener,
  required final CircuitStateWidgetBuilder builder,
}) extends StatefulWidget {
  @override
  State<_CircuitWireStateful> createState() => _CircuitWireStatefulState();
}

/// State object managing asynchronous DAG compilation, race condition prevention, and disposal.
///
/// Maintains a `_compilationEpoch` counter to detect and discard stale compilation results
/// when [widget.wires] changes in [didUpdateWidget] or when this state is unmounted.
class _CircuitWireStatefulState extends State<_CircuitWireStateful> {
  CircuitState _state = const .building();
  Circuit? _circuit;
  int _compilationEpoch = 0;

  @override
  void initState() {
    super.initState();
    _startCompilation();
  }

  @override
  void didUpdateWidget(covariant _CircuitWireStateful oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(widget.wires, oldWidget.wires)) {
      _circuit?.dispose().ignore();
      _circuit = null;
      setState(() {
        _state = const .building();
      });
      final buildingState = _state;
      // Defer the callback until after the current build phase so listeners may
      // safely navigate, show snackbars, or otherwise mutate UI state.
      scheduleMicrotask(() {
        if (mounted) widget.listener?.call(context, buildingState);
      });
      _startCompilation();
    } else if (widget.tag != oldWidget.tag) {
      final circuit = _circuit;
      if (circuit != null && kDebugMode) {
        CircuitRegistry.instance.setDebugTag(circuit, widget.tag?.toString());
      }
    }
  }

  String? get _debugTag => kDebugMode ? widget.tag?.toString() : null;

  void _startCompilation() {
    final currentEpoch = ++_compilationEpoch;
    Circuit.build(widget.wires, debugTag: _debugTag).then(
      (circuit) {
        if (!mounted || currentEpoch != _compilationEpoch) {
          circuit.dispose().ignore();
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
    _circuit?.dispose().ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parentScope = context
        .dependOnInheritedWidgetOfExactType<_CircuitScope>();
    final circuit = switch (_state) {
      CircuitReady(:final circuit) => circuit,
      _ => null,
    };
    final taggedCircuits = _mergeTaggedCircuits(
      parentScope?.taggedCircuits ?? const {},
      widget.tag,
      circuit,
    );

    return _CircuitScope(
      tag: widget.tag,
      circuit: circuit,
      taggedCircuits: taggedCircuits,
      child: Builder(builder: (context) => widget.builder(context, _state)),
    );
  }
}

/// Internal [InheritedWidget] carrying the active [Circuit] through the widget tree.
///
/// Inserted into the widget hierarchy by [_CircuitValueProvider] or by [_CircuitWireStatefulState].
/// Descendant widgets access this container via [CircuitProvider.of] and [CircuitProvider.maybeOf].
///
/// Dependent widgets are notified to rebuild whenever [circuit], [tag], or [taggedCircuits]
/// changes according to [updateShouldNotify].
final class const _CircuitScope({
  required super.child,
  final Enum? tag,
  final Circuit? circuit,
  final Map<Enum, Circuit> taggedCircuits = const {},
}) extends InheritedWidget {
  @override
  bool updateShouldNotify(_CircuitScope oldWidget) =>
      tag != oldWidget.tag ||
      circuit != oldWidget.circuit ||
      !mapEquals(taggedCircuits, oldWidget.taggedCircuits);
}
