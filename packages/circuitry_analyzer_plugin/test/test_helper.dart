import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';

/// Registers package stubs matching `circuitry` and `circuitry_flutter` in analysis tests.
void addCircuitryPackageStubs(AnalysisRuleTest test) {
  test.newPackage('circuitry').addFile('lib/circuitry.dart', r'''
import 'dart:async';

typedef WireDisposer<T> = FutureOr<void> Function(T instance);

abstract interface class CircuitAction {}

final class Circuit {
  static Future<Circuit> build(
    List<CircuitWire> wires, {
    String? debugTag,
  }) async => Circuit._();

  Circuit._();
}

sealed class CircuitWire {}

final class Wire<T> extends CircuitWire {
  Wire(T Function() create, {WireDisposer<T>? onDispose});

  static Wire<T> tag<T, K extends Enum>(
    T Function() create, {
    required K tag,
    WireDisposer<T>? onDispose,
  }) => Wire(create, onDispose: onDispose);

  static WireBuilder<A> takes<A>() => WireBuilder._();
  static WireBuilder<A> takesTagged<A, K extends Enum>(K tag) => WireBuilder._();
}

final class AsyncWire<T> extends CircuitWire {
  AsyncWire(Future<T> Function() create, {WireDisposer<T>? onDispose});

  static AsyncWire<T> tag<T, K extends Enum>(
    Future<T> Function() create, {
    required K tag,
    WireDisposer<T>? onDispose,
  }) => AsyncWire(create, onDispose: onDispose);

  static AsyncWireBuilder<A> takes<A>() => AsyncWireBuilder._();
  static AsyncWireBuilder<A> takesTagged<A, K extends Enum>(K tag) => AsyncWireBuilder._();
}

final class TriggerWire<T extends CircuitAction> extends CircuitWire {
  TriggerWire(T Function() create, {WireDisposer<T>? onDispose});

  static TriggerWire<T> tag<T extends CircuitAction, K extends Enum>(
    T Function() create, {
    required K tag,
    WireDisposer<T>? onDispose,
  }) => TriggerWire(create, onDispose: onDispose);

  static TriggerWireBuilder<A> takes<A>() => TriggerWireBuilder._();
  static TriggerWireBuilder<A> takesTagged<A, K extends Enum>(K tag) => TriggerWireBuilder._();
}

final class WireBuilder<Acc> {
  WireBuilder._();
  WireBuilder<(Acc, Next)> takes<Next>() => WireBuilder._();
  WireBuilder<(Acc, Next)> takesTagged<Next, K extends Enum>(K tag) => WireBuilder._();
  Wire<T> to<T>(
    T Function(Acc) create, {
    Enum? tag,
    WireDisposer<T>? onDispose,
  }) => Wire(() => create(null as Acc), onDispose: onDispose);
}

final class AsyncWireBuilder<Acc> {
  AsyncWireBuilder._();
  AsyncWireBuilder<(Acc, Next)> takes<Next>() => AsyncWireBuilder._();
  AsyncWireBuilder<(Acc, Next)> takesTagged<Next, K extends Enum>(K tag) => AsyncWireBuilder._();
  AsyncWire<T> to<T>(
    Future<T> Function(Acc) create, {
    Enum? tag,
    WireDisposer<T>? onDispose,
  }) => AsyncWire(() => create(null as Acc), onDispose: onDispose);
}

final class TriggerWireBuilder<Acc> {
  TriggerWireBuilder._();
  TriggerWireBuilder<(Acc, Next)> takes<Next>() => TriggerWireBuilder._();
  TriggerWireBuilder<(Acc, Next)> takesTagged<Next, K extends Enum>(K tag) => TriggerWireBuilder._();
  TriggerWire<T> to<T extends CircuitAction>(
    T Function(Acc) create, {
    Enum? tag,
    WireDisposer<T>? onDispose,
  }) => TriggerWire(() => create(null as Acc), onDispose: onDispose);
}
''');

  test.newPackage('circuitry_flutter').addFile(
    'lib/circuitry_flutter.dart',
    r'''
import 'package:circuitry/circuitry.dart';
export 'package:circuitry/circuitry.dart';

typedef CircuitStateWidgetBuilder = Object Function(Object context, Object state);
typedef CircuitStateListener = void Function(Object context, Object state);

sealed class CircuitProvider {
  const CircuitProvider._();

  const factory CircuitProvider({
    Enum? tag,
    required List<CircuitWire> wires,
    CircuitStateListener? listener,
    required CircuitStateWidgetBuilder builder,
  }) = _CircuitWireProvider;

  const factory CircuitProvider.value({
    Enum? tag,
    required Circuit value,
    required Object child,
  }) = _CircuitValueProvider;
}

final class _CircuitWireProvider extends CircuitProvider {
  final Enum? tag;
  final List<CircuitWire> wires;
  final CircuitStateListener? listener;
  final CircuitStateWidgetBuilder builder;

  const _CircuitWireProvider({
    this.tag,
    required this.wires,
    this.listener,
    required this.builder,
  }) : super._();
}

final class _CircuitValueProvider extends CircuitProvider {
  final Enum? tag;
  final Circuit value;
  final Object child;

  const _CircuitValueProvider({
    this.tag,
    required this.value,
    required this.child,
  }) : super._();
}
''',
  );
}
