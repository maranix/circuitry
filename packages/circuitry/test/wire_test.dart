import 'package:circuitry/circuitry.dart';
import 'package:test/test.dart';

enum Environment { dev, staging, prod }

enum Role { user, admin }

enum CacheKind { fast, persistent }

final class DatabaseService([final String path = 'memory.db']);

final class CacheService([final CacheKind kind = CacheKind.fast]);

final class AuthService([final String secret = 'default-secret']);

final class UserService(final DatabaseService db);

abstract interface class _UserStore {}

final class _SqlUserStore(final DatabaseService db) implements _UserStore;

abstract interface class _EmailAction implements CircuitAction {}

final class _SmtpEmailAction(final DatabaseService db) implements _EmailAction;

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

    test('tagged sync Wire has (T, tag) key and is a Wire', () {
      final wire = Wire.tag(
        () => DatabaseService('prod.db'),
        tag: Environment.prod,
      );
      expect(wire.key, equals((DatabaseService, Environment.prod)));
      expect(wire.dependencies, isEmpty);
      expect(wire, isA<Wire<DatabaseService>>());
    });

    test('untagged AsyncWire has (T, null) key and is an AsyncWire', () {
      final wire = AsyncWire(() async => DatabaseService());
      expect(wire.key, equals((DatabaseService, null)));
      expect(wire.dependencies, isEmpty);
      expect(wire, isA<AsyncWire<DatabaseService>>());
    });

    test('tagged AsyncWire has (T, tag) key and is an AsyncWire', () {
      final wire = AsyncWire.tag(
        () async => DatabaseService('staging.db'),
        tag: Environment.staging,
      );
      expect(wire.key, equals((DatabaseService, Environment.staging)));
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

    test('1-dep Wire.takesTagged<A, K>(tag) produces builder with tagged dependency', () {
      final wire = Wire.takesTagged<DatabaseService, Environment>(
        Environment.prod,
      ).to(UserService.new);

      expect(wire.key, equals((UserService, null)));
      expect(wire.dependencies, equals([(DatabaseService, Environment.prod)]));
    });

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

    test('WireBuilder supports mixed untagged and tagged dependencies', () {
      final wire = Wire.takes<DatabaseService>()
          .takesTagged<CacheService, CacheKind>(CacheKind.persistent)
          .to((deps) => OrderService(deps.$1, deps.$2));

      expect(wire.key, equals((OrderService, null)));
      expect(
        wire.dependencies,
        equals([(DatabaseService, null), (CacheService, CacheKind.persistent)]),
      );
    });

    test('WireBuilder.toTagged supports tagged output wire', () {
      final wire = Wire.takes<DatabaseService>().toTagged(
        UserService.new,
        tag: Role.admin,
      );

      expect(wire.key, equals((UserService, Role.admin)));
      expect(wire.dependencies, equals([(DatabaseService, null)]));
    });

    test(
      'WireBuilder.to<Interface>() binds concrete subtype with one type arg',
      () {
        final wire = Wire.takes<DatabaseService>().to<_UserStore>(
          (db) => _SqlUserStore(db),
        );

        expect(wire.key, equals((_UserStore, null)));
        expect(wire, isA<Wire<_UserStore>>());
      },
    );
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

    test('1-dep AsyncWire.takesTagged<A, K>() produces tagged dependency', () {
      final wire = AsyncWire.takesTagged<DatabaseService, Environment>(
        Environment.staging,
      ).to((db) async => UserService(db));

      expect(wire.key, equals((UserService, null)));
      expect(
        wire.dependencies,
        equals([(DatabaseService, Environment.staging)]),
      );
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

    test('AsyncWireBuilder.toTagged supports tagged output wire', () {
      final wire = AsyncWire.takes<DatabaseService>().toTagged(
        (db) async => UserService(db),
        tag: Role.admin,
      );

      expect(wire.key, equals((UserService, Role.admin)));
      expect(wire.dependencies, equals([(DatabaseService, null)]));
      expect(wire, isA<AsyncWire<UserService>>());
    });

    test('AsyncWireBuilder.to<Interface>() binds concrete subtype with one type arg', () {
      final wire = AsyncWire.takes<DatabaseService>().to<_UserStore>(
        (db) async => _SqlUserStore(db),
      );

      expect(wire.key, equals((_UserStore, null)));
      expect(wire, isA<AsyncWire<_UserStore>>());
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

    test('tagged TriggerWire has (T, tag) key and is a TriggerWire', () {
      final wire = TriggerWire.tag(
        () => const LogAction(verbose: true),
        tag: Environment.prod,
      );
      expect(wire.key, equals((LogAction, Environment.prod)));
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

    test('TriggerWire.takesTagged defines tagged dependency', () {
      final wire =
          TriggerWire.takesTagged<DatabaseService, Environment>(
            Environment.prod,
          ).toTagged(
            (db) => SendEmailAction(db, AuthService()),
            tag: Environment.staging,
          );
      expect(wire.key, equals((SendEmailAction, Environment.staging)));
      expect(wire.dependencies, equals([(DatabaseService, Environment.prod)]));
    });

    test('TriggerWireBuilder.to<Interface>() binds concrete action subtype with one type arg', () {
      final wire = TriggerWire.takes<DatabaseService>().to<_EmailAction>(
        (db) => _SmtpEmailAction(db),
      );
      expect(wire.key, equals((_EmailAction, null)));
      expect(wire, isA<TriggerWire<_EmailAction>>());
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

    test('formats tagged key as Type#tag', () {
      const WireKey key = (DatabaseService, Environment.prod);
      expect(key.format(), equals('DatabaseService#Environment.prod'));
    });
  });
}
