import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';

import 'package:circuitry/circuitry.dart';
import 'package:circuitry/src/utils.dart';
import 'package:test/test.dart';

enum _Scope { primary }

final class Config(final String host);

final class Logger();

final class ApiService(final Config config, final Logger logger);

final class AsyncService(final String data);

final class _FailingService;

void main() {
  setUp(() {
    CircuitRegistry.instance.clear();
  });

  tearDown(() {
    CircuitRegistry.instance.clear();
  });

  group('CircuitRegistry Core Tracking', () {
    test(
      'automatically registers circuit on Circuit.build in debug mode',
      () async {
        final circuit = await Circuit.build([
          Wire(() => Config('localhost')),
          Wire(Logger.new),
        ]);

        final descriptors = CircuitRegistry.instance.descriptors;
        expect(descriptors.length, 1);
        expect(descriptors.first.id, 'circuit_0');
        expect(descriptors.first.debugTag, isNull);
        expect(descriptors.first.wireCount, 2);
        expect(descriptors.first.initializedWireCount, 0);
        expect(descriptors.first.isDisposed, isFalse);

        await circuit.dispose();
        expect(CircuitRegistry.instance.descriptors, isEmpty);
      },
    );

    test('captures optional debugTag during Circuit.build and supports setDebugTag', () async {
      expect(isDebugMode, isTrue);
      final circuit = await Circuit.build([
        Wire(() => Config('localhost')),
      ], debugTag: 'global');

      final id = CircuitRegistry.instance.getId(circuit);
      expect(id, 'circuit_0');
      expect(CircuitRegistry.instance.getDebugTag(id!), 'global');

      CircuitRegistry.instance.setDebugTag(circuit, 'custom_scope');
      expect(CircuitRegistry.instance.getDebugTag(id), 'custom_scope');

      await circuit.dispose();
    });

    test('updates initializedWireCount when lazy wires resolve', () async {
      final circuit = await Circuit.build([
        Wire(() => Config('localhost')),
        Wire(Logger.new),
        Wire.takes<Config>().takes<Logger>().to(
          (deps) => ApiService(deps.$1, deps.$2),
        ),
      ]);

      final id = CircuitRegistry.instance.getId(circuit)!;
      var descriptor = CircuitRegistry.instance.descriptors.firstWhere(
        (d) => d.id == id,
      );
      expect(descriptor.initializedWireCount, 0);

      circuit.get<Config>();
      descriptor = CircuitRegistry.instance.descriptors.firstWhere(
        (d) => d.id == id,
      );
      expect(descriptor.initializedWireCount, 1);

      circuit.get<ApiService>();
      descriptor = CircuitRegistry.instance.descriptors.firstWhere(
        (d) => d.id == id,
      );
      expect(descriptor.initializedWireCount, 3);

      await circuit.dispose();
    });

    test('assigns sequential monotonic IDs to multiple circuits', () async {
      final circuit1 = await Circuit.build([Wire(() => Config('1'))]);
      final circuit2 = await Circuit.build([Wire(() => Config('2'))]);

      expect(CircuitRegistry.instance.getId(circuit1), 'circuit_0');
      expect(CircuitRegistry.instance.getId(circuit2), 'circuit_1');
      expect(CircuitRegistry.instance.descriptors.length, 2);

      await circuit1.dispose();
      expect(CircuitRegistry.instance.descriptors.length, 1);
      expect(CircuitRegistry.instance.descriptors.first.id, 'circuit_1');

      await circuit2.dispose();
      expect(CircuitRegistry.instance.descriptors, isEmpty);
    });

    test('tracks lifecycle status transitions: building -> ready -> failed -> removed', () async {
      final completer = Completer<AsyncService>();
      final buildFuture = Circuit.build([AsyncWire(() => completer.future)]);

      expect(
        CircuitRegistry.instance.descriptors.single.status,
        CircuitStatus.building,
      );

      completer.complete(AsyncService('ready'));
      final circuit = await buildFuture;
      expect(
        CircuitRegistry.instance.descriptors.single.status,
        CircuitStatus.ready,
      );

      CircuitRegistry.instance.onCircuitFailed(
        circuit,
        StateError('simulated failure'),
      );
      expect(
        CircuitRegistry.instance.descriptors.single.status,
        CircuitStatus.failed,
      );

      await circuit.dispose();
      expect(CircuitRegistry.instance.descriptors, isEmpty);
    });

    test(
      'removes circuit from descriptors when Circuit.build async wave fails',
      () async {
        await expectLater(
          Circuit.build([
            AsyncWire<AsyncService>(() async => throw StateError('wave boom')),
          ]),
          throwsA(isA<AsyncInitializationException>()),
        );
        expect(CircuitRegistry.instance.descriptors, isEmpty);
      },
    );

    test(
      'register called twice updates debugTag including clearing to null',
      () async {
        final circuit = await Circuit.build([
          Wire(() => Config('localhost')),
        ], debugTag: 'initial');

        final id = CircuitRegistry.instance.getId(circuit)!;
        expect(CircuitRegistry.instance.getDebugTag(id), 'initial');

        final sameId = CircuitRegistry.instance.register(
          circuit,
          debugTag: 'updated',
        );
        expect(sameId, id);
        expect(CircuitRegistry.instance.descriptors.length, 1);
        expect(CircuitRegistry.instance.getDebugTag(id), 'updated');

        CircuitRegistry.instance.register(circuit, debugTag: null);
        expect(CircuitRegistry.instance.getDebugTag(id), isNull);
        expect(CircuitRegistry.instance.descriptors.single.debugTag, isNull);

        await circuit.dispose();
      },
    );
  });

  group('VM Service Extension Registration & Lifecycle', () {
    test('extensions are disabled by default until registered', () {
      expect(CircuitRegistry.instance.isEnabled, isFalse);
    });

    test('registerVmServiceExtensions enables extensions and unregister disables them', () {
      expect(CircuitRegistry.instance.isEnabled, isFalse);

      CircuitRegistry.instance.registerVmServiceExtensions();
      expect(CircuitRegistry.instance.isEnabled, isTrue);

      CircuitRegistry.instance.unregisterVmServiceExtensions();
      expect(CircuitRegistry.instance.isEnabled, isFalse);
    });
  });

  group('VM Service Extension Handlers', () {
    setUp(() {
      CircuitRegistry.instance.registerVmServiceExtensions();
    });

    test(
      'handleGetCircuits returns valid JSON with circuit descriptors',
      () async {
        final responseEmpty = await CircuitRegistry.instance.handleGetCircuits(
          'ext.circuitry.getCircuits',
          const {},
        );
        final jsonEmpty =
            jsonDecode(responseEmpty.result!) as Map<String, dynamic>;
        expect(jsonEmpty['circuits'], isEmpty);

        final circuit = await Circuit.build([
          Wire(() => Config('db.internal')),
          AsyncWire(() async => AsyncService('async-data')),
        ], debugTag: 'core');

        final response = await CircuitRegistry.instance.handleGetCircuits(
          'ext.circuitry.getCircuits',
          const {},
        );
        final json = jsonDecode(response.result!) as Map<String, dynamic>;
        final circuits = json['circuits'] as List<dynamic>;
        expect(circuits.length, 1);

        final first = circuits.first as Map<String, dynamic>;
        expect(first['id'], 'circuit_0');
        expect(first['debugTag'], 'core');
        expect(first['wireCount'], 2);
        expect(
          first['initializedWireCount'],
          1,
        ); // AsyncService initialized during build
        expect(first['isDisposed'], isFalse);

        await circuit.dispose();
      },
    );

    test(
      'handleGetCircuitGraph returns invalidParams when id is missing',
      () async {
        final response = await CircuitRegistry.instance.handleGetCircuitGraph(
          'ext.circuitry.getCircuitGraph',
          const {},
        );
        expect(
          response.errorCode,
          developer.ServiceExtensionResponse.invalidParams,
        );
        expect(response.errorDetail, contains('Missing required parameter'));
      },
    );

    test(
      'handleGetCircuitGraph returns extensionError when circuit is not found',
      () async {
        final response = await CircuitRegistry.instance.handleGetCircuitGraph(
          'ext.circuitry.getCircuitGraph',
          const {'id': 'non_existent'},
        );
        expect(
          response.errorCode,
          developer.ServiceExtensionResponse.extensionError,
        );
        expect(response.errorDetail, contains('not found in registry'));
      },
    );

    test('handleGetCircuitGraph returns complete serialized DAG schema and live status', () async {
      final circuit = await Circuit.build([
        Wire(() => Config('db.internal')),
        Wire(Logger.new),
        Wire.takes<Config>().takes<Logger>().to(
          (deps) => ApiService(deps.$1, deps.$2),
        ),
      ], debugTag: 'service_layer');

      final id = CircuitRegistry.instance.getId(circuit)!;
      final responseBefore = await CircuitRegistry.instance
          .handleGetCircuitGraph('ext.circuitry.getCircuitGraph', {
            'circuitId': id,
          });
      expect(responseBefore.errorCode, isNull);

      final jsonBefore =
          jsonDecode(responseBefore.result!) as Map<String, dynamic>;
      expect(jsonBefore['id'], id);
      expect(jsonBefore['debugTag'], 'service_layer');
      expect(jsonBefore['wireCount'], 3);
      expect(jsonBefore['maxWaveLevel'], 1);

      final wiresBefore = jsonBefore['wires'] as List<dynamic>;
      expect(wiresBefore.length, 3);
      for (final wire in wiresBefore) {
        expect((wire as Map<String, dynamic>)['isInitialized'], isFalse);
      }

      // Read ApiService to resolve dependencies
      circuit.get<ApiService>();

      final responseAfter = await CircuitRegistry.instance
          .handleGetCircuitGraph('ext.circuitry.getCircuitGraph', {'id': id});
      final jsonAfter =
          jsonDecode(responseAfter.result!) as Map<String, dynamic>;
      final wiresAfter = jsonAfter['wires'] as List<dynamic>;
      for (final wire in wiresAfter) {
        expect((wire as Map<String, dynamic>)['isInitialized'], isTrue);
      }

      await circuit.dispose();
    });

    test(
      'handleForceResolveWire validates parameters and forces wire resolution',
      () async {
        final circuit = await Circuit.build([
          Wire(() => Config('localhost')),
          Wire(Logger.new),
          Wire.takes<Config>().takes<Logger>().to(
            (deps) => ApiService(deps.$1, deps.$2),
          ),
        ]);

        final id = CircuitRegistry.instance.getId(circuit)!;

        // Missing parameters
        final missingIdResponse = await CircuitRegistry.instance
            .handleForceResolveWire('ext.circuitry.forceResolveWire', {
              'key': 'Config',
            });
        expect(
          missingIdResponse.errorCode,
          developer.ServiceExtensionResponse.invalidParams,
        );

        final missingKeyResponse = await CircuitRegistry.instance
            .handleForceResolveWire('ext.circuitry.forceResolveWire', {
              'id': id,
            });
        expect(
          missingKeyResponse.errorCode,
          developer.ServiceExtensionResponse.invalidParams,
        );

        // Non-existent circuit
        final invalidCircuitResponse = await CircuitRegistry.instance
            .handleForceResolveWire('ext.circuitry.forceResolveWire', {
              'id': 'circuit_999',
              'key': 'Config',
            });
        expect(
          invalidCircuitResponse.errorCode,
          developer.ServiceExtensionResponse.extensionError,
        );

        // Non-existent wire
        final invalidWireResponse = await CircuitRegistry.instance
            .handleForceResolveWire('ext.circuitry.forceResolveWire', {
              'id': id,
              'key': 'NonExistentService',
            });
        expect(
          invalidWireResponse.errorCode,
          developer.ServiceExtensionResponse.extensionError,
        );

        // Uninitialized before
        expect(circuit.isInitialized<ApiService>(), isFalse);
        expect(circuit.isInitialized<Config>(), isFalse);
        expect(circuit.isInitialized<Logger>(), isFalse);

        // Force resolve ApiService (which resolves Config and Logger too)
        final successResponse = await CircuitRegistry.instance
            .handleForceResolveWire('ext.circuitry.forceResolveWire', {
              'id': id,
              'key': 'ApiService',
            });
        expect(successResponse.errorCode, isNull);
        final json =
            jsonDecode(successResponse.result!) as Map<String, dynamic>;
        expect(json['success'], isTrue);
        expect(json['key'], 'ApiService');
        expect(json['initialized'], isTrue);

        expect(circuit.isInitialized<ApiService>(), isTrue);
        expect(circuit.isInitialized<Config>(), isTrue);
        expect(circuit.isInitialized<Logger>(), isTrue);

        // Already initialized resolves cleanly
        final alreadyInitResponse = await CircuitRegistry.instance
            .handleForceResolveWire('ext.circuitry.forceResolveWire', {
              'id': id,
              'key': 'ApiService',
            });
        expect(alreadyInitResponse.errorCode, isNull);

        await circuit.dispose();

        // Disposed circuit returns error
        final disposedResponse = await CircuitRegistry.instance
            .handleForceResolveWire('ext.circuitry.forceResolveWire', {
              'id': id,
              'key': 'ApiService',
            });
        expect(
          disposedResponse.errorCode,
          developer.ServiceExtensionResponse.extensionError,
        );
      },
    );

    test('handleForceResolveWire resolves tagged wires', () async {
      final circuit = await Circuit.build([
        Wire.tag(() => Config('tagged'), tag: _Scope.primary),
      ]);
      final id = CircuitRegistry.instance.getId(circuit)!;
      const key = 'Config#_Scope.primary';

      expect(
        circuit.isInitializedTagged<Config, _Scope>(_Scope.primary),
        isFalse,
      );

      final response = await CircuitRegistry.instance.handleForceResolveWire(
        'ext.circuitry.forceResolveWire',
        {'id': id, 'key': key},
      );
      expect(response.errorCode, isNull);
      final json = jsonDecode(response.result!) as Map<String, dynamic>;
      expect(json['success'], isTrue);
      expect(json['key'], key);
      expect(json['initialized'], isTrue);
      expect(
        circuit.isInitializedTagged<Config, _Scope>(_Scope.primary),
        isTrue,
      );

      await circuit.dispose();
    });

    test(
      'handleForceResolveWire returns extensionError when factory throws',
      () async {
        final circuit = await Circuit.build([
          Wire<_FailingService>(() => throw StateError('factory boom')),
        ]);
        final id = CircuitRegistry.instance.getId(circuit)!;

        final response = await CircuitRegistry.instance.handleForceResolveWire(
          'ext.circuitry.forceResolveWire',
          {'id': id, 'key': '_FailingService'},
        );
        expect(
          response.errorCode,
          developer.ServiceExtensionResponse.extensionError,
        );
        expect(response.errorDetail, contains('factory boom'));

        await circuit.dispose();
      },
    );

    test(
      'handleForceResolveWire rejects circuit still in building status',
      () async {
        final completer = Completer<AsyncService>();
        final buildFuture = Circuit.build([
          Wire(() => Config('localhost')),
          AsyncWire(() => completer.future),
        ]);
        final id = CircuitRegistry.instance.descriptors.single.id;

        final response = await CircuitRegistry.instance.handleForceResolveWire(
          'ext.circuitry.forceResolveWire',
          {'id': id, 'key': 'Config'},
        );
        expect(
          response.errorCode,
          developer.ServiceExtensionResponse.extensionError,
        );
        expect(response.errorDetail, contains('not ready'));
        expect(response.errorDetail, contains('building'));

        completer.complete(AsyncService('done'));
        final circuit = await buildFuture;
        await circuit.dispose();
      },
    );

    test('all handlers return extensionError when disabled', () async {
      final circuit = await Circuit.build([Wire(() => Config('localhost'))]);
      final id = CircuitRegistry.instance.getId(circuit)!;

      CircuitRegistry.instance.unregisterVmServiceExtensions();

      final circuitsResponse = await CircuitRegistry.instance.handleGetCircuits(
        'ext.circuitry.getCircuits',
        const {},
      );
      final graphResponse = await CircuitRegistry.instance
          .handleGetCircuitGraph('ext.circuitry.getCircuitGraph', {'id': id});
      final resolveResponse = await CircuitRegistry.instance
          .handleForceResolveWire('ext.circuitry.forceResolveWire', {
            'id': id,
            'key': 'Config',
          });

      for (final response in [
        circuitsResponse,
        graphResponse,
        resolveResponse,
      ]) {
        expect(
          response.errorCode,
          developer.ServiceExtensionResponse.extensionError,
        );
      }

      await circuit.dispose();
    });
  });

  group('CircuitDescriptor Value Semantics', () {
    test('supports equality, hashCode, status, and toJson formatting', () {
      const desc1 = CircuitDescriptor(
        id: 'circuit_0',
        debugTag: 'auth',
        wireCount: 5,
        initializedWireCount: 2,
        maxLevel: 1,
        isDisposed: false,
      );
      const desc2 = CircuitDescriptor(
        id: 'circuit_0',
        debugTag: 'auth',
        wireCount: 5,
        initializedWireCount: 2,
        maxLevel: 1,
        isDisposed: false,
        status: .ready,
      );
      const descDifferent = CircuitDescriptor(
        id: 'circuit_1',
        debugTag: 'auth',
        wireCount: 5,
        initializedWireCount: 2,
        maxLevel: 1,
        isDisposed: false,
      );
      const descBuilding = CircuitDescriptor(
        id: 'circuit_0',
        debugTag: 'auth',
        wireCount: 5,
        initializedWireCount: 2,
        maxLevel: 1,
        isDisposed: false,
        status: .building,
      );

      expect(desc1, equals(desc2));
      expect(desc1.hashCode, equals(desc2.hashCode));
      expect(desc1, isNot(equals(descDifferent)));
      expect(desc1, isNot(equals(descBuilding)));
      expect(desc1.hashCode, isNot(equals(descBuilding.hashCode)));

      final json = desc1.toJson();
      expect(json['id'], 'circuit_0');
      expect(json['debugTag'], 'auth');
      expect(json['wireCount'], 5);
      expect(json['initializedWireCount'], 2);
      expect(json['maxLevel'], 1);
      expect(json['isDisposed'], isFalse);
      expect(json['status'], 'ready');
      expect(descBuilding.toJson()['status'], 'building');
    });
  });

  group('No-Assert Mode (isDebugMode == false)', () {
    test('registry operations and VM extensions are no-ops', () async {
      final packageConfig = await Isolate.packageConfig;
      expect(packageConfig, isNotNull);

      final tempDir = await Directory.systemTemp.createTemp(
        'circuitry_no_assert_',
      );
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      final script = File('${tempDir.path}/check_no_assert.dart');
      await script.writeAsString('''
import 'package:circuitry/circuitry.dart';
import 'package:circuitry/src/utils.dart';

final class _Cfg;

void expectTrue(bool condition, String message) {
  if (!condition) {
    throw StateError(message);
  }
}

Future<void> main() async {
  expectTrue(!isDebugMode, 'Expected isDebugMode == false');

  final registry = CircuitRegistry.instance;
  expectTrue(!registry.isEnabled, 'Expected isEnabled == false initially');

  registry.registerVmServiceExtensions();
  expectTrue(
    !registry.isEnabled,
    'Expected registerVmServiceExtensions to be a no-op',
  );

  final circuit = await Circuit.build([Wire(_Cfg.new)], debugTag: 'ignored');
  expectTrue(
    registry.descriptors.isEmpty,
    'Expected descriptors to remain empty',
  );
  expectTrue(registry.getId(circuit) == null, 'Expected getId to return null');
  expectTrue(
    registry.register(circuit, debugTag: 'x').isEmpty,
    'Expected register to return empty string',
  );

  registry.unregisterVmServiceExtensions();
  expectTrue(
    !registry.isEnabled,
    'Expected unregisterVmServiceExtensions to be a no-op',
  );

  await circuit.dispose();
}
''');

      final result = await Process.run(Platform.resolvedExecutable, [
        '--packages=${packageConfig!.toFilePath()}',
        script.path,
      ]);
      expect(
        result.exitCode,
        0,
        reason: 'stdout: ${result.stdout}\nstderr: ${result.stderr}',
      );
    });
  });
}
