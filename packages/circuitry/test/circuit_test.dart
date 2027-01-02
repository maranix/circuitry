import 'dart:async';

import 'package:circuitry/circuitry.dart';
import 'package:test/test.dart';

enum Environment { dev, staging, prod }

final class DatabaseService(
  final String path, [
  final void Function(String event)? onLog,
]) {
  void dispose() {
    onLog?.call('dispose:DatabaseService($path)');
  }
}

final class CacheService(
  final String name, [
  final void Function(String event)? onLog,
]) {
  void dispose() {
    onLog?.call('dispose:CacheService($name)');
  }
}

final class UserService(
  final DatabaseService db, [
  final void Function(String event)? onLog,
]) {
  void dispose() {
    onLog?.call('dispose:UserService');
  }
}

final class OrderService(
  final UserService user,
  final CacheService cache, [
  final void Function(String event)? onLog,
]) {
  void dispose() {
    onLog?.call('dispose:OrderService');
  }
}

final class ConfigService(
  final String env, [
  final void Function(String event)? onLog,
]) {
  void dispose() {
    onLog?.call('dispose:ConfigService');
  }
}

final class LoggerService([final void Function(String event)? onLog]) {
  void dispose() {
    onLog?.call('dispose:LoggerService');
  }
}

final class SessionService(
  final CacheService cache, [
  final void Function(String event)? onLog,
]) {
  void dispose() {
    onLog?.call('dispose:SessionService');
  }
}

final class AnalyticsService(
  final UserService user,
  final SessionService session, [
  final void Function(String event)? onLog,
]) {
  void dispose() {
    onLog?.call('dispose:AnalyticsService');
  }
}

final class AppCoordinator(
  final AnalyticsService analytics,
  final OrderService order, [
  final void Function(String event)? onLog,
]) {
  void dispose() {
    onLog?.call('dispose:AppCoordinator');
  }
}

final class CounterAction implements CircuitAction {
  int count = 0;
  int call() => ++count;
}

final class AsyncSumAction implements CircuitAction {
  Future<int> call(int a, int b) async => a + b;
}

final class GreetUserAction implements CircuitAction {
  final UserService user;
  final void Function(String event)? onLog;
  GreetUserAction(this.user, [this.onLog]);

  String call({String? title}) => '${title != null ? '$title ' : ''}User';

  void dispose() {
    onLog?.call('dispose:GreetUserAction');
  }
}

final class CheckDbAction(final DatabaseService db) implements CircuitAction {
  String call() => db.path;
}

