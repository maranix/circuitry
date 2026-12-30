import 'package:circuitry/circuitry.dart';
import 'package:test/test.dart';

const devDbToken = WireToken<DatabaseService>('dev');
const stagingDbToken = WireToken<DatabaseService>('staging');
const prodDbToken = WireToken<DatabaseService>('prod');
const adminUserToken = WireToken<UserService>('admin');
const persistentCacheToken = WireToken<CacheService>('persistent');
const prodLogToken = WireToken<LogAction>('prod');
const stagingEmailToken = WireToken<SendEmailAction>('staging');

enum CacheKind { fast, persistent }

final class DatabaseService([final String path = 'memory.db']);

final class CacheService([final CacheKind kind = CacheKind.fast]);

final class AuthService([final String secret = 'default-secret']);

final class UserService(final DatabaseService db);

final class OrderService(final DatabaseService db, final CacheService cache);

final class AppService(
  final DatabaseService db,
  final CacheService cache,
  final AuthService auth,
);

final class NotificationService([final String channel = 'alerts']);

final class ComplexAppService(
  final DatabaseService db,
  final CacheService cache,
  final AuthService auth,
  final NotificationService notifications,
);

final class GenerateIdAction implements CircuitAction {
  String call() => 'uuid-123';
}

final class LogAction implements CircuitAction {
  final bool verbose;
  const LogAction({this.verbose = false});
  void call(String message) {}
}

final class SendEmailAction implements CircuitAction {
  final DatabaseService db;
  final AuthService auth;
  SendEmailAction(this.db, this.auth);

  Future<bool> call(String recipient, {String? subject}) async => true;
}

