import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

final class const _RepositoryA([final String name = 'repo_a']);

final class const _RepositoryB(final _RepositoryA a);

final class const _AsyncService(final String status);

enum _TestScope { global, feature, child, shared, unused }

enum _BranchScope { branchA, branchB }

void main() {
  group('CircuitState Hierarchy', () {
    test('constructors and equality', () {
      const building1 = CircuitState.building();
      const building2 = CircuitBuilding();
      expect(building1, equals(building2));
      expect(building1.hashCode, equals(building2.hashCode));
      expect(building1.toString(), equals('CircuitBuilding()'));

      final exception = StateError('test error');
      final failure1 = CircuitState.failure(exception);
      final failure2 = CircuitFailure(exception);
      expect(failure1, equals(failure2));
      expect(failure1.hashCode, equals(failure2.hashCode));
      expect(failure1.toString(), contains('test error'));

      final trace1 = StackTrace.fromString('frame_1');
      final trace2 = StackTrace.fromString('frame_2');
      final withTrace1 = CircuitFailure(exception, trace1);
      final withTrace1Copy = CircuitFailure(exception, trace1);
      final withTrace2 = CircuitFailure(exception, trace2);

      expect(withTrace1, equals(withTrace1Copy));
      expect(withTrace1.hashCode, equals(withTrace1Copy.hashCode));
      expect(withTrace1, isNot(equals(withTrace2)));
      expect(withTrace1, isNot(equals(failure1)));
    });

    test('CircuitReady equality is identity-based on Circuit', () async {
      final circuit1 = await Circuit.build([
        Wire<_RepositoryA>(() => const _RepositoryA()),
      ]);
      final circuit2 = await Circuit.build([]);
      addTearDown(() async {
        await circuit1.dispose();
        await circuit2.dispose();
      });

      final ready1 = CircuitState.ready(circuit1);
      final ready1Alias = CircuitReady(circuit1);
      final ready2 = CircuitState.ready(circuit2);

      expect(ready1, equals(ready1Alias));
      expect(ready1, isNot(equals(ready2)));
      expect(ready1.hashCode, equals(identityHashCode(circuit1)));
      expect(ready1.toString(), contains('CircuitReady'));
      expect(ready1.toString(), contains('disposed: false'));
      expect(ready1.toString(), contains('wires: 1'));

      await circuit1.dispose();
      expect(ready1.toString(), contains('disposed: true'));
      expect(ready1.toString(), contains('wires: 1'));
    });
  });

  group('CircuitProvider Async Compilation Lifecycle', () {
    testWidgets('starts in CircuitBuilding and transitions to CircuitReady', (
      tester,
    ) async {
      final completer = Completer<String>();
      final asyncWire = AsyncWire<_AsyncService>(() async {
        final status = await completer.future;
        return _AsyncService(status);
      });

      Circuit? resolvedCircuit;
      CircuitState? capturedState;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: CircuitProvider(
            wires: [asyncWire],
            builder: (context, state) {
              capturedState = state;
              return switch (state) {
                CircuitBuilding() => const Text('Building'),
                CircuitReady(:final circuit) => Builder(
                  builder: (childContext) {
                    resolvedCircuit = CircuitProvider.of(childContext);
                    return Text(
                      'Ready: ${circuit.get<_AsyncService>().status}',
                    );
                  },
                ),
                CircuitFailure(:final error) => Text('Failure: $error'),
              };
            },
          ),
        ),
      );

      expect(find.text('Building'), findsOneWidget);
      expect(capturedState, isA<CircuitBuilding>());
      expect(resolvedCircuit, isNull);

      completer.complete('connected');
      await tester.pumpAndSettle();

      expect(find.text('Ready: connected'), findsOneWidget);
      expect(capturedState, isA<CircuitReady>());
      expect(resolvedCircuit, isNotNull);
      expect(resolvedCircuit!.isDisposed, isFalse);

      // Unmount widget and verify circuit is disposed
      await tester.pumpWidget(const SizedBox());
      expect(resolvedCircuit!.isDisposed, isTrue);
    });

    testWidgets(
      'unmounting while async build is in flight disposes resolved circuit immediately',
      (tester) async {
        final completer = Completer<_AsyncService>();
        var disposeCalled = false;

        final asyncWire = AsyncWire<_AsyncService>(
          () => completer.future,
          onDispose: (_) => disposeCalled = true,
        );

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider(
              wires: [asyncWire],
              builder: (context, state) => switch (state) {
                CircuitBuilding() => const Text('Building'),
                CircuitReady() => const Text('Ready'),
                CircuitFailure() => const Text('Failure'),
              },
            ),
          ),
        );

        expect(find.text('Building'), findsOneWidget);

        // Unmount before completion
        await tester.pumpWidget(const SizedBox());

        // Now complete the async factory
        const service = _AsyncService('abandoned');
        completer.complete(service);

        // Yield to allow microtask/future callbacks to run
        await tester.pump(Duration.zero);

        expect(disposeCalled, isTrue);
      },
    );

    testWidgets(
      'disposes active circuit and invokes onDispose hooks on unmount',
      (tester) async {
        final teardownLog = <String>[];

        final wireA = Wire<_RepositoryA>(
          () => const _RepositoryA(),
          onDispose: (_) => teardownLog.add('dispose:A'),
        );
        final wireB = Wire.takes<_RepositoryA>().to<_RepositoryB>(
          _RepositoryB.new,
          onDispose: (_) => teardownLog.add('dispose:B'),
        );

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider(
              wires: [wireA, wireB],
              builder: (context, state) => switch (state) {
                CircuitReady(:final circuit) => Text(
                  'Initialized: ${circuit.get<_RepositoryB>().a.name}',
                ),
                _ => const Text('Loading'),
              },
            ),
          ),
        );

        await tester.pump();
        expect(find.text('Initialized: repo_a'), findsOneWidget);

        // Unmount
        await tester.pumpWidget(const SizedBox());

        // Reverse topological teardown: B before A
        expect(teardownLog, equals(['dispose:B', 'dispose:A']));
      },
    );

    testWidgets(
      'compiles successfully and transitions to ready when wires list is empty',
      (tester) async {
        Circuit? emptyCircuit;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider(
              wires: const [],
              builder: (context, state) => switch (state) {
                CircuitReady(:final circuit) => Builder(
                  builder: (childContext) {
                    emptyCircuit = circuit;
                    return const Text('Empty Ready');
                  },
                ),
                _ => const Text('Loading'),
              },
            ),
          ),
        );

        await tester.pump();
        expect(find.text('Empty Ready'), findsOneWidget);
        expect(emptyCircuit, isNotNull);
        expect(emptyCircuit!.isDisposed, isFalse);
      },
    );

    testWidgets(
      'recompiles and disposes previous circuit when wires list is updated',
      (tester) async {
        var disposeV1Called = false;
        final wireV1 = Wire<_RepositoryA>(
          () => const _RepositoryA('v1'),
          onDispose: (_) => disposeV1Called = true,
        );
        final wireV2 = Wire<_RepositoryA>(() => const _RepositoryA('v2'));

        var activeWires = [wireV1];
        late StateSetter updateTree;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: TextDirection.ltr,
                child: CircuitProvider(
                  wires: activeWires,
                  builder: (context, state) => switch (state) {
                    CircuitReady(:final circuit) => Text(
                      'Ready: ${circuit.get<_RepositoryA>().name}',
                    ),
                    CircuitBuilding() => const Text('Building'),
                    CircuitFailure() => const Text('Failure'),
                  },
                ),
              );
            },
          ),
        );

        await tester.pump();
        expect(find.text('Ready: v1'), findsOneWidget);
        expect(disposeV1Called, isFalse);

        // Update wires to V2
        updateTree(() {
          activeWires = [wireV2];
        });
        await tester.pumpAndSettle();

        expect(find.text('Ready: v2'), findsOneWidget);
        expect(disposeV1Called, isTrue);
      },
    );

    testWidgets(
      'cancels and disposes in-flight compilation when wires change before completion',
      (tester) async {
        final completerV1 = Completer<String>();
        var disposeV1Called = false;
        final asyncWireV1 = AsyncWire<String>(
          () => completerV1.future,
          onDispose: (_) => disposeV1Called = true,
        );

        final asyncWireV2 = AsyncWire<String>(() async => 'v2_fast');

        var activeWires = <CircuitWire>[asyncWireV1];
        late StateSetter updateTree;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: TextDirection.ltr,
                child: CircuitProvider(
                  wires: activeWires,
                  builder: (context, state) => switch (state) {
                    CircuitReady(:final circuit) => Text(
                      'Ready: ${circuit.get<String>()}',
                    ),
                    CircuitBuilding() => const Text('Building'),
                    CircuitFailure() => const Text('Failure'),
                  },
                ),
              );
            },
          ),
        );

        expect(find.text('Building'), findsOneWidget);

        // While V1 is in flight, update wires to V2
        updateTree(() {
          activeWires = [asyncWireV2];
        });
        await tester.pumpAndSettle();

        expect(find.text('Ready: v2_fast'), findsOneWidget);

        // Now V1 completes
        completerV1.complete('v1_stale');
        await tester.pump(Duration.zero);

        // Stale V1 completion should be ignored and disposed
        expect(find.text('Ready: v2_fast'), findsOneWidget);
        expect(disposeV1Called, isTrue);
      },
    );

    testWidgets(
      'does not recompile or dispose active circuit when wires list elements are identical',
      (tester) async {
        final wireA = Wire<_RepositoryA>(() => const _RepositoryA('stable'));
        Circuit? firstCircuit;
        Circuit? secondCircuit;
        late StateSetter updateTree;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: TextDirection.ltr,
                child: CircuitProvider(
                  wires: [
                    wireA,
                  ], // Fresh list instance with same wire reference
                  builder: (context, state) => switch (state) {
                    CircuitReady(:final circuit) => Builder(
                      builder: (childContext) {
                        if (firstCircuit == null) {
                          firstCircuit = circuit;
                        } else {
                          secondCircuit = circuit;
                        }
                        return const Text('Ready');
                      },
                    ),
                    _ => const Text('Loading'),
                  },
                ),
              );
            },
          ),
        );

        await tester.pump();
        expect(find.text('Ready'), findsOneWidget);
        expect(firstCircuit, isNotNull);

        // Trigger rebuild with a new list instance holding the same wire
        updateTree(() {});
        await tester.pump();

        expect(secondCircuit, isNotNull);
        expect(identical(firstCircuit, secondCircuit), isTrue);
        expect(firstCircuit!.isDisposed, isFalse);
      },
    );

    testWidgets(
      'in-place mutation of the same mutable wires list triggers recompilation',
      (tester) async {
        var disposedV1 = false;
        final wireV1 = Wire<_RepositoryA>(
          () => const _RepositoryA('v1'),
          onDispose: (_) => disposedV1 = true,
        );
        final wireV2 = Wire<_RepositoryA>(() => const _RepositoryA('v2'));
        final mutableWires = <CircuitWire>[wireV1];
        late StateSetter updateTree;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: .ltr,
                child: CircuitProvider(
                  wires: mutableWires,
                  builder: (context, state) => switch (state) {
                    CircuitReady(:final circuit) => Text(
                      'Ready: ${circuit.get<_RepositoryA>().name}',
                    ),
                    CircuitBuilding() => const Text('Building'),
                    CircuitFailure() => const Text('Failure'),
                  },
                ),
              );
            },
          ),
        );

        await tester.pump();
        expect(find.text('Ready: v1'), findsOneWidget);
        expect(disposedV1, isFalse);

        // Mutate the exact same List reference in place.
        updateTree(() {
          mutableWires[0] = wireV2;
        });
        await tester.pumpAndSettle();

        expect(find.text('Ready: v2'), findsOneWidget);
        expect(disposedV1, isTrue);
      },
    );

    testWidgets(
      'two circuits sharing the same Wire recipe own distinct instances and isolate disposal',
      (tester) async {
        var createdCount = 0;
        final disposedInstances = <_RepositoryA>[];
        final sharedWire = Wire<_RepositoryA>(
          () => _RepositoryA('instance_${++createdCount}'),
          onDispose: disposedInstances.add,
        );

        Circuit? rootCircuit;
        Circuit? childCircuit;
        var showChild = true;
        late StateSetter updateTree;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: .ltr,
                child: CircuitProvider(
                  wires: [sharedWire],
                  builder: (context, rootState) => switch (rootState) {
                    CircuitReady(:final circuit) => () {
                      rootCircuit = circuit;
                      final rootInstance = circuit.get<_RepositoryA>();
                      if (!showChild) {
                        return Text('Root: ${rootInstance.name}');
                      }
                      return CircuitProvider(
                        wires: [sharedWire],
                        builder: (context, childState) => switch (childState) {
                          CircuitReady(circuit: final inner) => () {
                            childCircuit = inner;
                            final childInstance = inner.get<_RepositoryA>();
                            return Text(
                              'Root: ${rootInstance.name}, Child: ${childInstance.name}',
                            );
                          }(),
                          _ => const Text('Child Loading'),
                        },
                      );
                    }(),
                    _ => const Text('Root Loading'),
                  },
                ),
              );
            },
          ),
        );

        await tester.pumpAndSettle();
        expect(rootCircuit, isNotNull);
        expect(childCircuit, isNotNull);

        final rootInstance = rootCircuit!.get<_RepositoryA>();
        final childInstance = childCircuit!.get<_RepositoryA>();
        expect(identical(rootInstance, childInstance), isFalse);
        expect(rootInstance.name, equals('instance_1'));
        expect(childInstance.name, equals('instance_2'));

        // Unmounting only the child must not dispose the root instance.
        updateTree(() {
          showChild = false;
        });
        await tester.pumpAndSettle();

        expect(childCircuit!.isDisposed, isTrue);
        expect(rootCircuit!.isDisposed, isFalse);
        expect(disposedInstances, equals([childInstance]));

        await tester.pumpWidget(const SizedBox());
        expect(rootCircuit!.isDisposed, isTrue);
        expect(disposedInstances, equals([childInstance, rootInstance]));
      },
    );

    testWidgets(
      'reports disposal errors via FlutterError.onError on unmount, wires update, and superseded build',
      (tester) async {
        final previousOnError = FlutterError.onError;
        final reported = <FlutterErrorDetails>[];
        addTearDown(() => FlutterError.onError = previousOnError);

        // Restore FlutterError.onError before assertions so test failures
        // don't trip flutter_test's overridden-handler assertion.
        Future<void> captureDisposalErrors(
          Future<void> Function() action,
        ) async {
          FlutterError.onError = reported.add;
          try {
            await action();
          } finally {
            FlutterError.onError = previousOnError;
          }
        }

        final unmountError = StateError('unmount dispose boom');
        final updateError = StateError('update dispose boom');
        final supersededError = StateError('superseded dispose boom');

        // 1. Throwing on wires update.
        final wireV1 = Wire<_RepositoryA>(
          () => const _RepositoryA('v1'),
          onDispose: (_) => throw updateError,
        );
        final wireV2 = Wire<_RepositoryA>(
          () => const _RepositoryA('v2'),
          onDispose: (_) => throw unmountError,
        );

        var activeWires = <CircuitWire>[wireV1];
        late StateSetter updateTree;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: .ltr,
                child: CircuitProvider(
                  wires: activeWires,
                  builder: (context, state) => switch (state) {
                    CircuitReady(:final circuit) => Text(
                      'Ready: ${circuit.get<_RepositoryA>().name}',
                    ),
                    _ => const Text('Pending'),
                  },
                ),
              );
            },
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Ready: v1'), findsOneWidget);

        await captureDisposalErrors(() async {
          updateTree(() {
            activeWires = [wireV2];
          });
          await tester.pumpAndSettle();
        });
        expect(find.text('Ready: v2'), findsOneWidget);
        expect(reported, hasLength(1));
        expect(reported.last.library, equals('circuitry_flutter'));
        expect(
          reported.last.exception,
          isA<DisposalException>().having(
            (e) => e.errors,
            'errors',
            equals([updateError]),
          ),
        );

        // 2. Throwing on unmount.
        await captureDisposalErrors(() async {
          await tester.pumpWidget(const SizedBox());
          await tester.pump(Duration.zero);
        });
        expect(reported, hasLength(2));
        expect(reported.last.library, equals('circuitry_flutter'));
        expect(
          reported.last.exception,
          isA<DisposalException>().having(
            (e) => e.errors,
            'errors',
            equals([unmountError]),
          ),
        );

        // 3. Throwing on superseded in-flight compilation cancellation.
        final staleCompleter = Completer<String>();
        final staleWire = AsyncWire<String>(
          () => staleCompleter.future,
          onDispose: (_) => throw supersededError,
        );
        final replacementWire = Wire<_RepositoryA>(
          () => const _RepositoryA('replacement'),
        );
        activeWires = [staleWire];

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: .ltr,
                child: CircuitProvider(
                  wires: activeWires,
                  builder: (context, state) => switch (state) {
                    CircuitReady(:final circuit) => Text(
                      'Ready: ${circuit.get<_RepositoryA>().name}',
                    ),
                    _ => const Text('Pending'),
                  },
                ),
              );
            },
          ),
        );
        expect(find.text('Pending'), findsOneWidget);

        updateTree(() {
          activeWires = [replacementWire];
        });
        await tester.pumpAndSettle();
        expect(find.text('Ready: replacement'), findsOneWidget);

        await captureDisposalErrors(() async {
          staleCompleter.complete('late_value');
          await tester.pump(Duration.zero);
        });

        expect(reported, hasLength(3));
        expect(reported.last.library, equals('circuitry_flutter'));
        expect(
          reported.last.exception,
          isA<DisposalException>().having(
            (e) => e.errors,
            'errors',
            equals([supersededError]),
          ),
        );
      },
    );
  });

  group('CircuitProvider Failure State', () {
    testWidgets(
      'transitions to CircuitFailure when missing dependency is detected',
      (tester) async {
        final wireB = Wire.takes<_RepositoryA>().to<_RepositoryB>(
          _RepositoryB.new,
        );

        CircuitState? capturedState;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider(
              wires: [wireB], // Missing _RepositoryA wire
              builder: (context, state) {
                capturedState = state;
                return switch (state) {
                  CircuitFailure(:final error) => Text(
                    'Error: ${error.runtimeType}',
                  ),
                  CircuitReady() => const Text('Ready'),
                  CircuitBuilding() => const Text('Building'),
                };
              },
            ),
          ),
        );

        await tester.pump();

        expect(find.text('Error: MissingWireException'), findsOneWidget);
        expect(capturedState, isA<CircuitFailure>());
        final failure = capturedState as CircuitFailure;
        expect(failure.error, isA<MissingWireException>());
      },
    );

    testWidgets(
      'transitions to CircuitFailure when duplicate wire keys are registered',
      (tester) async {
        final wire1 = Wire<String>(() => 'first');
        final wire2 = Wire<String>(() => 'second');

        CircuitState? capturedState;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider(
              wires: [wire1, wire2],
              builder: (context, state) {
                capturedState = state;
                return switch (state) {
                  CircuitFailure(:final error) => Text(
                    'Error: ${error.runtimeType}',
                  ),
                  CircuitReady() => const Text('Ready'),
                  CircuitBuilding() => const Text('Building'),
                };
              },
            ),
          ),
        );

        await tester.pump();

        expect(find.text('Error: DuplicateWireException'), findsOneWidget);
        expect(capturedState, isA<CircuitFailure>());
        final failure = capturedState as CircuitFailure;
        expect(failure.error, isA<DuplicateWireException>());
      },
    );

    testWidgets(
      'transitions to CircuitFailure when circular dependency is detected',
      (tester) async {
        // Create cyclic wires: A depends on B, B depends on A
        final wireA = Wire.takes<_RepositoryB>().to<_RepositoryA>(
          (_) => const _RepositoryA(),
        );
        final wireB = Wire.takes<_RepositoryA>().to<_RepositoryB>(
          _RepositoryB.new,
        );

        CircuitState? capturedState;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider(
              wires: [wireA, wireB],
              builder: (context, state) {
                capturedState = state;
                return switch (state) {
                  CircuitFailure(:final error) => Text(
                    'Error: ${error.runtimeType}',
                  ),
                  CircuitReady() => const Text('Ready'),
                  CircuitBuilding() => const Text('Building'),
                };
              },
            ),
          ),
        );

        await tester.pump();

        expect(find.text('Error: CircularDependencyException'), findsOneWidget);
        expect(capturedState, isA<CircuitFailure>());
        final failure = capturedState as CircuitFailure;
        expect(failure.error, isA<CircularDependencyException>());
      },
    );

    testWidgets('transitions to CircuitFailure when AsyncWire factory throws', (
      tester,
    ) async {
      final failingWire = AsyncWire<String>(
        () async => throw StateError('database connection refused'),
      );

      CircuitState? capturedState;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: CircuitProvider(
            wires: [failingWire],
            builder: (context, state) {
              capturedState = state;
              return switch (state) {
                CircuitFailure(:final error) => Text('Error: $error'),
                CircuitReady() => const Text('Ready'),
                CircuitBuilding() => const Text('Building'),
              };
            },
          ),
        ),
      );

      await tester.pump();

      expect(
        find.textContaining('Error: AsyncInitializationException:'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Bad state: database connection refused'),
        findsOneWidget,
      );
      expect(capturedState, isA<CircuitFailure>());
      final failure = capturedState as CircuitFailure;
      expect(failure.error, isA<AsyncInitializationException>());
      final initError = failure.error as AsyncInitializationException;
      expect(initError.keys, equals([(String, null)]));
      expect(initError.errors, hasLength(1));
      expect(initError.errors.single, isA<StateError>());
    });

    testWidgets(
      'CircuitProvider.maybeOf returns null and of throws in building/failure states',
      (tester) async {
        final failingWire = AsyncWire<String>(
          () async => throw StateError('fail'),
        );

        Circuit? maybeCircuitDuringFailure;
        Object? thrownErrorDuringFailure;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider(
              wires: [failingWire],
              builder: (context, state) {
                if (state is CircuitFailure) {
                  maybeCircuitDuringFailure = CircuitProvider.maybeOf(context);
                  try {
                    CircuitProvider.of(context);
                  } catch (e) {
                    thrownErrorDuringFailure = e;
                  }
                  return const Text('Handled Failure');
                }
                return const Text('Pending');
              },
            ),
          ),
        );

        await tester.pump();

        expect(find.text('Handled Failure'), findsOneWidget);
        expect(maybeCircuitDuringFailure, isNull);
        expect(thrownErrorDuringFailure, isA<StateError>());
      },
    );
  });

  group('CircuitProvider of(context) and maybeOf(context) Accessors', () {
    testWidgets(
      'retrieves active circuit in builder and across deeply nested descendants',
      (tester) async {
        final wireA = Wire<_RepositoryA>(() => const _RepositoryA('vault_db'));
        Circuit? inheritedCircuit;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider(
              wires: [wireA],
              builder: (context, state) => switch (state) {
                CircuitReady() => Builder(
                  builder: (childContext) {
                    inheritedCircuit = CircuitProvider.of(childContext);
                    return Text(
                      'Value: ${inheritedCircuit!.get<_RepositoryA>().name}',
                    );
                  },
                ),
                _ => const Text('Loading'),
              },
            ),
          ),
        );

        await tester.pump();

        expect(find.text('Value: vault_db'), findsOneWidget);
        expect(inheritedCircuit, isNotNull);
        expect(inheritedCircuit!.get<_RepositoryA>().name, equals('vault_db'));
      },
    );

    testWidgets(
      'maybeOf returns null and of throws StateError when outside CircuitProvider',
      (tester) async {
        Circuit? maybeCircuit;
        Object? thrownError;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Builder(
              builder: (context) {
                maybeCircuit = CircuitProvider.maybeOf(context);
                try {
                  CircuitProvider.of(context);
                } catch (e) {
                  thrownError = e;
                }
                return const Text('Isolated');
              },
            ),
          ),
        );

        expect(find.text('Isolated'), findsOneWidget);
        expect(maybeCircuit, isNull);
        expect(thrownError, isA<StateError>());
        expect(
          (thrownError as StateError).message,
          contains('No CircuitProvider found in context'),
        );
      },
    );

    testWidgets(
      'CircuitProvider.of throws distinct messages for absent, building, and failure (untagged and tagged)',
      (tester) async {
        String captureError(BuildContext context, {Enum? tag}) {
          try {
            CircuitProvider.of(context, tag: tag);
          } on StateError catch (error) {
            return error.message;
          }
          fail('Expected StateError for tag: $tag');
        }

        late final String untaggedAbsent;
        late final String taggedAbsent;
        await tester.pumpWidget(
          Directionality(
            textDirection: .ltr,
            child: Builder(
              builder: (context) {
                untaggedAbsent = captureError(context);
                taggedAbsent = captureError(context, tag: _TestScope.global);
                return const SizedBox();
              },
            ),
          ),
        );

        final completer = Completer<String>();
        final asyncWire = AsyncWire<String>(() => completer.future);
        String? untaggedBuilding;
        String? taggedBuilding;
        String? untaggedFailure;
        String? taggedFailure;

        await tester.pumpWidget(
          Directionality(
            textDirection: .ltr,
            child: CircuitProvider(
              tag: _TestScope.global,
              wires: [asyncWire],
              builder: (context, state) {
                switch (state) {
                  case CircuitBuilding():
                    untaggedBuilding = captureError(context);
                    taggedBuilding = captureError(
                      context,
                      tag: _TestScope.global,
                    );
                  case CircuitFailure():
                    untaggedFailure = captureError(context);
                    taggedFailure = captureError(
                      context,
                      tag: _TestScope.global,
                    );
                  case CircuitReady():
                    break;
                }
                return const SizedBox();
              },
            ),
          ),
        );

        completer.completeError(StateError('init boom'));
        await tester.pumpAndSettle();

        expect(
          untaggedAbsent,
          equals(
            'No CircuitProvider found in context. Ensure that CircuitProvider '
            'or CircuitProvider.value wraps this widget tree.',
          ),
        );
        expect(
          untaggedBuilding,
          equals(
            'The nearest CircuitProvider is still building and not yet ready.',
          ),
        );
        expect(
          untaggedFailure,
          startsWith('The nearest CircuitProvider failed to build: '),
        );
        expect(untaggedFailure, contains('init boom'));
        expect({
          untaggedAbsent,
          untaggedBuilding,
          untaggedFailure,
        }, hasLength(3));

        expect(
          taggedAbsent,
          equals(
            'No CircuitProvider found with tag _TestScope.global in context.',
          ),
        );
        expect(
          taggedBuilding,
          equals(
            'CircuitProvider with tag _TestScope.global is still building '
            'and not yet ready.',
          ),
        );
        expect(
          taggedFailure,
          startsWith(
            'CircuitProvider with tag _TestScope.global failed to build: ',
          ),
        );
        expect(taggedFailure, contains('init boom'));
        expect({taggedAbsent, taggedBuilding, taggedFailure}, hasLength(3));
      },
    );
  });

  group('CircuitProvider.value Synchronous Injection', () {
    testWidgets(
      'immediately provides circuit without async compilation delay',
      (tester) async {
        final circuit = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('prebuilt')),
        ]);
        addTearDown(circuit.dispose);

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider.value(
              value: circuit,
              child: Builder(
                builder: (context) {
                  final c = CircuitProvider.of(context);
                  return Text('Resolved: ${c.get<_RepositoryA>().name}');
                },
              ),
            ),
          ),
        );

        // Does not require pump/await: available on frame 1
        expect(find.text('Resolved: prebuilt'), findsOneWidget);
      },
    );

    testWidgets(
      'unmounting CircuitProvider.value does NOT dispose the injected circuit',
      (tester) async {
        final circuit = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('keep_alive')),
        ]);
        addTearDown(circuit.dispose);

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider.value(
              value: circuit,
              child: const Text('Alive'),
            ),
          ),
        );

        expect(find.text('Alive'), findsOneWidget);
        expect(circuit.isDisposed, isFalse);

        // Unmount
        await tester.pumpWidget(const SizedBox());

        // Value provider does not own circuit: must remain active
        expect(circuit.isDisposed, isFalse);
        expect(circuit.get<_RepositoryA>().name, equals('keep_alive'));
      },
    );

    testWidgets(
      'updates descendants when value changes without disposing old circuit',
      (tester) async {
        final circuit1 = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('first_value')),
        ]);
        final circuit2 = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('second_value')),
        ]);
        addTearDown(() async {
          await circuit1.dispose();
          await circuit2.dispose();
        });

        var activeCircuit = circuit1;
        late StateSetter updateTree;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: TextDirection.ltr,
                child: CircuitProvider.value(
                  value: activeCircuit,
                  child: Builder(
                    builder: (childContext) {
                      final c = CircuitProvider.of(childContext);
                      return Text('Active: ${c.get<_RepositoryA>().name}');
                    },
                  ),
                ),
              );
            },
          ),
        );

        expect(find.text('Active: first_value'), findsOneWidget);

        // Switch to circuit2
        updateTree(() {
          activeCircuit = circuit2;
        });
        await tester.pump();

        expect(find.text('Active: second_value'), findsOneWidget);
        expect(circuit1.isDisposed, isFalse);
        expect(circuit2.isDisposed, isFalse);
      },
    );
  });

  group('Example App Composition Root Integration', () {
    testWidgets(
      'displays splash screen on initial frame and transitions to main content',
      (tester) async {
        final completer = Completer<String>();
        final asyncWire = AsyncWire<String>(() => completer.future);

        await tester.pumpWidget(
          WidgetsApp(
            color: const Color(0xFF000000),
            builder: (context, _) => CircuitProvider(
              wires: [asyncWire],
              builder: (context, state) => switch (state) {
                CircuitReady(:final circuit) => Text(
                  'Ready: ${circuit.get<String>()}',
                  textDirection: TextDirection.ltr,
                ),
                CircuitBuilding() => const Text(
                  'Splash Loading',
                  textDirection: TextDirection.ltr,
                ),
                CircuitFailure() => const Text(
                  'Error',
                  textDirection: TextDirection.ltr,
                ),
              },
            ),
          ),
        );

        expect(find.text('Splash Loading'), findsOneWidget);

        completer.complete('app_initialized');
        await tester.pumpAndSettle();

        expect(find.text('Ready: app_initialized'), findsOneWidget);
      },
    );

    testWidgets('displays error screen when circuit compilation fails', (
      tester,
    ) async {
      final failingWire = AsyncWire<String>(
        () async => throw StateError('disk corruption'),
      );

      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xFF000000),
          builder: (context, _) => CircuitProvider(
            wires: [failingWire],
            builder: (context, state) => switch (state) {
              CircuitReady() => const Text(
                'Ready',
                textDirection: TextDirection.ltr,
              ),
              CircuitBuilding() => const Text(
                'Loading',
                textDirection: TextDirection.ltr,
              ),
              CircuitFailure(:final error) => Text(
                'Failed: $error',
                textDirection: TextDirection.ltr,
              ),
            },
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(
        find.textContaining('Failed: AsyncInitializationException:'),
        findsOneWidget,
      );
      expect(find.textContaining('Bad state: disk corruption'), findsOneWidget);
    });
  });

  group('Taggable CircuitProvider with Scoped Ambient Registry', () {
    testWidgets(
      'retrieves nearest circuit when tag is omitted across nested providers',
      (tester) async {
        final globalWire = Wire<_RepositoryA>(
          () => const _RepositoryA('global_val'),
        );
        final featureWire = Wire<_RepositoryA>(
          () => const _RepositoryA('feature_val'),
        );

        String? nearestValue;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider(
              tag: _TestScope.global,
              wires: [globalWire],
              builder: (context, globalState) => switch (globalState) {
                CircuitReady() => CircuitProvider(
                  tag: _TestScope.feature,
                  wires: [featureWire],
                  builder: (context, featureState) => switch (featureState) {
                    CircuitReady() => Builder(
                      builder: (childContext) {
                        nearestValue = CircuitProvider.of(childContext)
                            .get<_RepositoryA>()
                            .name;
                        return Text('Nearest: $nearestValue');
                      },
                    ),
                    _ => const SizedBox(),
                  },
                ),
                _ => const SizedBox(),
              },
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.text('Nearest: feature_val'), findsOneWidget);
        expect(nearestValue, equals('feature_val'));
      },
    );

    testWidgets(
      'retrieves tagged ancestor circuits across nested CircuitProvider hierarchies in O(1)',
      (tester) async {
        final globalWire = Wire<_RepositoryA>(
          () => const _RepositoryA('global_repo'),
        );
        final featureWire = Wire<_RepositoryB>(
          () => const _RepositoryB(_RepositoryA('feature_repo')),
        );

        Circuit? resolvedGlobal;
        Circuit? resolvedFeature;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider(
              tag: _TestScope.global,
              wires: [globalWire],
              builder: (context, globalState) => switch (globalState) {
                CircuitReady() => CircuitProvider(
                  tag: _TestScope.feature,
                  wires: [featureWire],
                  builder: (context, featureState) => switch (featureState) {
                    CircuitReady() => Builder(
                      builder: (childContext) {
                        resolvedGlobal = CircuitProvider.of(
                          childContext,
                          tag: _TestScope.global,
                        );
                        resolvedFeature = CircuitProvider.of(
                          childContext,
                          tag: _TestScope.feature,
                        );
                        return Text(
                          'G: ${resolvedGlobal!.get<_RepositoryA>().name}, '
                          'F: ${resolvedFeature!.get<_RepositoryB>().a.name}',
                        );
                      },
                    ),
                    _ => const SizedBox(),
                  },
                ),
                _ => const SizedBox(),
              },
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.text('G: global_repo, F: feature_repo'), findsOneWidget);
        expect(resolvedGlobal, isNotNull);
        expect(resolvedFeature, isNotNull);
        expect(resolvedGlobal!.get<_RepositoryA>().name, equals('global_repo'));
        expect(
          resolvedFeature!.get<_RepositoryB>().a.name,
          equals('feature_repo'),
        );
      },
    );

    testWidgets(
      'propagates tagged circuits across intermediate untagged CircuitProvider',
      (tester) async {
        final rootWire = Wire<_RepositoryA>(
          () => const _RepositoryA('root_service'),
        );
        final intermediateWire = Wire<_RepositoryB>(
          () => const _RepositoryB(_RepositoryA('intermediate_service')),
        );
        final leafWire = Wire<String>(() => 'leaf_service');

        Circuit? retrievedRoot;
        Circuit? retrievedLeaf;
        Circuit? retrievedNearest;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider(
              tag: _TestScope.global,
              wires: [rootWire],
              builder: (context, rootState) => switch (rootState) {
                CircuitReady() => CircuitProvider(
                  // Untagged intermediate provider
                  wires: [intermediateWire],
                  builder: (context, interState) => switch (interState) {
                    CircuitReady() => CircuitProvider(
                      tag: _TestScope.child,
                      wires: [leafWire],
                      builder: (context, leafState) => switch (leafState) {
                        CircuitReady() => Builder(
                          builder: (leafContext) {
                            retrievedRoot = CircuitProvider.of(
                              leafContext,
                              tag: _TestScope.global,
                            );
                            retrievedLeaf = CircuitProvider.of(
                              leafContext,
                              tag: _TestScope.child,
                            );
                            retrievedNearest = CircuitProvider.of(leafContext);
                            return Text(
                              'Root: ${retrievedRoot!.get<_RepositoryA>().name}, '
                              'Leaf: ${retrievedLeaf!.get<String>()}, '
                              'Nearest: ${retrievedNearest!.get<String>()}',
                            );
                          },
                        ),
                        _ => const SizedBox(),
                      },
                    ),
                    _ => const SizedBox(),
                  },
                ),
                _ => const SizedBox(),
              },
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(
          find.text(
            'Root: root_service, Leaf: leaf_service, Nearest: leaf_service',
          ),
          findsOneWidget,
        );
        expect(retrievedRoot!.get<_RepositoryA>().name, equals('root_service'));
        expect(retrievedLeaf!.get<String>(), equals('leaf_service'));
        expect(retrievedNearest!.get<String>(), equals('leaf_service'));
      },
    );

    testWidgets('supports tagged scoped retrieval with CircuitProvider.value', (
      tester,
    ) async {
      final circuit1 = await Circuit.build([
        Wire<_RepositoryA>(() => const _RepositoryA('val_global')),
      ]);
      final circuit2 = await Circuit.build([
        Wire<_RepositoryA>(() => const _RepositoryA('val_feature')),
      ]);
      addTearDown(() async {
        await circuit1.dispose();
        await circuit2.dispose();
      });

      Circuit? foundGlobal;
      Circuit? foundFeature;
      Circuit? foundNearest;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: CircuitProvider.value(
            tag: _TestScope.global,
            value: circuit1,
            child: CircuitProvider.value(
              tag: _TestScope.feature,
              value: circuit2,
              child: Builder(
                builder: (context) {
                  foundGlobal = CircuitProvider.of(
                    context,
                    tag: _TestScope.global,
                  );
                  foundFeature = CircuitProvider.of(
                    context,
                    tag: _TestScope.feature,
                  );
                  foundNearest = CircuitProvider.of(context);
                  return Text(
                    'Global: ${foundGlobal!.get<_RepositoryA>().name}, '
                    'Feature: ${foundFeature!.get<_RepositoryA>().name}',
                  );
                },
              ),
            ),
          ),
        ),
      );

      expect(
        find.text('Global: val_global, Feature: val_feature'),
        findsOneWidget,
      );
      expect(foundGlobal, equals(circuit1));
      expect(foundFeature, equals(circuit2));
      expect(foundNearest, equals(circuit2));
    });

    testWidgets(
      'missing tag returns null in maybeOf and throws StateError in of',
      (tester) async {
        final circuit = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('present')),
        ]);
        addTearDown(circuit.dispose);

        Circuit? missingResult;
        Object? thrownError;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider.value(
              tag: _TestScope.global,
              value: circuit,
              child: Builder(
                builder: (context) {
                  missingResult = CircuitProvider.maybeOf(
                    context,
                    tag: _TestScope.unused,
                  );
                  try {
                    CircuitProvider.of(context, tag: _TestScope.unused);
                  } catch (e) {
                    thrownError = e;
                  }
                  return const Text('Done');
                },
              ),
            ),
          ),
        );

        expect(find.text('Done'), findsOneWidget);
        expect(missingResult, isNull);
        expect(thrownError, isA<StateError>());
        expect(
          (thrownError as StateError).message,
          equals(
            'No CircuitProvider found with tag _TestScope.unused in context.',
          ),
        );
      },
    );

    testWidgets(
      'context outside any CircuitProvider throws descriptive StateError when tag is requested',
      (tester) async {
        Circuit? missingResult;
        Object? thrownError;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Builder(
              builder: (context) {
                missingResult = CircuitProvider.maybeOf(
                  context,
                  tag: _TestScope.global,
                );
                try {
                  CircuitProvider.of(context, tag: _TestScope.global);
                } catch (e) {
                  thrownError = e;
                }
                return const Text('Isolated Tag');
              },
            ),
          ),
        );

        expect(find.text('Isolated Tag'), findsOneWidget);
        expect(missingResult, isNull);
        expect(thrownError, isA<StateError>());
        expect(
          (thrownError as StateError).message,
          equals(
            'No CircuitProvider found with tag _TestScope.global in context.',
          ),
        );
      },
    );

    testWidgets(
      'lexical shadowing: nearer ancestor tag shadows outer ancestor with same tag',
      (tester) async {
        final outerCircuit = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('outer_shadow')),
        ]);
        final innerCircuit = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('inner_shadow')),
        ]);
        addTearDown(() async {
          await outerCircuit.dispose();
          await innerCircuit.dispose();
        });

        Circuit? resolvedCircuit;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider.value(
              tag: _TestScope.shared,
              value: outerCircuit,
              child: CircuitProvider.value(
                tag: _TestScope.shared,
                value: innerCircuit,
                child: Builder(
                  builder: (context) {
                    resolvedCircuit = CircuitProvider.of(
                      context,
                      tag: _TestScope.shared,
                    );
                    return Text(
                      'Shadowed: ${resolvedCircuit!.get<_RepositoryA>().name}',
                    );
                  },
                ),
              ),
            ),
          ),
        );

        expect(find.text('Shadowed: inner_shadow'), findsOneWidget);
        expect(resolvedCircuit, equals(innerCircuit));
        expect(resolvedCircuit, isNot(equals(outerCircuit)));
      },
    );

    testWidgets(
      'same-tag lexical shadowing hides outer circuit during CircuitBuilding and CircuitFailure',
      (tester) async {
        final outerCircuit = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('outer_secret')),
        ]);
        addTearDown(outerCircuit.dispose);

        final completer = Completer<String>();
        final innerWire = AsyncWire<String>(() => completer.future);

        Circuit? maybeDuringBuilding;
        Object? errorDuringBuilding;
        Circuit? maybeDuringFailure;
        Object? errorDuringFailure;

        await tester.pumpWidget(
          Directionality(
            textDirection: .ltr,
            child: CircuitProvider.value(
              tag: _TestScope.shared,
              value: outerCircuit,
              child: CircuitProvider(
                tag: _TestScope.shared,
                wires: [innerWire],
                builder: (context, state) {
                  switch (state) {
                    case CircuitBuilding():
                      maybeDuringBuilding = CircuitProvider.maybeOf(
                        context,
                        tag: _TestScope.shared,
                      );
                      try {
                        CircuitProvider.of(context, tag: _TestScope.shared);
                      } on StateError catch (error) {
                        errorDuringBuilding = error;
                      }
                    case CircuitFailure():
                      maybeDuringFailure = CircuitProvider.maybeOf(
                        context,
                        tag: _TestScope.shared,
                      );
                      try {
                        CircuitProvider.of(context, tag: _TestScope.shared);
                      } on StateError catch (error) {
                        errorDuringFailure = error;
                      }
                    case CircuitReady():
                      break;
                  }
                  return const SizedBox();
                },
              ),
            ),
          ),
        );

        expect(maybeDuringBuilding, isNull);
        expect(
          errorDuringBuilding,
          isA<StateError>().having(
            (e) => e.message,
            'message',
            equals(
              'CircuitProvider with tag _TestScope.shared is still building '
              'and not yet ready.',
            ),
          ),
        );

        completer.completeError(StateError('shadowed failure'));
        await tester.pumpAndSettle();

        expect(maybeDuringFailure, isNull);
        expect(
          errorDuringFailure,
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(
              startsWith(
                'CircuitProvider with tag _TestScope.shared failed to build: ',
              ),
              contains('shadowed failure'),
            ),
          ),
        );
      },
    );

    testWidgets(
      'InheritedModel isolates per-tag rebuilds when a nested feature transitions or recompiles',
      (tester) async {
        final globalCircuit = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('global_only')),
        ]);
        addTearDown(globalCircuit.dispose);

        var globalBuildCount = 0;
        var featureBuildCount = 0;
        final featureCompleter1 = Completer<String>();
        final featureCompleter2 = Completer<String>();

        var featureWires = <CircuitWire>[
          AsyncWire<String>(() => featureCompleter1.future),
        ];
        late StateSetter updateTree;

        // Reuse the same child instances so only InheritedModel triggers rebuilds.
        final descendants = Row(
          children: [
            Builder(
              builder: (context) {
                globalBuildCount++;
                final global = CircuitProvider.of(
                  context,
                  tag: _TestScope.global,
                );
                return Text('G: ${global.get<_RepositoryA>().name}');
              },
            ),
            Builder(
              builder: (context) {
                featureBuildCount++;
                final feature = CircuitProvider.maybeOf(
                  context,
                  tag: _TestScope.feature,
                );
                return Text('F: ${feature?.get<String>() ?? 'pending'}');
              },
            ),
          ],
        );

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: .ltr,
                child: CircuitProvider.value(
                  tag: _TestScope.global,
                  value: globalCircuit,
                  child: CircuitProvider(
                    tag: _TestScope.feature,
                    wires: featureWires,
                    builder: (context, state) => descendants,
                  ),
                ),
              );
            },
          ),
        );

        expect(globalBuildCount, equals(1));
        expect(featureBuildCount, equals(1));
        expect(find.text('F: pending'), findsOneWidget);

        // Building -> Ready for feature tag must NOT rebuild global consumer.
        featureCompleter1.complete('v1');
        await tester.pumpAndSettle();
        expect(find.text('F: v1'), findsOneWidget);
        expect(globalBuildCount, equals(1));
        expect(featureBuildCount, equals(2));

        // Recompiling feature tag (Ready -> Building -> Ready) must NOT rebuild global consumer.
        updateTree(() {
          featureWires = [AsyncWire<String>(() => featureCompleter2.future)];
        });
        await tester.pump();
        expect(find.text('F: pending'), findsOneWidget);
        expect(globalBuildCount, equals(1));
        expect(featureBuildCount, equals(3));

        featureCompleter2.complete('v2');
        await tester.pumpAndSettle();
        expect(find.text('F: v2'), findsOneWidget);
        expect(globalBuildCount, equals(1));
        expect(featureBuildCount, equals(4));
      },
    );

    testWidgets(
      'sibling subtrees maintain isolated scoped registries without leaking',
      (tester) async {
        final globalCircuit = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('root_val')),
        ]);
        final branchACircuit = await Circuit.build([
          Wire<String>(() => 'branch_a_val'),
        ]);
        final branchBCircuit = await Circuit.build([
          Wire<String>(() => 'branch_b_val'),
        ]);
        addTearDown(() async {
          await globalCircuit.dispose();
          await branchACircuit.dispose();
          await branchBCircuit.dispose();
        });

        Circuit? aSeesGlobal;
        Circuit? aSeesA;
        Circuit? aSeesB;
        Object? aThrowsForB;

        Circuit? bSeesGlobal;
        Circuit? bSeesB;
        Circuit? bSeesA;
        Object? bThrowsForA;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider.value(
              tag: _TestScope.global,
              value: globalCircuit,
              child: Row(
                children: [
                  CircuitProvider.value(
                    tag: _BranchScope.branchA,
                    value: branchACircuit,
                    child: Builder(
                      builder: (context) {
                        aSeesGlobal = CircuitProvider.of(
                          context,
                          tag: _TestScope.global,
                        );
                        aSeesA = CircuitProvider.of(
                          context,
                          tag: _BranchScope.branchA,
                        );
                        aSeesB = CircuitProvider.maybeOf(
                          context,
                          tag: _BranchScope.branchB,
                        );
                        try {
                          CircuitProvider.of(
                            context,
                            tag: _BranchScope.branchB,
                          );
                        } catch (e) {
                          aThrowsForB = e;
                        }
                        return const Text('BranchA');
                      },
                    ),
                  ),
                  CircuitProvider.value(
                    tag: _BranchScope.branchB,
                    value: branchBCircuit,
                    child: Builder(
                      builder: (context) {
                        bSeesGlobal = CircuitProvider.of(
                          context,
                          tag: _TestScope.global,
                        );
                        bSeesB = CircuitProvider.of(
                          context,
                          tag: _BranchScope.branchB,
                        );
                        bSeesA = CircuitProvider.maybeOf(
                          context,
                          tag: _BranchScope.branchA,
                        );
                        try {
                          CircuitProvider.of(
                            context,
                            tag: _BranchScope.branchA,
                          );
                        } catch (e) {
                          bThrowsForA = e;
                        }
                        return const Text('BranchB');
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.text('BranchA'), findsOneWidget);
        expect(find.text('BranchB'), findsOneWidget);

        expect(aSeesGlobal, equals(globalCircuit));
        expect(aSeesA, equals(branchACircuit));
        expect(aSeesB, isNull);
        expect(aThrowsForB, isA<StateError>());

        expect(bSeesGlobal, equals(globalCircuit));
        expect(bSeesB, equals(branchBCircuit));
        expect(bSeesA, isNull);
        expect(bThrowsForA, isA<StateError>());
      },
    );

    testWidgets(
      'reactive rebuild: descendant listening to tagged ancestor circuit rebuilds when ancestor circuit changes',
      (tester) async {
        final circuitV1 = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('ancestor_v1')),
        ]);
        final circuitV2 = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('ancestor_v2')),
        ]);
        final featureCircuit = await Circuit.build([
          Wire<String>(() => 'feature_constant'),
        ]);
        addTearDown(() async {
          await circuitV1.dispose();
          await circuitV2.dispose();
          await featureCircuit.dispose();
        });

        var activeRootCircuit = circuitV1;
        late StateSetter updateTree;
        var buildCount = 0;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: TextDirection.ltr,
                child: CircuitProvider.value(
                  tag: _TestScope.global,
                  value: activeRootCircuit,
                  child: CircuitProvider.value(
                    tag: _TestScope.feature,
                    value: featureCircuit,
                    child: Builder(
                      builder: (childContext) {
                        buildCount++;
                        final global = CircuitProvider.of(
                          childContext,
                          tag: _TestScope.global,
                        );
                        return Text(
                          'Observed: ${global.get<_RepositoryA>().name}',
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        );

        expect(find.text('Observed: ancestor_v1'), findsOneWidget);
        expect(buildCount, equals(1));

        // Update ancestor circuit from v1 to v2
        updateTree(() {
          activeRootCircuit = circuitV2;
        });
        await tester.pump();

        expect(find.text('Observed: ancestor_v2'), findsOneWidget);
        expect(buildCount, equals(2));
      },
    );

    testWidgets(
      'child in CircuitBuilding state can access ancestor tagged circuit in builder',
      (tester) async {
        final rootCircuit = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('root_in_building')),
        ]);
        addTearDown(rootCircuit.dispose);

        final completer = Completer<String>();
        final asyncFeatureWire = AsyncWire<String>(() => completer.future);

        Circuit? capturedRootDuringBuilding;
        Circuit? capturedFeatureDuringBuilding;
        Circuit? capturedRootAfterReady;
        Circuit? capturedFeatureAfterReady;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider.value(
              tag: _TestScope.global,
              value: rootCircuit,
              child: CircuitProvider(
                tag: _TestScope.feature,
                wires: [asyncFeatureWire],
                builder: (context, state) => switch (state) {
                  CircuitBuilding() => Builder(
                    builder: (childContext) {
                      capturedRootDuringBuilding = CircuitProvider.of(
                        childContext,
                        tag: _TestScope.global,
                      );
                      capturedFeatureDuringBuilding = CircuitProvider.maybeOf(
                        childContext,
                        tag: _TestScope.feature,
                      );
                      return const Text('Feature Building');
                    },
                  ),
                  CircuitReady() => Builder(
                    builder: (childContext) {
                      capturedRootAfterReady = CircuitProvider.of(
                        childContext,
                        tag: _TestScope.global,
                      );
                      capturedFeatureAfterReady = CircuitProvider.of(
                        childContext,
                        tag: _TestScope.feature,
                      );
                      return Text(
                        'Feature Ready: ${capturedFeatureAfterReady!.get<String>()}',
                      );
                    },
                  ),
                  CircuitFailure() => const Text('Feature Failed'),
                },
              ),
            ),
          ),
        );

        expect(find.text('Feature Building'), findsOneWidget);
        expect(capturedRootDuringBuilding, equals(rootCircuit));
        expect(capturedFeatureDuringBuilding, isNull);

        // Complete feature compilation
        completer.complete('feature_now_ready');
        await tester.pumpAndSettle();

        expect(find.text('Feature Ready: feature_now_ready'), findsOneWidget);
        expect(capturedRootAfterReady, equals(rootCircuit));
        expect(capturedFeatureAfterReady, isNotNull);
        expect(
          capturedFeatureAfterReady!.get<String>(),
          equals('feature_now_ready'),
        );
      },
    );

    testWidgets(
      'nested CircuitProvider in building state intercepts untagged of/maybeOf so nearest building circuit returns null / throws',
      (tester) async {
        final rootCircuit = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('root')),
        ]);
        addTearDown(rootCircuit.dispose);

        final featureCompleter = Completer<String>();
        final featureWire = AsyncWire<String>(() => featureCompleter.future);

        Circuit? foundMaybeInBuilding;
        Object? thrownErrorInBuilding;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider.value(
              value: rootCircuit,
              child: CircuitProvider(
                wires: [featureWire],
                builder: (context, state) => switch (state) {
                  CircuitBuilding() => Builder(
                    builder: (childCtx) {
                      foundMaybeInBuilding = CircuitProvider.maybeOf(childCtx);
                      try {
                        CircuitProvider.of(childCtx);
                      } catch (e) {
                        thrownErrorInBuilding = e;
                      }
                      return const Text('Feature Building');
                    },
                  ),
                  CircuitReady() => const Text('Feature Ready'),
                  CircuitFailure() => const Text('Feature Failed'),
                },
              ),
            ),
          ),
        );

        expect(find.text('Feature Building'), findsOneWidget);
        expect(foundMaybeInBuilding, isNull);
        expect(thrownErrorInBuilding, isA<StateError>());
      },
    );

    testWidgets(
      'nested CircuitProvider in failure state intercepts untagged of/maybeOf while preserving ancestor tagged circuits',
      (tester) async {
        final rootCircuit = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('root_val')),
        ]);
        addTearDown(rootCircuit.dispose);

        final failingWire = AsyncWire<String>(
          () async => throw StateError('failed feature init'),
        );

        Circuit? foundMaybeInFailure;
        Object? thrownErrorInFailure;
        Circuit? ancestorInFailure;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider.value(
              tag: _TestScope.global,
              value: rootCircuit,
              child: CircuitProvider(
                tag: _TestScope.feature,
                wires: [failingWire],
                builder: (context, state) => switch (state) {
                  CircuitFailure() => Builder(
                    builder: (childCtx) {
                      foundMaybeInFailure = CircuitProvider.maybeOf(childCtx);
                      try {
                        CircuitProvider.of(childCtx);
                      } catch (e) {
                        thrownErrorInFailure = e;
                      }
                      ancestorInFailure = CircuitProvider.of(
                        childCtx,
                        tag: _TestScope.global,
                      );
                      return const Text('Feature Failed');
                    },
                  ),
                  _ => const Text('Pending'),
                },
              ),
            ),
          ),
        );

        await tester.pump();

        expect(find.text('Feature Failed'), findsOneWidget);
        expect(foundMaybeInFailure, isNull);
        expect(thrownErrorInFailure, isA<StateError>());
        expect(ancestorInFailure, equals(rootCircuit));
      },
    );

    testWidgets(
      'dynamic removal of intermediate tagged provider purges its tag from ambient scope',
      (tester) async {
        final rootCircuit = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('root_val')),
        ]);
        final intermediateCircuit = await Circuit.build([
          Wire<String>(() => 'intermediate_val'),
        ]);
        addTearDown(() async {
          await rootCircuit.dispose();
          await intermediateCircuit.dispose();
        });

        var showIntermediate = true;
        late StateSetter updateTree;

        Circuit? observedGlobal;
        Circuit? observedIntermediate;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              Widget content = Builder(
                builder: (childCtx) {
                  observedGlobal = CircuitProvider.of(
                    childCtx,
                    tag: _TestScope.global,
                  );
                  observedIntermediate = CircuitProvider.maybeOf(
                    childCtx,
                    tag: _TestScope.feature,
                  );
                  return Text(
                    'Global: ${observedGlobal != null}, Intermediate: ${observedIntermediate != null}',
                  );
                },
              );

              if (showIntermediate) {
                content = CircuitProvider.value(
                  tag: _TestScope.feature,
                  value: intermediateCircuit,
                  child: content,
                );
              }

              return Directionality(
                textDirection: TextDirection.ltr,
                child: CircuitProvider.value(
                  tag: _TestScope.global,
                  value: rootCircuit,
                  child: content,
                ),
              );
            },
          ),
        );

        expect(find.text('Global: true, Intermediate: true'), findsOneWidget);
        expect(observedGlobal, equals(rootCircuit));
        expect(observedIntermediate, equals(intermediateCircuit));

        // Dynamically pop / remove intermediate provider
        updateTree(() {
          showIntermediate = false;
        });
        await tester.pump();

        expect(find.text('Global: true, Intermediate: false'), findsOneWidget);
        expect(observedGlobal, equals(rootCircuit));
        expect(observedIntermediate, isNull);
      },
    );

    testWidgets(
      'dynamic tag updates on CircuitProvider at runtime update scoped registries reactively',
      (tester) async {
        final wireA = Wire<_RepositoryA>(
          () => const _RepositoryA('dynamic_tag'),
        );
        late StateSetter updateTree;
        _TestScope? activeTag = _TestScope.global;

        Circuit? foundGlobal;
        Circuit? foundFeature;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: TextDirection.ltr,
                child: CircuitProvider(
                  tag: activeTag,
                  wires: [wireA],
                  builder: (context, state) => switch (state) {
                    CircuitReady() => Builder(
                      builder: (childCtx) {
                        foundGlobal = CircuitProvider.maybeOf(
                          childCtx,
                          tag: _TestScope.global,
                        );
                        foundFeature = CircuitProvider.maybeOf(
                          childCtx,
                          tag: _TestScope.feature,
                        );
                        return Text('Tag: $activeTag');
                      },
                    ),
                    _ => const Text('Loading'),
                  },
                ),
              );
            },
          ),
        );

        await tester.pump();
        expect(find.text('Tag: _TestScope.global'), findsOneWidget);
        expect(foundGlobal, isNotNull);
        expect(foundFeature, isNull);

        // Update tag dynamically to _TestScope.feature
        updateTree(() {
          activeTag = _TestScope.feature;
        });
        await tester.pump();

        expect(find.text('Tag: _TestScope.feature'), findsOneWidget);
        expect(foundGlobal, isNull);
        expect(foundFeature, isNotNull);

        // Update tag dynamically to null (untagged)
        updateTree(() {
          activeTag = null;
        });
        await tester.pump();

        expect(find.text('Tag: null'), findsOneWidget);
        expect(foundGlobal, isNull);
        expect(foundFeature, isNull);
      },
    );

    testWidgets(
      'forwards fully-qualified tag to CircuitRegistry and updates it on tag changes',
      (tester) async {
        CircuitRegistry.instance.clear();
        addTearDown(CircuitRegistry.instance.clear);

        late StateSetter updateTree;
        _TestScope? activeTag = _TestScope.global;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (context, setState) {
                updateTree = setState;
                return CircuitProvider(
                  tag: activeTag,
                  wires: [
                    Wire<_RepositoryA>(() => const _RepositoryA('scoped')),
                  ],
                  builder: (context, state) => state is CircuitReady
                      ? const Text('Ready')
                      : const Text('Building'),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final initial = CircuitRegistry.instance.descriptors;
        expect(initial, hasLength(1));
        expect(initial.single.debugTag, equals('_TestScope.global'));

        updateTree(() {
          activeTag = _TestScope.feature;
        });
        await tester.pumpAndSettle();

        final updated = CircuitRegistry.instance.descriptors;
        expect(updated, hasLength(1));
        expect(updated.single.debugTag, equals('_TestScope.feature'));
      },
    );

    testWidgets(
      'changing tag from _TestScope.feature to null clears CircuitRegistry debugTag',
      (tester) async {
        CircuitRegistry.instance.clear();
        addTearDown(CircuitRegistry.instance.clear);

        late StateSetter updateTree;
        _TestScope? activeTag = _TestScope.feature;
        final wires = [Wire<_RepositoryA>(() => const _RepositoryA('tagged'))];

        await tester.pumpWidget(
          Directionality(
            textDirection: .ltr,
            child: StatefulBuilder(
              builder: (context, setState) {
                updateTree = setState;
                return CircuitProvider(
                  tag: activeTag,
                  wires: wires,
                  builder: (context, state) => const SizedBox(),
                );
              },
            ),
          ),
        );
        await tester.pump();
        expect(
          CircuitRegistry.instance.descriptors.single.debugTag,
          equals('_TestScope.feature'),
        );

        updateTree(() {
          activeTag = null;
        });
        await tester.pump();
        expect(CircuitRegistry.instance.descriptors.single.debugTag, isNull);
      },
    );

    testWidgets(
      'changing tag while Circuit.build is in flight updates CircuitRegistry debugTag once ready',
      (tester) async {
        CircuitRegistry.instance.clear();
        addTearDown(CircuitRegistry.instance.clear);

        final completer = Completer<String>();
        final wires = [AsyncWire<String>(() => completer.future)];
        late StateSetter updateTree;
        _TestScope activeTag = _TestScope.global;

        await tester.pumpWidget(
          Directionality(
            textDirection: .ltr,
            child: StatefulBuilder(
              builder: (context, setState) {
                updateTree = setState;
                return CircuitProvider(
                  tag: activeTag,
                  wires: wires,
                  builder: (context, state) => const SizedBox(),
                );
              },
            ),
          ),
        );

        // Update tag before the async build resolves.
        updateTree(() {
          activeTag = _TestScope.feature;
        });
        await tester.pump();

        completer.complete('done');
        await tester.pumpAndSettle();

        final descriptors = CircuitRegistry.instance.descriptors;
        expect(descriptors, hasLength(1));
        expect(descriptors.single.debugTag, equals('_TestScope.feature'));
      },
    );

    testWidgets(
      'changing tag on CircuitProvider.value updates scope, purges old tag, and preserves CircuitRegistry debugTag',
      (tester) async {
        CircuitRegistry.instance.clear();
        addTearDown(CircuitRegistry.instance.clear);

        final circuit = await Circuit.build([
          Wire<_RepositoryA>(() => const _RepositoryA('value_tagged')),
        ], debugTag: 'original_registry_tag');
        addTearDown(circuit.dispose);

        _TestScope? activeTag = _TestScope.global;
        late StateSetter updateTree;
        Circuit? foundGlobal;
        Circuit? foundFeature;
        Circuit? foundNearest;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: .ltr,
                child: CircuitProvider.value(
                  tag: activeTag,
                  value: circuit,
                  child: Builder(
                    builder: (context) {
                      foundGlobal = CircuitProvider.maybeOf(
                        context,
                        tag: _TestScope.global,
                      );
                      foundFeature = CircuitProvider.maybeOf(
                        context,
                        tag: _TestScope.feature,
                      );
                      foundNearest = CircuitProvider.of(context);
                      return const SizedBox();
                    },
                  ),
                ),
              );
            },
          ),
        );

        expect(foundGlobal, equals(circuit));
        expect(foundFeature, isNull);
        expect(foundNearest, equals(circuit));
        expect(
          CircuitRegistry.instance.descriptors.single.debugTag,
          equals('original_registry_tag'),
        );

        updateTree(() {
          activeTag = _TestScope.feature;
        });
        await tester.pump();

        expect(foundGlobal, isNull);
        expect(foundFeature, equals(circuit));
        expect(foundNearest, equals(circuit));
        expect(
          CircuitRegistry.instance.descriptors.single.debugTag,
          equals('original_registry_tag'),
        );

        updateTree(() {
          activeTag = null;
        });
        await tester.pump();

        expect(foundGlobal, isNull);
        expect(foundFeature, isNull);
        expect(foundNearest, equals(circuit));
        expect(
          CircuitRegistry.instance.descriptors.single.debugTag,
          equals('original_registry_tag'),
        );
      },
    );
  });

  group('CircuitProvider listener Callback', () {
    testWidgets(
      'listener is invoked with CircuitReady when async compilation completes',
      (tester) async {
        final stateTransitions = <CircuitState>[];
        final completer = Completer<String>();

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider(
              wires: [
                Wire<_RepositoryA>(() => const _RepositoryA('repo_a')),
                AsyncWire<String>(() => completer.future),
              ],
              listener: (context, state) {
                stateTransitions.add(state);
              },
              builder: (context, state) => switch (state) {
                CircuitReady() => const Text('Ready'),
                CircuitBuilding() => const Text('Building'),
                CircuitFailure() => const Text('Failed'),
              },
            ),
          ),
        );

        expect(find.text('Building'), findsOneWidget);
        expect(stateTransitions, isEmpty);

        completer.complete('resolved_async');
        await tester.pumpAndSettle();
        expect(find.text('Ready'), findsOneWidget);
        expect(stateTransitions.length, equals(1));
        expect(stateTransitions.first, isA<CircuitReady>());
      },
    );

    testWidgets(
      'listener is invoked with CircuitFailure when compilation throws',
      (tester) async {
        final stateTransitions = <CircuitState>[];

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitProvider(
              wires: [
                AsyncWire<String>(() async {
                  throw const FormatException('Simulated startup failure');
                }),
              ],
              listener: (context, state) {
                stateTransitions.add(state);
              },
              builder: (context, state) => switch (state) {
                CircuitReady() => const Text('Ready'),
                CircuitBuilding() => const Text('Building'),
                CircuitFailure() => const Text('Failed'),
              },
            ),
          ),
        );

        await tester.pump();
        expect(find.text('Failed'), findsOneWidget);
        expect(stateTransitions.length, equals(1));
        expect(
          stateTransitions.first,
          isA<CircuitFailure>().having(
            (s) => s.error,
            'error',
            isA<AsyncInitializationException>()
                .having((e) => e.keys, 'keys', equals([(String, null)]))
                .having((e) => e.errors, 'errors', [isA<FormatException>()]),
          ),
        );
      },
    );

    testWidgets(
      'listener is invoked with CircuitBuilding then CircuitReady on wire updates',
      (tester) async {
        final stateTransitions = <CircuitState>[];
        late void Function(void Function()) updateTree;

        var wires = <CircuitWire>[
          Wire<_RepositoryA>(() => const _RepositoryA('initial')),
        ];

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: TextDirection.ltr,
                child: CircuitProvider(
                  wires: wires,
                  listener: (context, state) {
                    stateTransitions.add(state);
                  },
                  builder: (context, state) => switch (state) {
                    CircuitReady() => const Text('Ready'),
                    CircuitBuilding() => const Text('Building'),
                    CircuitFailure() => const Text('Failed'),
                  },
                ),
              );
            },
          ),
        );

        await tester.pump();
        expect(stateTransitions.length, equals(1));
        expect(stateTransitions.first, isA<CircuitReady>());

        // Update wires to trigger didUpdateWidget
        final completer = Completer<String>();
        updateTree(() {
          wires = [
            Wire<_RepositoryA>(() => const _RepositoryA('updated')),
            AsyncWire<String>(() => completer.future),
          ];
        });
        await tester.pump();

        // Should receive CircuitBuilding when didUpdateWidget begins
        expect(stateTransitions.length, equals(2));
        expect(stateTransitions[1], isA<CircuitBuilding>());

        completer.complete('async_val');
        await tester.pump();
        // Should then receive CircuitReady
        expect(stateTransitions.length, equals(3));
        expect(stateTransitions[2], isA<CircuitReady>());
      },
    );

    testWidgets('listener can safely navigate when wires change', (
      tester,
    ) async {
      var wires = <CircuitWire>[
        Wire<_RepositoryA>(() => const _RepositoryA('initial')),
      ];
      late StateSetter updateTree;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Navigator(
            onGenerateRoute: (_) => PageRouteBuilder<void>(
              pageBuilder: (_, _, _) => StatefulBuilder(
                builder: (context, setState) {
                  updateTree = setState;
                  return CircuitProvider(
                    wires: wires,
                    listener: (context, state) {
                      if (state is CircuitBuilding) {
                        Navigator.of(context).push(
                          PageRouteBuilder<void>(
                            pageBuilder: (_, _, _) => const Text('pushed'),
                          ),
                        );
                      }
                    },
                    builder: (context, state) => switch (state) {
                      CircuitReady() => const Text('Ready'),
                      _ => const Text('Building'),
                    },
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ready'), findsOneWidget);

      updateTree(() {
        wires = [Wire<_RepositoryA>(() => const _RepositoryA('updated'))];
      });
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('pushed'), findsOneWidget);
    });

    testWidgets(
      'listener BuildContext sits above _CircuitScope while CircuitReady carries the circuit',
      (tester) async {
        Object? errorFromContext;
        Circuit? circuitFromState;

        await tester.pumpWidget(
          Directionality(
            textDirection: .ltr,
            child: CircuitProvider(
              wires: [
                Wire<_RepositoryA>(() => const _RepositoryA('from_listener')),
              ],
              listener: (context, state) {
                try {
                  CircuitProvider.of(context);
                } on StateError catch (error) {
                  errorFromContext = error;
                }
                if (state case CircuitReady(:final circuit)) {
                  circuitFromState = circuit;
                }
              },
              builder: (context, state) => const SizedBox(),
            ),
          ),
        );

        await tester.pump();
        expect(
          errorFromContext,
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('No CircuitProvider found in context'),
          ),
        );
        expect(circuitFromState, isNotNull);
        expect(
          circuitFromState!.get<_RepositoryA>().name,
          equals('from_listener'),
        );
      },
    );

    testWidgets(
      'updating wires while already CircuitBuilding does not emit a duplicate CircuitBuilding event',
      (tester) async {
        final stateTransitions = <CircuitState>[];
        final completer1 = Completer<String>();
        final completer2 = Completer<String>();
        var wires = <CircuitWire>[AsyncWire<String>(() => completer1.future)];
        late StateSetter updateTree;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: .ltr,
                child: CircuitProvider(
                  wires: wires,
                  listener: (context, state) {
                    stateTransitions.add(state);
                  },
                  builder: (context, state) => switch (state) {
                    CircuitReady(:final circuit) => Text(
                      'Ready: ${circuit.get<String>()}',
                    ),
                    _ => const Text('Building'),
                  },
                ),
              );
            },
          ),
        );

        expect(find.text('Building'), findsOneWidget);
        expect(stateTransitions, isEmpty);

        // Update wires while initial compilation is still in flight.
        updateTree(() {
          wires = [AsyncWire<String>(() => completer2.future)];
        });
        await tester.pump();
        expect(stateTransitions, isEmpty);

        completer2.complete('second');
        await tester.pumpAndSettle();
        expect(find.text('Ready: second'), findsOneWidget);
        expect(stateTransitions, hasLength(1));
        expect(stateTransitions.single, isA<CircuitReady>());

        // Late completion of superseded build must not trigger another callback.
        completer1.complete('first_stale');
        await tester.pump(Duration.zero);
        expect(stateTransitions, hasLength(1));
        expect(find.text('Ready: second'), findsOneWidget);
      },
    );

    testWidgets(
      'rapid double wires update (A -> B -> C) cancels stale CircuitBuilding microtask and ends ready on C',
      (tester) async {
        final stateTransitions = <CircuitState>[];
        final completerB = Completer<String>();
        final completerC = Completer<String>();
        var disposedB = false;

        final wiresA = <CircuitWire>[Wire<String>(() => 'A')];
        final wiresB = <CircuitWire>[
          AsyncWire<String>(
            () => completerB.future,
            onDispose: (_) => disposedB = true,
          ),
        ];
        final wiresC = <CircuitWire>[
          AsyncWire<String>(() => completerC.future),
        ];

        var activeWires = wiresA;
        late StateSetter updateTree;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: .ltr,
                child: CircuitProvider(
                  wires: activeWires,
                  listener: (context, state) {
                    stateTransitions.add(state);
                  },
                  builder: (context, state) => switch (state) {
                    CircuitReady(:final circuit) => Text(
                      'Ready: ${circuit.get<String>()}',
                    ),
                    _ => const Text('Building'),
                  },
                ),
              );
            },
          ),
        );
        await tester.pump();
        expect(stateTransitions, hasLength(1));
        expect(stateTransitions.single, isA<CircuitReady>());
        stateTransitions.clear();

        // Trigger two synchronous didUpdateWidget frames before microtasks flush.
        updateTree(() {
          activeWires = wiresB;
        });
        tester.binding.drawFrame();

        updateTree(() {
          activeWires = wiresC;
        });
        tester.binding.drawFrame();

        // Now flush microtasks: epoch from A -> B must be ignored as stale.
        await tester.pump();
        expect(stateTransitions, isEmpty);

        completerC.complete('C');
        await tester.pumpAndSettle();
        expect(find.text('Ready: C'), findsOneWidget);
        expect(stateTransitions, hasLength(1));
        expect(
          stateTransitions.single,
          isA<CircuitReady>().having(
            (s) => s.circuit.get<String>(),
            'value',
            equals('C'),
          ),
        );

        completerB.complete('B_stale');
        await tester.pump(Duration.zero);
        expect(disposedB, isTrue);
        expect(stateTransitions, hasLength(1));
        expect(find.text('Ready: C'), findsOneWidget);
      },
    );

    testWidgets(
      'unmounting immediately after updating wires cancels scheduled CircuitBuilding listener microtask',
      (tester) async {
        final stateTransitions = <CircuitState>[];
        var showProvider = true;
        var activeWires = <CircuitWire>[
          Wire<_RepositoryA>(() => const _RepositoryA('v1')),
        ];
        final nextWires = <CircuitWire>[
          Wire<_RepositoryA>(() => const _RepositoryA('v2')),
        ];
        late StateSetter updateTree;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              updateTree = setState;
              return Directionality(
                textDirection: .ltr,
                child: showProvider
                    ? CircuitProvider(
                        wires: activeWires,
                        listener: (context, state) {
                          stateTransitions.add(state);
                        },
                        builder: (context, state) => const SizedBox(),
                      )
                    : const SizedBox(),
              );
            },
          ),
        );
        await tester.pump();
        expect(stateTransitions, hasLength(1));
        expect(stateTransitions.single, isA<CircuitReady>());
        stateTransitions.clear();

        // Schedule CircuitBuilding microtask and unmount synchronously before it runs.
        updateTree(() {
          activeWires = nextWires;
        });
        tester.binding.drawFrame();

        updateTree(() {
          showProvider = false;
        });
        tester.binding.drawFrame();

        await tester.pump();
        expect(stateTransitions, isEmpty);
      },
    );
  });
}