void main() {
  group('Circuit DAG Validation', () {
    test(
      'throws DuplicateWireException when registering duplicate untagged wires',
      () async {
        expect(
          () => Circuit.build([
            Wire(() => DatabaseService('db1')),
            Wire(() => DatabaseService('db2')),
          ]),
          throwsA(
            isA<DuplicateWireException>().having(
              (e) => e.key,
              'key',
              equals((DatabaseService, null)),
            ),
          ),
        );
      },
    );

    test(
      'throws DuplicateWireException when registering duplicate tagged wires',
      () async {
        expect(
          () => Circuit.build([
            Wire.tag(() => DatabaseService('prod1'), tag: Environment.prod),
            Wire.tag(() => DatabaseService('prod2'), tag: Environment.prod),
          ]),
          throwsA(
            isA<DuplicateWireException>().having(
              (e) => e.key,
              'key',
              equals((DatabaseService, Environment.prod)),
            ),
          ),
        );
      },
    );

    test(
      'allows untagged wire and tagged wire of same underlying type',
      () async {
        final circuit = await Circuit.build([
          Wire(() => DatabaseService('default.db')),
          Wire.tag(() => DatabaseService('prod.db'), tag: Environment.prod),
        ]);

        final defaultDb = circuit.get<DatabaseService>();
        final prodDb = circuit.getTagged<DatabaseService, Environment>(
          Environment.prod,
        );

        expect(defaultDb.path, equals('default.db'));
        expect(prodDb.path, equals('prod.db'));
        expect(identical(defaultDb, prodDb), isFalse);
      },
    );

    test('allows multiple distinct tags for same underlying type', () async {
      final circuit = await Circuit.build([
        Wire.tag(() => DatabaseService('dev.db'), tag: Environment.dev),
        Wire.tag(() => DatabaseService('prod.db'), tag: Environment.prod),
      ]);

      final devDb = circuit.getTagged<DatabaseService, Environment>(
        Environment.dev,
      );
      final prodDb = circuit.getTagged<DatabaseService, Environment>(
        Environment.prod,
      );

      expect(devDb.path, equals('dev.db'));
      expect(prodDb.path, equals('prod.db'));
    });

    test('throws MissingWireException when dependency is missing', () async {
      expect(
        () =>
            Circuit.build([Wire.takes<DatabaseService>().to(UserService.new)]),
        throwsA(
          isA<MissingWireException>()
              .having(
                (e) => e.missingKey,
                'missingKey',
                equals((DatabaseService, null)),
              )
              .having(
                (e) => e.requiredBy,
                'requiredBy',
                equals((UserService, null)),
              ),
        ),
      );
    });

    test(
      'throws CircularDependencyException for direct 2-node cycle',
      () async {
        expect(
          () => Circuit.build([
            Wire.takes<CacheService>().to((cache) => DatabaseService('cyclic')),
            Wire.takes<DatabaseService>().to((db) => CacheService('cyclic')),
          ]),
          throwsA(
            isA<CircularDependencyException>().having(
              (e) => e.cycle,
              'cycle',
              equals([
                (DatabaseService, null),
                (CacheService, null),
                (DatabaseService, null),
              ]),
            ),
          ),
        );
      },
    );

    test('throws CircularDependencyException for 3-node cycle', () async {
      expect(
        () => Circuit.build([
          Wire.takes<CacheService>().to((cache) => DatabaseService('a')),
          Wire.takes<DatabaseService>().to((db) => UserService(db)),
          Wire.takes<UserService>().to((user) => CacheService('c')),
        ]),
        throwsA(
          isA<CircularDependencyException>().having(
            (e) => e.cycle,
            'cycle',
            isNotEmpty,
          ),
        ),
      );
    });

    test('throws CircularDependencyException for self-cycle', () async {
      expect(
        () => Circuit.build([
          Wire.takes<DatabaseService>().to((db) => DatabaseService('self')),
        ]),
        throwsA(
          isA<CircularDependencyException>().having(
            (e) => e.cycle,
            'cycle',
            equals([(DatabaseService, null), (DatabaseService, null)]),
          ),
        ),
      );
    });
  });

  group('Parallel Topological Wave Execution', () {
    test('resolves independent AsyncWires in parallel in Wave 0', () async {
      final completer1 = Completer<void>();
      final completer2 = Completer<void>();
      var wire1Started = false;
      var wire2Started = false;

      final circuitFuture = Circuit.build([
        AsyncWire(() async {
          wire1Started = true;
          await completer1.future;
          return DatabaseService('async1.db');
        }),
        AsyncWire(() async {
          wire2Started = true;
          await completer2.future;
          return CacheService('asyncCache');
        }),
      ]);

      // Yield event loop so both async factories start execution
      await Future<void>.delayed(Duration.zero);

      // Both must have started execution concurrently in parallel wave 0
      expect(wire1Started, isTrue);
      expect(wire2Started, isTrue);

      completer1.complete();
      completer2.complete();

      final circuit = await circuitFuture;
      expect(circuit.get<DatabaseService>().path, equals('async1.db'));
      expect(circuit.get<CacheService>().name, equals('asyncCache'));
    });

    test(
      'resolves multi-wave async dependencies in topological order',
      () async {
        final log = <String>[];

        final circuit = await Circuit.build([
          AsyncWire(() async {
            log.add('wave0:DatabaseService');
            return DatabaseService('db');
          }),
          AsyncWire.takes<DatabaseService>().to((db) async {
            log.add('wave1:UserService');
            return UserService(db);
          }),
        ]);

        expect(log, equals(['wave0:DatabaseService', 'wave1:UserService']));
        expect(circuit.get<UserService>().db.path, equals('db'));
      },
    );

    test(
      'AsyncWire lazily evaluates required sync Wire during build',
      () async {
        var syncCreated = false;

        final circuit = await Circuit.build([
          Wire(() {
            syncCreated = true;
            return DatabaseService('lazy-sync.db');
          }),
          AsyncWire.takes<DatabaseService>().to((db) async {
            return UserService(db);
          }),
        ]);

        expect(syncCreated, isTrue);
        expect(circuit.get<UserService>().db.path, equals('lazy-sync.db'));
      },
    );

    test('diamond graph with mixed async and sync wires', () async {
      final circuit = await Circuit.build([
        AsyncWire(() async => DatabaseService('diamond.db')),
        Wire.takes<DatabaseService>().to((db) => UserService(db)),
        AsyncWire.takes<DatabaseService>().to(
          (db) async => CacheService(db.path),
        ),
        AsyncWire.takes<UserService>().takes<CacheService>().to(
          (deps) async => OrderService(deps.$1, deps.$2),
        ),
      ]);

      final order = circuit.get<OrderService>();
      expect(order.user.db.path, equals('diamond.db'));
      expect(order.cache.name, equals('diamond.db'));
    });

    test('cleans up previously initialized instances if an AsyncWire fails during build', () async {
      var dbDisposed = false;
      var syncDisposed = false;

      AsyncInitializationException? caught;
      try {
        await Circuit.build([
          Wire(
            () => ConfigService('prod'),
            onDispose: (_) => syncDisposed = true,
          ),
          AsyncWire.takes<ConfigService>().to(
            (cfg) async => DatabaseService('${cfg.env}.db'),
            onDispose: (_) => dbDisposed = true,
          ),
          AsyncWire.takes<DatabaseService>().to<UserService>((db) async {
            throw StateError('Initialization failure in wave 2');
          }),
        ]);
      } on AsyncInitializationException catch (e) {
        caught = e;
      }

      expect(caught, isNotNull);
      expect(caught!.keys, equals([(UserService, null)]));
      expect(
        caught.errors,
        equals([
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('wave 2'),
          ),
        ]),
      );
      expect(caught.stackTraces, hasLength(1));
      expect(caught.stackTraces.single.toString(), isNotEmpty);

      final formatted = caught.toString();
      expect(formatted, contains('AsyncInitializationException'));
      expect(formatted, contains('1 failure(s)'));
      expect(formatted, contains('UserService'));
      expect(formatted, contains('wave 2'));
      expect(
        formatted,
        contains(caught.stackTraces.single.toString().split('\n').first),
      );

      // Verify that wave 0 sync wire and wave 1 async wire were cleanly disposed
      expect(dbDisposed, isTrue);
      expect(syncDisposed, isTrue);
    });

    test('waits for all in-flight wires in a failing wave to settle before rollback', () async {
      final slowCompleter = Completer<void>();
      var earlyDisposed = false;
      var slowDisposed = false;
      var buildFinished = false;

      final buildFuture = Circuit.build([
        AsyncWire(
          () async => ConfigService('early'),
          onDispose: (_) => earlyDisposed = true,
        ),
        AsyncWire(() async {
          await slowCompleter.future;
          return DatabaseService('slow.db');
        }, onDispose: (_) => slowDisposed = true),
        AsyncWire<CacheService>(() async {
          await Future<void>.delayed(Duration.zero);
          throw StateError('Wave failure');
        }),
      ]);
      unawaited(
        buildFuture.then(
          (_) => buildFinished = true,
          onError: (Object _) => buildFinished = true,
        ),
      );

      // Wait until the failing wire has thrown while the slow wire is still in flight.
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(buildFinished, isFalse);
      expect(earlyDisposed, isFalse);
      expect(slowDisposed, isFalse);

      slowCompleter.complete();

      AsyncInitializationException? caught;
      try {
        await buildFuture;
      } on AsyncInitializationException catch (e) {
        caught = e;
      }

      expect(caught, isNotNull);
      expect(caught!.keys, equals([(CacheService, null)]));
      expect(caught.errors, hasLength(1));
      expect(
        caught.errors.single,
        isA<StateError>().having(
          (e) => e.message,
          'message',
          equals('Wave failure'),
        ),
      );
      expect(caught.stackTraces, hasLength(1));
      expect(caught.toString(), contains('CacheService'));
      expect(caught.toString(), contains('Wave failure'));
      expect(earlyDisposed, isTrue);
      expect(slowDisposed, isTrue);
    });

    test('rollback preserves reverse topological order across Wave 0 sync and Wave 1 async dependent', () async {
      final slowCompleter = Completer<void>();
      final log = <String>[];

      final buildFuture = Circuit.build([
        Wire(
          () => ConfigService('prod', log.add),
          onDispose: (inst) => inst.dispose(),
        ),
        AsyncWire.takes<ConfigService>().to((cfg) async {
          await slowCompleter.future;
          return DatabaseService('${cfg.env}.db', log.add);
        }, onDispose: (inst) => inst.dispose()),
        AsyncWire.takes<ConfigService>().to<CacheService>((_) async {
          throw StateError('Wave 1 async failure');
        }),
      ]);

      await Future<void>.delayed(Duration.zero);
      expect(log, isEmpty);

      slowCompleter.complete();

      await expectLater(
        buildFuture,
        throwsA(
          isA<AsyncInitializationException>().having(
            (e) => e.keys,
            'keys',
            equals([(CacheService, null)]),
          ),
        ),
      );

      expect(
        log,
        equals(['dispose:DatabaseService(prod.db)', 'dispose:ConfigService']),
      );
    });

    test('collects multiple failing async wires in the same wave into a single AsyncInitializationException', () async {
      final slowCompleter = Completer<void>();

      final buildFuture = Circuit.build([
        AsyncWire<DatabaseService>(() async {
          throw StateError('Initial failure');
        }),
        AsyncWire<CacheService>(() async {
          await slowCompleter.future;
          throw const FormatException('Secondary late failure');
        }),
      ]);

      await Future<void>.delayed(Duration.zero);
      slowCompleter.complete();

      AsyncInitializationException? caught;
      try {
        await buildFuture;
      } on AsyncInitializationException catch (e) {
        caught = e;
      }

      expect(caught, isNotNull);
      expect(
        caught!.keys,
        equals([(DatabaseService, null), (CacheService, null)]),
      );
      expect(caught.errors, hasLength(2));
      expect(
        caught.errors[0],
        isA<StateError>().having(
          (e) => e.message,
          'message',
          equals('Initial failure'),
        ),
      );
      expect(
        caught.errors[1],
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          equals('Secondary late failure'),
        ),
      );
      expect(caught.stackTraces, hasLength(2));
      expect(caught.stackTraces[0].toString(), isNotEmpty);
      expect(caught.stackTraces[1].toString(), isNotEmpty);

      final formatted = caught.toString();
      expect(formatted, contains('AsyncInitializationException'));
      expect(formatted, contains('2 failure(s)'));
      expect(formatted, contains('[0] DatabaseService:'));
      expect(formatted, contains('Initial failure'));
      expect(formatted, contains('[1] CacheService:'));
      expect(formatted, contains('Secondary late failure'));
      expect(
        formatted,
        contains(caught.stackTraces[0].toString().split('\n').first),
      );
      expect(
        formatted,
        contains(caught.stackTraces[1].toString().split('\n').first),
      );
    });

    test('sync Wire failure required by an AsyncWire rolls back initialized instances and throws AsyncInitializationException', () async {
      var configDisposed = false;

      AsyncInitializationException? caught;
      try {
        await Circuit.build([
          AsyncWire(
            () async => ConfigService('prod'),
            onDispose: (_) => configDisposed = true,
          ),
          Wire.takes<ConfigService>().to<DatabaseService>((_) {
            throw const FormatException('Sync dependency failed');
          }),
          AsyncWire.takes<DatabaseService>().to((db) async => UserService(db)),
        ]);
      } on AsyncInitializationException catch (e) {
        caught = e;
      }

      expect(caught, isNotNull);
      expect(caught!.keys, equals([(UserService, null)]));
      expect(caught.errors, hasLength(1));
      expect(
        caught.errors.single,
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          equals('Sync dependency failed'),
        ),
      );
      expect(caught.stackTraces, hasLength(1));
      expect(caught.toString(), contains('UserService'));
      expect(caught.toString(), contains('Sync dependency failed'));
      expect(configDisposed, isTrue);
    });

    test('6-level deep diamond DAG with mixed async and sync wires', () async {
      final log = <String>[];

      // Level 0: ConfigService (sync), LoggerService (async)
      // Level 1: DatabaseService (async, depends on LoggerService)
      // Level 2: CacheService (sync, depends on DatabaseService), UserService (async, depends on DatabaseService)
      // Level 3: SessionService (async, depends on CacheService), OrderService (sync, depends on UserService & CacheService)
      // Level 4: AnalyticsService (async, depends on UserService & SessionService)
      // Level 5: AppCoordinator (sync, depends on AnalyticsService & OrderService)
      final circuit = await Circuit.build([
        Wire(
          () => ConfigService('deep-env', log.add),
          onDispose: (inst) => inst.dispose(),
        ),
        AsyncWire(
          () async => LoggerService(log.add),
          onDispose: (inst) => inst.dispose(),
        ),
        AsyncWire.takes<LoggerService>().to(
          (logger) async => DatabaseService('deep.db', log.add),
          onDispose: (inst) => inst.dispose(),
        ),
        Wire.takes<DatabaseService>().to(
          (db) => CacheService('deepCache', log.add),
          onDispose: (inst) => inst.dispose(),
        ),
        AsyncWire.takes<DatabaseService>().to(
          (db) async => UserService(db, log.add),
          onDispose: (inst) => inst.dispose(),
        ),
        AsyncWire.takes<CacheService>().to(
          (cache) async => SessionService(cache, log.add),
          onDispose: (inst) => inst.dispose(),
        ),
        Wire.takes<UserService>().takes<CacheService>().to(
          (deps) => OrderService(deps.$1, deps.$2, log.add),
          onDispose: (inst) => inst.dispose(),
        ),
        AsyncWire.takes<UserService>().takes<SessionService>().to(
          (deps) async => AnalyticsService(deps.$1, deps.$2, log.add),
          onDispose: (inst) => inst.dispose(),
        ),
        Wire.takes<AnalyticsService>().takes<OrderService>().to(
          (deps) => AppCoordinator(deps.$1, deps.$2, log.add),
          onDispose: (inst) => inst.dispose(),
        ),
      ]);

      // Prior to reading AppCoordinator, only async wires and their sync dependencies are instantiated
      expect(circuit.isInitialized<AppCoordinator>(), isFalse);
      expect(circuit.isInitialized<AnalyticsService>(), isTrue);
      expect(circuit.isInitialized<SessionService>(), isTrue);
      expect(circuit.isInitialized<CacheService>(), isTrue);
      expect(circuit.isInitialized<UserService>(), isTrue);
      expect(circuit.isInitialized<DatabaseService>(), isTrue);
      expect(circuit.isInitialized<LoggerService>(), isTrue);
      expect(circuit.isInitialized<ConfigService>(), isFalse);

      final coordinator = circuit.get<AppCoordinator>();
      expect(coordinator.analytics.user.db.path, equals('deep.db'));
      expect(coordinator.order.cache.name, equals('deepCache'));
      expect(circuit.isInitialized<AppCoordinator>(), isTrue);

      await circuit.dispose();

      // Verify reverse topological wave disposal: Level 5 -> Level 4 -> Level 3 -> Level 2 -> Level 1 -> Level 0
      expect(log.indexOf('dispose:AppCoordinator'), equals(0));
      expect(
        log.indexOf('dispose:AnalyticsService'),
        greaterThan(log.indexOf('dispose:AppCoordinator')),
      );
      expect(
        log.indexOf('dispose:SessionService'),
        greaterThan(log.indexOf('dispose:AnalyticsService')),
      );
      expect(
        log.indexOf('dispose:OrderService'),
        greaterThan(log.indexOf('dispose:AnalyticsService')),
      );
      expect(
        log.indexOf('dispose:UserService'),
        greaterThan(log.indexOf('dispose:AnalyticsService')),
      );
      expect(
        log.indexOf('dispose:CacheService(deepCache)'),
        greaterThan(log.indexOf('dispose:SessionService')),
      );
      expect(
        log.indexOf('dispose:DatabaseService(deep.db)'),
        greaterThan(log.indexOf('dispose:CacheService(deepCache)')),
      );
      expect(
        log.indexOf('dispose:LoggerService'),
        greaterThan(log.indexOf('dispose:DatabaseService(deep.db)')),
      );
    });
  });

  group('Synchronous Runtime Reads and Laziness', () {
    test('sync wires are strictly lazily instantiated on first get', () async {
      var dbCreated = false;
      var userCreated = false;

      final circuit = await Circuit.build([
        Wire(() {
          dbCreated = true;
          return DatabaseService('lazy.db');
        }),
        Wire.takes<DatabaseService>().to((db) {
          userCreated = true;
          return UserService(db);
        }),
      ]);

      // Neither sync wire has been instantiated yet
      expect(dbCreated, isFalse);
      expect(userCreated, isFalse);
      expect(circuit.isInitialized<DatabaseService>(), isFalse);
      expect(circuit.isInitialized<UserService>(), isFalse);

      // Accessing UserService instantiates both UserService and its dependency DatabaseService
      final user = circuit.get<UserService>();
      expect(userCreated, isTrue);
      expect(dbCreated, isTrue);
      expect(circuit.isInitialized<UserService>(), isTrue);
      expect(circuit.isInitialized<DatabaseService>(), isTrue);

      // Repeated access returns identical instance without re-instantiation
      final userAgain = circuit.get<UserService>();
      expect(identical(user, userAgain), isTrue);
    });

    test('throws WireNotFoundException for unregistered wire', () async {
      final circuit = await Circuit.build([Wire(() => DatabaseService('db'))]);

      expect(
        () => circuit.get<CacheService>(),
        throwsA(
          isA<WireNotFoundException>().having(
            (e) => e.key,
            'key',
            equals((CacheService, null)),
          ),
        ),
      );

      expect(
        () => circuit.getTagged<DatabaseService, Environment>(Environment.prod),
        throwsA(
          isA<WireNotFoundException>().having(
            (e) => e.key,
            'key',
            equals((DatabaseService, Environment.prod)),
          ),
        ),
      );
    });

    test('sync factory error propagates and does not leave circuit in creating state', () async {
      var callCount = 0;
      final circuit = await Circuit.build([
        Wire<DatabaseService>(() {
          callCount++;
          if (callCount == 1) {
            throw const FormatException('Database file corrupted');
          }
          return DatabaseService('recovered.db');
        }),
      ]);

      expect(
        () => circuit.get<DatabaseService>(),
        throwsA(isA<FormatException>()),
      );

      // Subsequent call re-attempts cleanly without circular dependency false positive
      final db = circuit.get<DatabaseService>();
      expect(db.path, equals('recovered.db'));
    });

    test(
      'isInitializedTagged returns true only for initialized tagged singletons',
      () async {
        final circuit = await Circuit.build([
          Wire.tag(() => DatabaseService('dev.db'), tag: Environment.dev),
          Wire.tag(() => DatabaseService('prod.db'), tag: Environment.prod),
        ]);

        expect(
          circuit.isInitializedTagged<DatabaseService, Environment>(
            Environment.dev,
          ),
          isFalse,
        );
        expect(
          circuit.isInitializedTagged<DatabaseService, Environment>(
            Environment.prod,
          ),
          isFalse,
        );

        circuit.getTagged<DatabaseService, Environment>(Environment.dev);

        expect(
          circuit.isInitializedTagged<DatabaseService, Environment>(
            Environment.dev,
          ),
          isTrue,
        );
        expect(
          circuit.isInitializedTagged<DatabaseService, Environment>(
            Environment.prod,
          ),
          isFalse,
        );
      },
    );

    test('runtime creating cycle trims non-cycle prefix and returns unmodifiable cycle list', () async {
      late final Circuit circuit;
      circuit = await Circuit.build([
        Wire(() {
          circuit.get<DatabaseService>();
          return ConfigService('prefix');
        }),
        Wire(() {
          circuit.get<CacheService>();
          return DatabaseService('cycle-a');
        }),
        Wire(() {
          circuit.get<DatabaseService>();
          return CacheService('cycle-b');
        }),
      ]);
      addTearDown(circuit.dispose);

      CircularDependencyException? caught;
      try {
        circuit.get<ConfigService>();
      } on CircularDependencyException catch (e) {
        caught = e;
      }

      expect(caught, isNotNull);
      final cycle = caught!.cycle;
      expect(
        cycle,
        equals([
          (DatabaseService, null),
          (CacheService, null),
          (DatabaseService, null),
        ]),
      );
      expect(() => cycle.add((ConfigService, null)), throwsUnsupportedError);
    });

    test('nullable singletons cache null, report initialized, and pass null to onDispose', () async {
      var syncCalls = 0;
      var asyncCalls = 0;
      var syncDisposed = false;
      var asyncDisposed = false;
      String? disposedSyncValue = 'sentinel';
      int? disposedAsyncValue = 42;

      final circuit = await Circuit.build([
        Wire<String?>(
          () {
            syncCalls++;
            return null;
          },
          onDispose: (value) {
            syncDisposed = true;
            disposedSyncValue = value;
          },
        ),
        AsyncWire<int?>(
          () async {
            asyncCalls++;
            return null;
          },
          onDispose: (value) {
            asyncDisposed = true;
            disposedAsyncValue = value;
          },
        ),
      ]);

      expect(syncCalls, equals(0));
      expect(circuit.isInitialized<String?>(), isFalse);
      expect(asyncCalls, equals(1));
      expect(circuit.isInitialized<int?>(), isTrue);

      expect(circuit.get<String?>(), isNull);
      expect(circuit.isInitialized<String?>(), isTrue);
      expect(circuit.get<String?>(), isNull);
      expect(syncCalls, equals(1));

      expect(circuit.get<int?>(), isNull);
      expect(asyncCalls, equals(1));

      await circuit.dispose();

      expect(syncDisposed, isTrue);
      expect(disposedSyncValue, isNull);
      expect(asyncDisposed, isTrue);
      expect(disposedAsyncValue, isNull);
      expect(circuit.isInitialized<String?>(), isFalse);
      expect(circuit.isInitialized<int?>(), isFalse);
    });
  });

  group('Reverse Topological Wave Disposal', () {
    test('disposes initialized instances in reverse topological order (leaves -> roots)', () async {
      final log = <String>[];

      final circuit = await Circuit.build([
        Wire(
          () => DatabaseService('db', log.add),
          onDispose: (inst) => inst.dispose(),
        ),
        Wire(
          () => CacheService('cache', log.add),
          onDispose: (inst) => inst.dispose(),
        ),
        Wire.takes<DatabaseService>().to(
          (db) => UserService(db, log.add),
          onDispose: (inst) => inst.dispose(),
        ),
        Wire.takes<UserService>().takes<CacheService>().to(
          (deps) => OrderService(deps.$1, deps.$2, log.add),
          onDispose: (inst) => inst.dispose(),
        ),
      ]);

      // Initialize all nodes
      circuit.get<OrderService>();

      await circuit.dispose();

      // Disposal order: OrderService (level 2) -> UserService (level 1) -> DatabaseService & CacheService (level 0)
      expect(log.indexOf('dispose:OrderService'), equals(0));
      expect(log.indexOf('dispose:UserService'), equals(1));
      expect(
        log.indexOf('dispose:DatabaseService(db)'),
        greaterThan(log.indexOf('dispose:UserService')),
      );
      expect(
        log.indexOf('dispose:CacheService(cache)'),
        greaterThan(log.indexOf('dispose:OrderService')),
      );
    });

    test('disposal is idempotent and only executes once', () async {
      var disposeCount = 0;

      final circuit = await Circuit.build([
        Wire(() => DatabaseService('db'), onDispose: (_) => disposeCount++),
      ]);

      circuit.get<DatabaseService>();

      await circuit.dispose();
      await circuit.dispose();
      await circuit.dispose();

      expect(disposeCount, equals(1));
      expect(circuit.isDisposed, isTrue);
    });

    test('uninitialized sync wires are NOT disposed', () async {
      var dbDisposed = false;
      var cacheDisposed = false;

      final circuit = await Circuit.build([
        Wire(() => DatabaseService('db'), onDispose: (_) => dbDisposed = true),
        Wire(
          () => CacheService('cache'),
          onDispose: (_) => cacheDisposed = true,
        ),
      ]);

      // Only initialize DatabaseService
      circuit.get<DatabaseService>();

      await circuit.dispose();

      expect(dbDisposed, isTrue);
      expect(cacheDisposed, isFalse);
    });

    test('aggregates disposal failures into DisposalException while completing other cleanups', () async {
      var dbDisposed = false;
      var cacheDisposed = false;

      final circuit = await Circuit.build([
        Wire(
          () => DatabaseService('db'),
          onDispose: (_) {
            dbDisposed = true;
            throw StateError('DB close failure');
          },
        ),
        Wire(
          () => CacheService('cache'),
          onDispose: (_) {
            cacheDisposed = true;
            throw const FormatException('Cache flush failure');
          },
        ),
        Wire.takes<DatabaseService>().to(
          (db) => UserService(db),
          onDispose: (_) => throw RangeError('User cleanup failure'),
        ),
      ]);

      // Initialize UserService (which also initialises DatabaseService) and CacheService
      circuit.get<UserService>();
      circuit.get<CacheService>();

      DisposalException? caught;
      try {
        await circuit.dispose();
      } on DisposalException catch (e) {
        caught = e;
      }

      expect(caught, isNotNull);
      expect(caught!.errors, hasLength(3));
      expect(caught.stackTraces, hasLength(3));
      expect(
        caught.keys,
        unorderedEquals([
          (UserService, null),
          (DatabaseService, null),
          (CacheService, null),
        ]),
      );

      final formatted = caught.toString();
      expect(formatted, contains('DisposalException'));
      expect(formatted, contains('3 failure(s)'));
      expect(formatted, contains('UserService'));
      expect(formatted, contains('User cleanup failure'));
      expect(formatted, contains('DatabaseService'));
      expect(formatted, contains('DB close failure'));
      expect(formatted, contains('CacheService'));
      expect(formatted, contains('Cache flush failure'));
      for (var i = 0; i < caught.stackTraces.length; i++) {
        expect(formatted, contains('[$i] '));
        final traceLine = caught.stackTraces[i].toString().split('\n').first;
        expect(traceLine, isNotEmpty);
        expect(formatted, contains(traceLine));
      }

      // Verify that all instances still had their disposal callbacks invoked
      expect(dbDisposed, isTrue);
      expect(cacheDisposed, isTrue);
      expect(circuit.isDisposed, isTrue);
    });

    test('awaits async onDispose in parallel reverse wave order before starting parent wave', () async {
      final userCompleter = Completer<void>();
      final cacheCompleter = Completer<void>();
      final log = <String>[];

      final circuit = await Circuit.build([
        Wire(
          () => DatabaseService('db'),
          onDispose: (_) async => log.add('dispose:DatabaseService:start'),
        ),
        Wire.takes<DatabaseService>().to(
          (db) => UserService(db),
          onDispose: (_) async {
            log.add('dispose:UserService:start');
            await userCompleter.future;
            log.add('dispose:UserService:end');
          },
        ),
        Wire.takes<DatabaseService>().to(
          (_) => CacheService('cache'),
          onDispose: (_) async {
            log.add('dispose:CacheService:start');
            await cacheCompleter.future;
            log.add('dispose:CacheService:end');
          },
        ),
      ]);

      circuit.get<UserService>();
      circuit.get<CacheService>();

      final disposeFuture = circuit.dispose();
      await Future<void>.delayed(Duration.zero);

      expect(
        log,
        containsAll([
          'dispose:UserService:start',
          'dispose:CacheService:start',
        ]),
      );
      expect(log, isNot(contains('dispose:DatabaseService:start')));

      userCompleter.complete();
      await Future<void>.delayed(Duration.zero);
      expect(log, isNot(contains('dispose:DatabaseService:start')));

      cacheCompleter.complete();
      await disposeFuture;

      final dbStartIndex = log.indexOf('dispose:DatabaseService:start');
      expect(dbStartIndex, greaterThan(log.indexOf('dispose:UserService:end')));
      expect(
        dbStartIndex,
        greaterThan(log.indexOf('dispose:CacheService:end')),
      );
    });

    test('concurrent double dispose while async disposal is in flight invokes onDispose once', () async {
      final disposeCompleter = Completer<void>();
      var disposeCount = 0;

      final circuit = await Circuit.build([
        Wire(
          () => DatabaseService('db'),
          onDispose: (_) async {
            disposeCount++;
            await disposeCompleter.future;
          },
        ),
      ]);
      circuit.get<DatabaseService>();

      final first = circuit.dispose();
      final second = circuit.dispose();
      await Future<void>.delayed(Duration.zero);

      expect(disposeCount, equals(1));
      expect(circuit.isDisposed, isTrue);

      disposeCompleter.complete();
      await Future.wait([first, second]);

      expect(disposeCount, equals(1));
      expect(circuit.isDisposed, isTrue);
    });

    test('re-entrant dispose inside sync factory does not cache instance and invokes onDispose', () async {
      final disposedPaths = <String>[];
      Future<void>? pendingDispose;
      late final Circuit circuit;

      circuit = await Circuit.build([
        Wire(() {
          pendingDispose = circuit.dispose();
          return DatabaseService('reentrant.db');
        }, onDispose: (db) => disposedPaths.add(db.path)),
      ]);

      final db = circuit.get<DatabaseService>();
      await pendingDispose;

      expect(db.path, equals('reentrant.db'));
      expect(circuit.isDisposed, isTrue);
      expect(circuit.isInitialized<DatabaseService>(), isFalse);
      expect(disposedPaths, equals(['reentrant.db']));
      expect(
        () => circuit.get<DatabaseService>(),
        throwsA(isA<DisposedCircuitException>()),
      );
    });

    test('re-entrant dispose inside sync factory reports sync and async onDispose errors to zone', () async {
      final syncError = StateError('reentrant sync dispose failed');
      const asyncError = FormatException('reentrant async dispose failed');

      Future<void> runCase({required bool throwAsync}) async {
        final reported = <Object>[];
        final done = Completer<void>();
        Future<void>? pendingDispose;
        late final Circuit circuit;

        Future<int> failingAsyncDispose(DatabaseService _) =>
            Future<int>.error(asyncError);

        circuit = await Circuit.build([
          Wire(
            () {
              pendingDispose = circuit.dispose();
              return DatabaseService('reentrant-err.db');
            },
            onDispose: throwAsync
                ? failingAsyncDispose
                : (_) => throw syncError,
          ),
        ]);

        final db = runZonedGuarded(() => circuit.get<DatabaseService>(), (
          error,
          _,
        ) {
          reported.add(error);
          if (!done.isCompleted) done.complete();
        });
        await pendingDispose;
        await done.future.timeout(const Duration(seconds: 2));

        expect(db?.path, equals('reentrant-err.db'));
        expect(circuit.isDisposed, isTrue);
        expect(circuit.isInitialized<DatabaseService>(), isFalse);
        expect(reported, equals([throwAsync ? asyncError : syncError]));
      }

      await runCase(throwAsync: false);
      await runCase(throwAsync: true);
    });

    test('late-resolving AsyncWire reports onDispose error to zone after external dispose', () async {
      final gate = Completer<void>();
      final lateDisposeError = StateError('late async dispose failed');
      final reported = <Object>[];
      final errorSeen = Completer<void>();
      var disposedCalled = false;
      Circuit? buildingCircuit;

      final buildResult = runZonedGuarded(
        () async {
          final buildFuture = Circuit.build([
            AsyncWire(
              () async {
                await gate.future;
                return DatabaseService('late.db');
              },
              onDispose: (_) async {
                disposedCalled = true;
                throw lateDisposeError;
              },
            ),
          ], debugTag: 'late_dispose_test');

          // Yield once so onCircuitBuilding registers the in-flight circuit.
          await Future<void>.delayed(Duration.zero);
          final descriptor = CircuitRegistry.instance.descriptors.singleWhere(
            (d) => d.debugTag == 'late_dispose_test',
          );
          buildingCircuit = CircuitRegistry.instance.getCircuit(descriptor.id);
          await buildingCircuit!.dispose();
          gate.complete();
          await buildFuture;
          await errorSeen.future.timeout(const Duration(seconds: 2));
        },
        (error, _) {
          reported.add(error);
          if (!errorSeen.isCompleted) errorSeen.complete();
        },
      );

      await buildResult;

      expect(buildingCircuit, isNotNull);
      expect(buildingCircuit!.isDisposed, isTrue);
      expect(buildingCircuit!.isInitialized<DatabaseService>(), isFalse);
      expect(disposedCalled, isTrue);
      expect(reported, equals([same(lateDisposeError)]));
    });

    test(
      'get and getTagged throw DisposedCircuitException after disposal',
      () async {
        final circuit = await Circuit.build([
          Wire(() => DatabaseService('db')),
          Wire.tag(() => DatabaseService('prod.db'), tag: Environment.prod),
        ]);

        await circuit.dispose();

        expect(
          () => circuit.get<DatabaseService>(),
          throwsA(isA<DisposedCircuitException>()),
        );

        expect(
          () =>
              circuit.getTagged<DatabaseService, Environment>(Environment.prod),
          throwsA(isA<DisposedCircuitException>()),
        );
      },
    );

    test(
      'clears instance cache on dispose so instances can be garbage collected',
      () async {
        final circuit = await Circuit.build([
          Wire(() => DatabaseService('db')),
          Wire.tag(() => DatabaseService('prod.db'), tag: Environment.prod),
        ]);

        circuit.get<DatabaseService>();
        circuit.getTagged<DatabaseService, Environment>(Environment.prod);

        expect(circuit.isInitialized<DatabaseService>(), isTrue);
        expect(
          circuit.isInitializedTagged<DatabaseService, Environment>(
            Environment.prod,
          ),
          isTrue,
        );

        await circuit.dispose();

        expect(circuit.isInitialized<DatabaseService>(), isFalse);
        expect(
          circuit.isInitializedTagged<DatabaseService, Environment>(
            Environment.prod,
          ),
          isFalse,
        );
      },
    );

    test('disposal idempotency after error: subsequent dispose calls succeed safely without re-throwing', () async {
      var disposeCalls = 0;
      final circuit = await Circuit.build([
        Wire(
          () => DatabaseService('db'),
          onDispose: (_) {
            disposeCalls++;
            throw StateError('fail on dispose');
          },
        ),
      ]);
      circuit.get<DatabaseService>();

      // First call throws DisposalException
      await expectLater(circuit.dispose(), throwsA(isA<DisposalException>()));
      expect(disposeCalls, equals(1));
      expect(circuit.isDisposed, isTrue);

      // Second call is safe and idempotent no-op
      await circuit.dispose();
      expect(disposeCalls, equals(1));
    });
  });

  group('Empty and Edge-Case Circuits', () {
    test('builds empty circuit and disposes without error', () async {
      final circuit = await Circuit.build([]);
      expect(circuit.isDisposed, isFalse);

      expect(
        () => circuit.get<DatabaseService>(),
        throwsA(isA<WireNotFoundException>()),
      );

      await circuit.dispose();
      expect(circuit.isDisposed, isTrue);
    });
  });

  group('TriggerWire and CircuitAction Execution Specs', () {
    test('lazily instantiates action upon first get<T>()', () async {
      var factoryCalls = 0;
      final circuit = await Circuit.build([
        TriggerWire(() {
          factoryCalls++;
          return CounterAction();
        }),
      ]);

      expect(
        factoryCalls,
        equals(0),
        reason: 'Must not evaluate factory during build',
      );

      final action = circuit.get<CounterAction>();
      expect(factoryCalls, equals(1));
      expect(action(), equals(1));
      expect(action(), equals(2));
    });

    test(
      'retains action singleton instance across subsequent get calls',
      () async {
        var factoryCalls = 0;
        final circuit = await Circuit.build([
          TriggerWire(() {
            factoryCalls++;
            return CounterAction();
          }),
        ]);

        final first = circuit.get<CounterAction>();
        final second = circuit.get<CounterAction>();
        expect(identical(first, second), isTrue);
        expect(factoryCalls, equals(1));
      },
    );

    test('supports asynchronous action invocation', () async {
      final circuit = await Circuit.build([TriggerWire(AsyncSumAction.new)]);

      final sumAction = circuit.get<AsyncSumAction>();
      final result = await sumAction(15, 27);
      expect(result, equals(42));
    });

    test(
      'resolves actions with dependencies and supports named/optional args',
      () async {
        final circuit = await Circuit.build([
          Wire(() => DatabaseService('test.db')),
          Wire.takes<DatabaseService>().to((db) => UserService(db)),
          TriggerWire.takes<UserService>().to((user) => GreetUserAction(user)),
        ]);

        final greet = circuit.get<GreetUserAction>();
        expect(greet(title: 'Admin'), equals('Admin User'));
        expect(greet(), equals('User'));
      },
    );

    test('supports tagged actions via getTagged', () async {
      final circuit = await Circuit.build([
        TriggerWire.tag(CounterAction.new, tag: Environment.dev),
        TriggerWire.tag(CounterAction.new, tag: Environment.prod),
      ]);

      final devCounter = circuit.getTagged<CounterAction, Environment>(
        Environment.dev,
      );
      final prodCounter = circuit.getTagged<CounterAction, Environment>(
        Environment.prod,
      );

      expect(devCounter, isNot(same(prodCounter)));
      expect(devCounter(), equals(1));
      expect(prodCounter(), equals(1));
      expect(prodCounter(), equals(2));
      expect(devCounter(), equals(2));
    });

    test('disposes active action in reverse topological wave order', () async {
      final log = <String>[];
      final circuit = await Circuit.build([
        Wire(
          () => DatabaseService('app.db', log.add),
          onDispose: (db) => db.dispose(),
        ),
        Wire.takes<DatabaseService>().to(
          (db) => UserService(db, log.add),
          onDispose: (u) => u.dispose(),
        ),
        TriggerWire.takes<UserService>().to(
          (user) => GreetUserAction(user, log.add),
          onDispose: (action) => action.dispose(),
        ),
      ]);

      // Access action so it is initialized
      circuit.get<GreetUserAction>();

      await circuit.dispose();

      expect(
        log,
        equals([
          'dispose:GreetUserAction',
          'dispose:UserService',
          'dispose:DatabaseService(app.db)',
        ]),
      );
    });

    test(
      'uninstantiated action onDispose is not called during circuit disposal',
      () async {
        final log = <String>[];
        final circuit = await Circuit.build([
          TriggerWire(
            CounterAction.new,
            onDispose: (_) => log.add('disposed:CounterAction'),
          ),
        ]);

        await circuit.dispose();
        expect(log, isEmpty);
      },
    );

    test('detects circular dependency involving TriggerWire', () async {
      expect(
        () => Circuit.build([
          Wire.takes<GreetUserAction>().to(
            (action) => UserService(DatabaseService('db')),
          ),
          TriggerWire.takes<UserService>().to((user) => GreetUserAction(user)),
        ]),
        throwsA(isA<CircularDependencyException>()),
      );
    });

    test(
      'TriggerWire factory failure does not poison cache and retries cleanly',
      () async {
        var calls = 0;
        final circuit = await Circuit.build([
          TriggerWire<CounterAction>(() {
            calls++;
            if (calls == 1) {
              throw const FormatException('Action init failed');
            }
            return CounterAction();
          }),
        ]);
        addTearDown(circuit.dispose);

        expect(
          () => circuit.get<CounterAction>(),
          throwsA(isA<FormatException>()),
        );
        expect(circuit.isInitialized<CounterAction>(), isFalse);

        final action = circuit.get<CounterAction>();
        expect(calls, equals(2));
        expect(action(), equals(1));
        expect(circuit.isInitialized<CounterAction>(), isTrue);
      },
    );

    test(
      'TriggerWire depending on an AsyncWire resolves lazily after build',
      () async {
        var actionCreated = false;
        final circuit = await Circuit.build([
          AsyncWire(() async => DatabaseService('async-action.db')),
          TriggerWire.takes<DatabaseService>().to((db) {
            actionCreated = true;
            return CheckDbAction(db);
          }),
        ]);
        addTearDown(circuit.dispose);

        expect(actionCreated, isFalse);
        final action = circuit.get<CheckDbAction>();
        expect(actionCreated, isTrue);
        expect(action(), equals('async-action.db'));
      },
    );
  });

  group('Structured Failure Context', () {
    test(
      'AsyncInitializationException exposes waveLevel and rollbackErrors',
      () async {
        const rollbackError = FormatException('close failed');
        AsyncInitializationException? caught;

        try {
          await Circuit.build([
            AsyncWire<DatabaseService>(
              () async => DatabaseService('open.db'),
              onDispose: (_) => throw rollbackError,
            ),
            AsyncWire.takes<DatabaseService>().to<UserService>(
              (_) async => throw StateError('wave 1 boom'),
            ),
          ]);
        } on AsyncInitializationException catch (e) {
          caught = e;
        }

        expect(caught, isNotNull);
        expect(caught!.waveLevel, equals(1));
        expect(caught.keys, equals([(UserService, null)]));
        expect(caught.rollbackErrors, hasLength(1));

        final rollback = caught.rollbackErrors.single;
        expect(rollback.key, equals((DatabaseService, null)));
        expect(rollback.waveLevel, equals(0));
        expect(rollback.error, same(rollbackError));
        expect(rollback.toString(), contains('DatabaseService'));
        expect(rollback.toString(), contains('wave 0'));

        final formatted = caught.toString();
        expect(formatted, contains('Rollback disposal failures (1):'));
        expect(
          formatted,
          contains('DatabaseService (wave 0): FormatException: close failed'),
        );
      },
    );

    test(
      'DisposalException.entries attributes each failure to key and waveLevel',
      () async {
        final dbError = StateError('db close failed');
        const userError = FormatException('user close failed');
        final circuit = await Circuit.build([
          Wire<DatabaseService>(
            () => DatabaseService('root.db'),
            onDispose: (_) => throw dbError,
          ),
          Wire.takes<DatabaseService>().to(
            UserService.new,
            onDispose: (_) => throw userError,
          ),
        ]);
        circuit.get<UserService>();

        DisposalException? caught;
        try {
          await circuit.dispose();
        } on DisposalException catch (e) {
          caught = e;
        }

        expect(caught, isNotNull);
        expect(caught!.entries, hasLength(2));
        expect(caught.entries[0].key, equals((UserService, null)));
        expect(caught.entries[0].waveLevel, equals(1));
        expect(caught.entries[0].error, same(userError));
        expect(caught.entries[1].key, equals((DatabaseService, null)));
        expect(caught.entries[1].waveLevel, equals(0));
        expect(caught.entries[1].error, same(dbError));

        final formatted = caught.toString();
        expect(formatted, contains('UserService (wave 1):'));
        expect(formatted, contains('DatabaseService (wave 0):'));
      },
    );
  });
}