void main() {
  group('WireKey and Wire Definition Specs', () {
    test('untagged sync Wire has (T, null) key and is a Wire', () {
      final wire = Wire(() => DatabaseService());
      expect(wire.key, equals((DatabaseService, null)));
      expect(wire.dependencies, isEmpty);
      expect(wire, isA<Wire<DatabaseService>>());
    });

    test('tokenized sync Wire has (T, token) key and is a Wire', () {
      final wire = Wire(() => DatabaseService('prod.db'), token: prodDbToken);
      expect(wire.key, equals((DatabaseService, prodDbToken)));
      expect(wire.dependencies, isEmpty);
      expect(wire, isA<Wire<DatabaseService>>());
    });

    test('untagged AsyncWire has (T, null) key and is an AsyncWire', () {
      final wire = AsyncWire(() async => DatabaseService());
      expect(wire.key, equals((DatabaseService, null)));
      expect(wire.dependencies, isEmpty);
      expect(wire, isA<AsyncWire<DatabaseService>>());
    });

    test('tokenized AsyncWire has (T, token) key and is an AsyncWire', () {
      final wire = AsyncWire(
        () async => DatabaseService('staging.db'),
        token: stagingDbToken,
      );
      expect(wire.key, equals((DatabaseService, stagingDbToken)));
      expect(wire.dependencies, isEmpty);
      expect(wire, isA<AsyncWire<DatabaseService>>());
    });
  });

  group('WireBuilder Accumulator Chaining', () {
    test('1-dep Wire.takes<A>() produces builder with single dependency', () {
      final builder = Wire.takes<DatabaseService>();
      final wire = builder.to(UserService.new);

      expect(wire.key, equals((UserService, null)));
      expect(wire.dependencies, equals([(DatabaseService, null)]));
      expect(wire, isA<Wire<UserService>>());
    });

    test(
      '1-dep Wire.takes(token) produces builder with tokenized dependency',
      () {
        final wire = Wire.takes(prodDbToken).to(UserService.new);

        expect(wire.key, equals((UserService, null)));
        expect(wire.dependencies, equals([(DatabaseService, prodDbToken)]));
      },
    );

    test('2-deps WireBuilder chains into (Acc, Next) accumulator', () {
      final wire = Wire.takes<DatabaseService>().takes<CacheService>().to(
        (deps) => OrderService(deps.$1, deps.$2),
      );

      expect(wire.key, equals((OrderService, null)));
      expect(
        wire.dependencies,
        equals([(DatabaseService, null), (CacheService, null)]),
      );
    });

    test('3-deps WireBuilder chains into ((Acc, Next1), Next2)', () {
      final wire = Wire.takes<DatabaseService>()
          .takes<CacheService>()
          .takes<AuthService>()
          .to((deps) {
            final ((db, cache), auth) = deps;
            return AppService(db, cache, auth);
          });

      expect(wire.key, equals((AppService, null)));
      expect(
        wire.dependencies,
        equals([
          (DatabaseService, null),
          (CacheService, null),
          (AuthService, null),
        ]),
      );
    });

    test('WireBuilder supports mixed untagged and tokenized dependencies', () {
      final wire = Wire.takes<DatabaseService>()
          .takes(persistentCacheToken)
          .to((deps) => OrderService(deps.$1, deps.$2));

      expect(wire.key, equals((OrderService, null)));
      expect(
        wire.dependencies,
        equals([(DatabaseService, null), (CacheService, persistentCacheToken)]),
      );
    });

    test('WireBuilder.to supports tokenized output wire', () {
      final wire = Wire.takes<DatabaseService>().to(
        UserService.new,
        token: adminUserToken,
      );

      expect(wire.key, equals((UserService, adminUserToken)));
      expect(wire.dependencies, equals([(DatabaseService, null)]));
    });
  });

  group('AsyncWireBuilder Accumulator Chaining', () {
    test('1-dep AsyncWire.takes<A>() produces async wire', () {
      final wire = AsyncWire.takes<DatabaseService>().to(
        (db) async => UserService(db),
      );

      expect(wire.key, equals((UserService, null)));
      expect(wire.dependencies, equals([(DatabaseService, null)]));
      expect(wire, isA<AsyncWire<UserService>>());
    });

    test('1-dep AsyncWire.takes(token) produces tokenized dependency', () {
      final wire = AsyncWire.takes(stagingDbToken)
          .to((db) async => UserService(db));

      expect(wire.key, equals((UserService, null)));
      expect(wire.dependencies, equals([(DatabaseService, stagingDbToken)]));
      expect(wire, isA<AsyncWire<UserService>>());
    });

    test('2-deps AsyncWireBuilder chains into (Acc, Next)', () {
      final wire = AsyncWire.takes<DatabaseService>().takes<CacheService>().to(
        (deps) async => OrderService(deps.$1, deps.$2),
      );

      expect(wire.key, equals((OrderService, null)));
      expect(
        wire.dependencies,
        equals([(DatabaseService, null), (CacheService, null)]),
      );
      expect(wire, isA<AsyncWire<OrderService>>());
    });

    test('AsyncWireBuilder.to supports tokenized output wire', () {
      final wire = AsyncWire.takes<DatabaseService>().to(
        (db) async => UserService(db),
        token: adminUserToken,
      );

      expect(wire.key, equals((UserService, adminUserToken)));
      expect(wire.dependencies, equals([(DatabaseService, null)]));
      expect(wire, isA<AsyncWire<UserService>>());
    });
  });

  group('disposeInstance Hook Handling', () {
    test('invokes onDispose with typed instance for Wire', () async {
      var disposed = false;
      final wire = Wire(
        () => DatabaseService(),
        onDispose: (instance) {
          disposed = true;
        },
      );

      final db = DatabaseService();
      await wire.disposeInstance(db);
      expect(disposed, isTrue);

      // Disposing non-matching instance does not invoke callback
      var otherDisposed = false;
      final otherWire = Wire(
        () => DatabaseService(),
        onDispose: (_) => otherDisposed = true,
      );
      await otherWire.disposeInstance('not a database service');
      expect(otherDisposed, isFalse);
    });

    test('invokes onDispose with typed instance for AsyncWire', () async {
      var disposed = false;
      final wire = AsyncWire(
        () async => DatabaseService(),
        onDispose: (instance) {
          disposed = true;
        },
      );

      final db = DatabaseService();
      await wire.disposeInstance(db);
      expect(disposed, isTrue);
    });
  });

  group('Unpacker Resolution Verification in Circuit', () {
    test('1-dep tear-off unpacks single dependency directly', () async {
      final circuit = await Circuit.build([
        Wire(() => DatabaseService('direct.db')),
        Wire.takes<DatabaseService>().to(UserService.new),
      ]);

      final user = circuit.get<UserService>();
      expect(user.db.path, equals('direct.db'));
    });

    test('2-deps unpacks (Acc, Next) tuple directly into closure', () async {
      final circuit = await Circuit.build([
        Wire(() => DatabaseService('multi.db')),
        Wire(() => CacheService(CacheKind.persistent)),
        Wire.takes<DatabaseService>().takes<CacheService>().to(
          (deps) => OrderService(deps.$1, deps.$2),
        ),
      ]);

      final order = circuit.get<OrderService>();
      expect(order.db.path, equals('multi.db'));
      expect(order.cache.kind, equals(CacheKind.persistent));
    });

    test('3-deps unpacks ((Acc, Next1), Next2) nested record tuple', () async {
      final circuit = await Circuit.build([
        Wire(() => DatabaseService('app.db')),
        Wire(() => CacheService(CacheKind.fast)),
        Wire(() => AuthService('app-secret')),
        Wire.takes<DatabaseService>()
            .takes<CacheService>()
            .takes<AuthService>()
            .to((deps) {
              final ((db, cache), auth) = deps;
              return AppService(db, cache, auth);
            }),
      ]);

      final app = circuit.get<AppService>();
      expect(app.db.path, equals('app.db'));
      expect(app.cache.kind, equals(CacheKind.fast));
      expect(app.auth.secret, equals('app-secret'));
    });

    test(
      '4-deps unpacks (((Acc, Next1), Next2), Next3) left-nested record tuple',
      () async {
        final circuit = await Circuit.build([
          Wire(() => DatabaseService('app.db')),
          Wire(() => CacheService(CacheKind.fast)),
          Wire(() => AuthService('app-secret')),
          Wire(() => NotificationService('push')),
          Wire.takes<DatabaseService>()
              .takes<CacheService>()
              .takes<AuthService>()
              .takes<NotificationService>()
              .to((deps) {
                final (((db, cache), auth), notifs) = deps;
                return ComplexAppService(db, cache, auth, notifs);
              }),
        ]);

        final app = circuit.get<ComplexAppService>();
        expect(app.db.path, equals('app.db'));
        expect(app.cache.kind, equals(CacheKind.fast));
        expect(app.auth.secret, equals('app-secret'));
        expect(app.notifications.channel, equals('push'));
      },
    );
  });

  group('TriggerWire and CircuitAction Specs', () {
    test('untagged TriggerWire has (T, null) key and is a TriggerWire', () {
      final wire = TriggerWire(GenerateIdAction.new);
      expect(wire.key, equals((GenerateIdAction, null)));
      expect(wire.dependencies, isEmpty);
      expect(wire, isA<TriggerWire<GenerateIdAction>>());
    });

    test('tokenized TriggerWire has (T, token) key and is a TriggerWire', () {
      final wire = TriggerWire(
        () => const LogAction(verbose: true),
        token: prodLogToken,
      );
      expect(wire.key, equals((LogAction, prodLogToken)));
      expect(wire.dependencies, isEmpty);
      expect(wire, isA<TriggerWire<LogAction>>());
    });

    test('TriggerWire.takes defines single dependency', () {
      final wire = TriggerWire.takes<DatabaseService>().to(
        (db) => SendEmailAction(db, AuthService()),
      );
      expect(wire.key, equals((SendEmailAction, null)));
      expect(wire.dependencies, equals([(DatabaseService, null)]));
    });

    test('TriggerWire.takes(token) defines tokenized dependency', () {
      final wire = TriggerWire.takes(prodDbToken).to(
        (db) => SendEmailAction(db, AuthService()),
        token: stagingEmailToken,
      );
      expect(wire.key, equals((SendEmailAction, stagingEmailToken)));
      expect(wire.dependencies, equals([(DatabaseService, prodDbToken)]));
    });

    test('TriggerWire multi-dependency accumulator chaining', () {
      final wire = TriggerWire.takes<DatabaseService>().takes<AuthService>().to(
        (deps) {
          final (db, auth) = deps;
          return SendEmailAction(db, auth);
        },
      );
      expect(wire.key, equals((SendEmailAction, null)));
      expect(
        wire.dependencies,
        equals([(DatabaseService, null), (AuthService, null)]),
      );
    });

    test('TriggerWire.disposeInstance triggers onDispose', () async {
      var disposed = false;
      final wire = TriggerWire(
        GenerateIdAction.new,
        onDispose: (action) {
          disposed = true;
        },
      );
      await wire.disposeInstance(GenerateIdAction());
      expect(disposed, isTrue);

      // Null or non-matching instance ignored
      var disposed2 = false;
      final wire2 = TriggerWire(
        GenerateIdAction.new,
        onDispose: (_) => disposed2 = true,
      );
      await wire2.disposeInstance(null);
      await wire2.disposeInstance('not-an-action');
      expect(disposed2, isFalse);
    });
  });

  group('WireKey Formatting Extension', () {
    test('formats untagged key as Type', () {
      const WireKey key = (DatabaseService, null);
      expect(key.format(), equals('DatabaseService'));
    });

    test('formats tokenized key as Type#name', () {
      const WireKey key = (DatabaseService, prodDbToken);
      expect(key.format(), equals('DatabaseService#prod'));
    });

    test('WireToken equality depends on both type and name', () {
      const stringToken = WireToken<String>('url');
      const intToken = WireToken<int>('url');
      const sameStringToken = WireToken<String>('url');

      expect(stringToken, equals(sameStringToken));
      expect(stringToken, isNot(equals(intToken)));
    });
  });
}
