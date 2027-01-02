import 'dart:async';

import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

enum Environment { dev, prod }

enum TestScope { root, feature }

final class const Config(final String env);
final class const DatabaseService(final String host);
final class const AuthService(final String token);

final class const _GreetingAction(final String prefix)
    implements CircuitAction {
  String call(String name) => '$prefix, $name!';
}

void main() {
  group('CircuitBuilder Widget', () {
    testWidgets('resolves untagged dependency from nearest CircuitProvider', (
      tester,
    ) async {
      final circuit = await Circuit.build([
        Wire(() => const Config('test')),
        Wire(() => const DatabaseService('localhost:5432')),
      ]);

      await tester.pumpWidget(
        CircuitProvider.value(
          value: circuit,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitBuilder<DatabaseService>(
              builder: (context, db) => Text('Database: ${db.host}'),
            ),
          ),
        ),
      );

      expect(find.text('Database: localhost:5432'), findsOneWidget);
      await circuit.dispose();
    });

    testWidgets(
      'resolves tagged wire using CircuitBuilder.tagged constructor',
      (tester) async {
        final circuit = await Circuit.build([
          Wire.tag(
            () => const DatabaseService('dev.internal'),
            tag: Environment.dev,
          ),
          Wire.tag(
            () => const DatabaseService('prod.internal'),
            tag: Environment.prod,
          ),
        ]);

        await tester.pumpWidget(
          CircuitProvider.value(
            value: circuit,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: CircuitBuilder<DatabaseService>.tagged(
                tag: Environment.prod,
                builder: (context, db) => Text('Active DB: ${db.host}'),
              ),
            ),
          ),
        );

        expect(find.text('Active DB: prod.internal'), findsOneWidget);
        await circuit.dispose();
      },
    );

    testWidgets(
      'resolves untagged dependency from ancestor tagged circuit via circuitTag',
      (tester) async {
        final rootCircuit = await Circuit.build([
          Wire(() => const AuthService('root-secret-token')),
        ]);
        final featureCircuit = await Circuit.build([
          Wire(() => const Config('feature-env')),
        ]);

        await tester.pumpWidget(
          CircuitProvider.value(
            tag: TestScope.root,
            value: rootCircuit,
            child: CircuitProvider.value(
              tag: TestScope.feature,
              value: featureCircuit,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Column(
                  children: [
                    CircuitBuilder<Config>(
                      builder: (context, cfg) => Text('Config: ${cfg.env}'),
                    ),
                    CircuitBuilder<AuthService>(
                      circuitTag: TestScope.root,
                      builder: (context, auth) => Text('Auth: ${auth.token}'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(find.text('Config: feature-env'), findsOneWidget);
        expect(find.text('Auth: root-secret-token'), findsOneWidget);

        await featureCircuit.dispose();
        await rootCircuit.dispose();
      },
    );

    testWidgets(
      'resolves tagged wire from ancestor tagged circuit via tagged constructor with circuitTag',
      (tester) async {
        final rootCircuit = await Circuit.build([
          Wire.tag(
            () => const DatabaseService('root.prod.db'),
            tag: Environment.prod,
          ),
        ]);
        final featureCircuit = await Circuit.build([
          Wire(() => const Config('nested')),
        ]);

        await tester.pumpWidget(
          CircuitProvider.value(
            tag: TestScope.root,
            value: rootCircuit,
            child: CircuitProvider.value(
              value: featureCircuit,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: CircuitBuilder<DatabaseService>.tagged(
                  tag: Environment.prod,
                  circuitTag: TestScope.root,
                  builder: (context, db) => Text('Root DB: ${db.host}'),
                ),
              ),
            ),
          ),
        );

        expect(find.text('Root DB: root.prod.db'), findsOneWidget);

        await featureCircuit.dispose();
        await rootCircuit.dispose();
      },
    );

    testWidgets(
      'throws StateError when no matching CircuitProvider encloses the builder',
      (tester) async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CircuitBuilder<Config>(
              builder: (context, cfg) => Text(cfg.env),
            ),
          ),
        );

        expect(tester.takeException(), isA<StateError>());
      },
    );

    testWidgets(
      'throws distinct StateError messages while building and after failure',
      (tester) async {
        final completer = Completer<Config>();
        final wires = [AsyncWire<Config>(() => completer.future)];

        await tester.pumpWidget(
          CircuitProvider(
            wires: wires,
            builder: (context, state) => Directionality(
              textDirection: .ltr,
              child: CircuitBuilder<Config>(
                builder: (context, cfg) => Text(cfg.env),
              ),
            ),
          ),
        );

        final buildingError = tester.takeException();
        expect(buildingError, isA<StateError>());
        final buildingMessage = (buildingError as StateError).message;
        expect(buildingMessage, contains('still building'));

        completer.completeError(StateError('boom'));
        await tester.pumpAndSettle();

        final failureError = tester.takeException();
        expect(failureError, isA<StateError>());
        final failureMessage = (failureError as StateError).message;
        expect(failureMessage, contains('failed to build'));
        expect(failureMessage, contains('boom'));
        expect(failureMessage, isNot(equals(buildingMessage)));
      },
    );

    testWidgets('resolves TriggerWire CircuitAction singleton', (tester) async {
      var creations = 0;
      final circuit = await Circuit.build([
        TriggerWire(() {
          creations++;
          return const _GreetingAction('Hello');
        }),
      ]);

      await tester.pumpWidget(
        CircuitProvider.value(
          value: circuit,
          child: Directionality(
            textDirection: .ltr,
            child: CircuitBuilder<_GreetingAction>(
              builder: (context, greet) => Text(greet('Circuitry')),
            ),
          ),
        ),
      );

      expect(find.text('Hello, Circuitry!'), findsOneWidget);
      expect(creations, 1);

      await tester.pumpWidget(
        CircuitProvider.value(
          value: circuit,
          child: Directionality(
            textDirection: .ltr,
            child: CircuitBuilder<_GreetingAction>(
              builder: (context, greet) => Text(greet('Again')),
            ),
          ),
        ),
      );

      expect(find.text('Hello, Again!'), findsOneWidget);
      expect(creations, 1);

      await circuit.dispose();
    });

    testWidgets('resolves nullable Wire<String?> returning null', (
      tester,
    ) async {
      var creations = 0;
      final circuit = await Circuit.build([
        Wire<String?>(() {
          creations++;
          return null;
        }),
      ]);

      await tester.pumpWidget(
        CircuitProvider.value(
          value: circuit,
          child: Directionality(
            textDirection: .ltr,
            child: CircuitBuilder<String?>(
              builder: (context, value) => Text('value:${value ?? 'null'}'),
            ),
          ),
        ),
      );

      expect(find.text('value:null'), findsOneWidget);
      expect(creations, 1);

      await tester.pumpWidget(
        CircuitProvider.value(
          value: circuit,
          child: Directionality(
            textDirection: .ltr,
            child: CircuitBuilder<String?>(
              builder: (context, value) => Text('second:${value ?? 'null'}'),
            ),
          ),
        ),
      );

      expect(find.text('second:null'), findsOneWidget);
      expect(creations, 1);

      await circuit.dispose();
    });

    testWidgets(
      'does not rebuild circuitTag-scoped builder when nested feature provider transitions Building -> Ready',
      (tester) async {
        final rootCircuit = await Circuit.build([
          Wire(() => const AuthService('root-secret-token')),
        ]);
        final featureCompleter = Completer<Config>();
        final featureWires = [AsyncWire<Config>(() => featureCompleter.future)];

        var authBuildCount = 0;
        // Reuse the same widget instance across feature rebuilds so only an
        // InheritedModel notification can trigger another build().
        final authLeaf = CircuitBuilder<AuthService>(
          circuitTag: TestScope.root,
          builder: (context, auth) {
            authBuildCount++;
            return Text('Auth: ${auth.token}');
          },
        );

        await tester.pumpWidget(
          CircuitProvider.value(
            tag: TestScope.root,
            value: rootCircuit,
            child: Directionality(
              textDirection: .ltr,
              child: CircuitProvider(
                tag: TestScope.feature,
                wires: featureWires,
                builder: (context, state) => Column(
                  children: [
                    Text(switch (state) {
                      CircuitBuilding() => 'feature:building',
                      CircuitReady() => 'feature:ready',
                      CircuitFailure() => 'feature:failure',
                    }),
                    authLeaf,
                  ],
                ),
              ),
            ),
          ),
        );

        expect(find.text('feature:building'), findsOneWidget);
        expect(find.text('Auth: root-secret-token'), findsOneWidget);
        expect(authBuildCount, 1);

        featureCompleter.complete(const Config('feature-ready'));
        await tester.pumpAndSettle();

        expect(find.text('feature:ready'), findsOneWidget);
        expect(find.text('Auth: root-secret-token'), findsOneWidget);
        expect(authBuildCount, 1);

        await tester.pumpWidget(const SizedBox.shrink());
        await rootCircuit.dispose();
      },
    );
  });
}
