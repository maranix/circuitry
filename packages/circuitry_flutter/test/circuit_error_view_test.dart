import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

enum _Env { dev, prod }

final class const _Config();
final class const _DatabaseService();
final class const _AuthService();
final class const _CacheService();

void main() {
  group('CircuitErrorView', () {
    test('runs tests in debug mode', () {
      expect(kDebugMode, isTrue);
    });

    testWidgets(
      'renders safely at app root without ancestor Directionality or MediaQuery',
      (tester) async {
        await tester.pumpWidget(
          CircuitErrorView(.new(StateError('root failure'))),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(Directionality), findsOneWidget);
        final directionality = tester.widget<Directionality>(
          find.byType(Directionality),
        );
        expect(directionality.textDirection, TextDirection.ltr);
        expect(find.text('CIRCUIT INITIALIZATION FAILED'), findsOneWidget);
        expect(find.text('Bad state: root failure'), findsOneWidget);
      },
    );

    testWidgets('preserves ancestor Directionality when present', (
      tester,
    ) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: .rtl,
          child: CircuitErrorView(.new(StateError('rtl failure'))),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(Directionality), findsOneWidget);
      final directionality = tester.widget<Directionality>(
        find.byType(Directionality),
      );
      expect(directionality.textDirection, TextDirection.rtl);
    });

    testWidgets(
      'renders AsyncInitializationException with wave, count, keys, errors, traces, and rollbackErrors',
      (tester) async {
        final error = AsyncInitializationException(
          'Wave 2 failed',
          waveLevel: 2,
          keys: const [(_Config, null), (_DatabaseService, _Env.prod)],
          errors: [StateError('config boom'), ArgumentError('bad db url')],
          stackTraces: [
            .fromString('#0 loadConfig (config.dart:12)'),
            .fromString('#0 openDb (db.dart:48)'),
          ],
          rollbackErrors: [
            WireDisposalError(
              key: (_CacheService, null),
              waveLevel: 1,
              error: StateError('cache close failed'),
              stackTrace: .fromString('#0 closeCache (cache.dart:7)'),
            ),
          ],
        );

        await tester.pumpWidget(CircuitErrorView(.new(error)));

        expect(find.text('ASYNC INITIALIZATION FAILED'), findsOneWidget);
        expect(find.text('Wave level: 2', findRichText: true), findsOneWidget);
        expect(
          find.text('Failure count: 2', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('[1] _Config'), findsOneWidget);
        expect(find.text('Bad state: config boom'), findsOneWidget);
        expect(find.text('#0 loadConfig (config.dart:12)'), findsOneWidget);
        expect(find.text('[2] _DatabaseService#_Env.prod'), findsOneWidget);
        expect(find.text('Invalid argument(s): bad db url'), findsOneWidget);
        expect(find.text('#0 openDb (db.dart:48)'), findsOneWidget);

        expect(find.text('ROLLBACK FAILURES (1)'), findsOneWidget);
        expect(find.text('[1] _CacheService'), findsOneWidget);
        expect(find.text('Wave level: 1'), findsOneWidget);
        expect(find.text('Bad state: cache close failed'), findsOneWidget);
        expect(find.text('#0 closeCache (cache.dart:7)'), findsOneWidget);
      },
    );

    testWidgets(
      'omits rollback section when AsyncInitializationException has no rollbackErrors',
      (tester) async {
        final error = AsyncInitializationException(
          'Wave 0 failed',
          waveLevel: 0,
          keys: const [(_Config, null)],
          errors: [StateError('only failure')],
          stackTraces: [.fromString('#0 init (init.dart:3)')],
        );

        await tester.pumpWidget(CircuitErrorView(.new(error)));

        expect(find.text('ASYNC INITIALIZATION FAILED'), findsOneWidget);
        expect(find.text('Wave level: 0', findRichText: true), findsOneWidget);
        expect(
          find.text('Failure count: 1', findRichText: true),
          findsOneWidget,
        );
        expect(find.textContaining('ROLLBACK FAILURES'), findsNothing);
      },
    );

    testWidgets('renders MissingWireException without and with requiredBy', (
      tester,
    ) async {
      await tester.pumpWidget(
        const CircuitErrorView(
          .new(
            MissingWireException(
              'Missing DB',
              missingKey: (_DatabaseService, _Env.prod),
            ),
          ),
        ),
      );

      expect(find.text('MISSING WIRE'), findsOneWidget);
      expect(find.text('Missing key'), findsOneWidget);
      expect(find.text('_DatabaseService#_Env.prod'), findsOneWidget);
      expect(find.text('Required by'), findsNothing);

      await tester.pumpWidget(
        const CircuitErrorView(
          .new(
            MissingWireException(
              'Missing DB',
              missingKey: (_DatabaseService, _Env.prod),
              requiredBy: (_AuthService, null),
            ),
          ),
        ),
      );

      expect(find.text('MISSING WIRE'), findsOneWidget);
      expect(find.text('_DatabaseService#_Env.prod'), findsOneWidget);
      expect(find.text('Required by'), findsOneWidget);
      expect(find.text('_AuthService'), findsOneWidget);
    });

    testWidgets('renders DuplicateWireException', (tester) async {
      await tester.pumpWidget(
        const CircuitErrorView(
          .new(
            DuplicateWireException(
              'Duplicate config',
              key: (_Config, _Env.dev),
            ),
          ),
        ),
      );

      expect(find.text('DUPLICATE WIRE'), findsOneWidget);
      expect(find.text('Duplicate key'), findsOneWidget);
      expect(find.text('_Config#_Env.dev'), findsOneWidget);
    });

    testWidgets(
      'renders CircularDependencyException with formatted cycle chain',
      (tester) async {
        await tester.pumpWidget(
          const CircuitErrorView(
            .new(
              CircularDependencyException(
                'Cycle detected',
                cycle: [
                  (_Config, null),
                  (_DatabaseService, null),
                  (_AuthService, null),
                  (_Config, null),
                ],
              ),
            ),
          ),
        );

        expect(find.text('CIRCULAR DEPENDENCY'), findsOneWidget);
        expect(find.text('Cycle path'), findsOneWidget);
        expect(
          find.text('_Config -> _DatabaseService -> _AuthService -> _Config'),
          findsOneWidget,
        );
      },
    );

    testWidgets('renders WireNotFoundException', (tester) async {
      await tester.pumpWidget(
        const CircuitErrorView(
          .new(
            WireNotFoundException(
              'Wire missing',
              key: (_AuthService, _Env.prod),
            ),
          ),
        ),
      );

      expect(find.text('WIRE NOT FOUND'), findsOneWidget);
      expect(find.text('Missing key'), findsOneWidget);
      expect(find.text('_AuthService#_Env.prod'), findsOneWidget);
    });

    testWidgets('renders DisposedCircuitException', (tester) async {
      await tester.pumpWidget(
        const CircuitErrorView(
          .new(DisposedCircuitException('Already torn down')),
        ),
      );

      expect(find.text('DISPOSED CIRCUIT'), findsOneWidget);
      expect(find.text('Message'), findsOneWidget);
      expect(find.text('Already torn down'), findsOneWidget);
    });

    testWidgets(
      'renders DisposalException with entries and with fallback keys/errors',
      (tester) async {
        await tester.pumpWidget(
          CircuitErrorView(
            .new(
              DisposalException(
                'Shutdown failed',
                errors: [StateError('db close error')],
                stackTraces: [.fromString('#0 dbClose (db.dart:99)')],
                entries: [
                  WireDisposalError(
                    key: (_DatabaseService, null),
                    waveLevel: 1,
                    error: StateError('db close error'),
                    stackTrace: .fromString('#0 dbClose (db.dart:99)'),
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.text('DISPOSAL FAILED'), findsOneWidget);
        expect(find.text('Shutdown failed'), findsOneWidget);
        expect(find.text('[1] _DatabaseService'), findsOneWidget);
        expect(find.text('Wave level: 1'), findsOneWidget);
        expect(find.text('Bad state: db close error'), findsOneWidget);
        expect(find.text('#0 dbClose (db.dart:99)'), findsOneWidget);

        await tester.pumpWidget(
          CircuitErrorView(
            .new(
              DisposalException(
                'Fallback shutdown failure',
                keys: const [(_Config, _Env.dev)],
                errors: [StateError('config close error')],
                stackTraces: [.fromString('#0 cfgClose (cfg.dart:21)')],
              ),
            ),
          ),
        );

        expect(find.text('DISPOSAL FAILED'), findsOneWidget);
        expect(find.text('Fallback shutdown failure'), findsOneWidget);
        expect(find.text('[1] _Config#_Env.dev'), findsOneWidget);
        expect(find.textContaining('Wave level:'), findsNothing);
        expect(find.text('Bad state: config close error'), findsOneWidget);
        expect(find.text('#0 cfgClose (cfg.dart:21)'), findsOneWidget);
      },
    );

    testWidgets(
      'renders generic non-CircuitException error with and without stackTrace',
      (tester) async {
        await tester.pumpWidget(
          CircuitErrorView(
            .new(
              const FormatException('bad payload'),
              .fromString('#0 parse (parser.dart:9)'),
            ),
          ),
        );

        expect(find.text('CIRCUIT INITIALIZATION FAILED'), findsOneWidget);
        expect(
          find.text('Error type: FormatException', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('Error'), findsOneWidget);
        expect(find.text('FormatException: bad payload'), findsOneWidget);
        expect(find.text('Stack trace'), findsOneWidget);
        expect(find.text('#0 parse (parser.dart:9)'), findsOneWidget);

        await tester.pumpWidget(
          CircuitErrorView(.new(StateError('no trace error'))),
        );

        expect(find.text('CIRCUIT INITIALIZATION FAILED'), findsOneWidget);
        expect(
          find.text('Error type: StateError', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('Bad state: no trace error'), findsOneWidget);
        expect(find.text('Stack trace'), findsNothing);
      },
    );

    testWidgets(
      'works directly inside CircuitProvider CircuitFailure branch without app wrapper',
      (tester) async {
        final wires = [
          AsyncWire<_Config>(() async => throw StateError('provider boom')),
        ];

        await tester.pumpWidget(
          CircuitProvider(
            wires: wires,
            builder: (context, state) => switch (state) {
              CircuitReady() => const Text('ready', textDirection: .ltr),
              CircuitBuilding() => const SizedBox.shrink(),
              CircuitFailure() => CircuitErrorView(state),
            },
          ),
        );

        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.byType(CircuitErrorView), findsOneWidget);
        expect(find.text('ASYNC INITIALIZATION FAILED'), findsOneWidget);
        expect(find.text('[1] _Config'), findsOneWidget);
        expect(find.text('Bad state: provider boom'), findsOneWidget);
      },
    );
  });
}
