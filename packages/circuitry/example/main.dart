import 'package:circuitry/circuitry.dart';

/// Supported deployment environments for tagged dependencies.
enum Environment { dev, prod }

/// Configuration class demonstrating primary constructors.
final class const DatabaseConfig({
  required final String host,
  required final int port,
});

/// Simulated database service with asynchronous initialization and disposal.
final class DatabaseService({
  required final DatabaseConfig config,
  required final String sessionId,
}) {
  static Future<DatabaseService> connect(DatabaseConfig config) async {
    // Simulate asynchronous connection handshake
    await Future<void>.delayed(const Duration(milliseconds: 10));
    return DatabaseService(
      config: config,
      sessionId: 'session-${config.host}-${config.port}',
    );
  }

  Future<void> close() async {
    // Teardown resource on circuit disposal
  }
}

/// Authentication service depending synchronously on [DatabaseService].
final class const AuthService({required final DatabaseService database}) {
  bool authenticate(String token) => token.isNotEmpty;
}

/// User domain service depending on both [AuthService] and [DatabaseService].
final class const UserService({
  required final AuthService auth,
  required final DatabaseService database,
}) {
  String getUserStatus(String userId) {
    if (!auth.authenticate(userId)) {
      return 'unauthenticated';
    }
    return '$userId: active (db: ${database.sessionId})';
  }
}

/// Callable action blueprint depending on [UserService].
final class const GreetUserAction(final UserService users)
    implements CircuitAction {
  String call(String userId) => 'Hello! ${users.getUserStatus(userId)}';
}

void main() async {
  // 1. Declare wires with synchronous, asynchronous, and tagged dependencies
  final devConfigWire = Wire.tag(
    () => const DatabaseConfig(host: 'localhost', port: 5432),
    tag: Environment.dev,
  );

  final prodConfigWire = Wire.tag(
    () => const DatabaseConfig(host: 'db.prod.internal', port: 5432),
    tag: Environment.prod,
  );

  // Asynchronous wire taking tagged DatabaseConfig with an onDispose hook
  final dbWire = AsyncWire.takesTagged<DatabaseConfig, Environment>(
    Environment.prod,
  ).to(DatabaseService.connect, onDispose: (db) => db.close());

  // Synchronous wire taking DatabaseService via a lambda factory
  // (required named parameters cannot be passed as a constructor tear-off).
  final authWire = Wire.takes<DatabaseService>().to(
    (db) => AuthService(database: db),
  );

  // Multi-dependency wire chaining AuthService and DatabaseService
  final userWire = Wire.takes<AuthService>().takes<DatabaseService>().to(
    (deps) => UserService(auth: deps.$1, database: deps.$2),
  );

  // Action singleton wire evaluated lazily on first get() and retained for reuse
  final greetUserWire = TriggerWire.takes<UserService>().to(
    GreetUserAction.new,
  );

  // 2. Validate DAG and compile circuit with parallel topological wave resolution
  final circuit = await Circuit.build([
    devConfigWire,
    prodConfigWire,
    dbWire,
    authWire,
    userWire,
    greetUserWire,
  ]);

  // 3. Synchronous O(1) instance lookup
  final userService = circuit.get<UserService>();
  // ignore: avoid_print
  print('User status: ${userService.getUserStatus('user-42')}');

  // 4. Lazy action singleton lookup and native callable invocation
  final greetUser = circuit.get<GreetUserAction>();
  // ignore: avoid_print
  print(greetUser('user-42'));

  // 5. Tagged lookups using Dart dot-shorthands for the Environment enum
  final devConfig = circuit.getTagged<DatabaseConfig, Environment>(.dev);
  final prodConfig = circuit.getTagged<DatabaseConfig, Environment>(.prod);
  // ignore: avoid_print
  print('Dev config host: ${devConfig.host}:${devConfig.port}');
  // ignore: avoid_print
  print('Prod config host: ${prodConfig.host}:${prodConfig.port}');

  // 6. Reverse topological wave teardown
  // (GreetUserAction -> UserService/AuthService -> DatabaseService -> Config)
  await circuit.dispose();
  // ignore: avoid_print
  print('Circuit successfully disposed.');
}
