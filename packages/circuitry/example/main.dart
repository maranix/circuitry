import 'package:circuitry/circuitry.dart';

/// Typed qualifier tokens for multiple configurations of the same type.
const devConfigToken = WireToken<DatabaseConfig>('dev');
const prodConfigToken = WireToken<DatabaseConfig>('prod');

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
    if (!auth.authenticate('valid-token')) {
      return 'unauthenticated';
    }
    return 'active (db: ${database.sessionId})';
  }
}

void main() async {
  // 1. Declare wires with synchronous, asynchronous, and tokenized dependencies
  final devConfigWire = Wire(
    () => const DatabaseConfig(host: 'localhost', port: 5432),
    token: devConfigToken,
  );

  final prodConfigWire = Wire(
    () => const DatabaseConfig(host: 'db.prod.internal', port: 5432),
    token: prodConfigToken,
  );

  // Asynchronous wire taking tokenized DatabaseConfig with an onDispose hook
  final dbWire = AsyncWire.takes(prodConfigToken)
      .to(DatabaseService.connect, onDispose: (db) => db.close());

  // Synchronous wire taking DatabaseService via constructor tear-off
  final authWire = Wire.takes<DatabaseService>().to(
    (db) => AuthService(database: db),
  );

  // Multi-dependency wire chaining AuthService and DatabaseService
  final userWire = Wire.takes<AuthService>().takes<DatabaseService>().to(
    (deps) => UserService(auth: deps.$1, database: deps.$2),
  );

  // 2. Validate DAG and compile circuit with parallel topological wave resolution
  final circuit = await Circuit.build([
    devConfigWire,
    prodConfigWire,
    dbWire,
    authWire,
    userWire,
  ]);

  // 3. Synchronous O(1) instance lookup
  final userService = circuit.get<UserService>();
  // ignore: avoid_print
  print('User status: ${userService.getUserStatus('user-42')}');

  // 4. Tokenized lookup (type inferred from token)
  final prodConfig = circuit.get(prodConfigToken);
  // ignore: avoid_print
  print('Connected to host: ${prodConfig.host}');

  // 5. Reverse topological wave teardown (UserService/AuthService -> DatabaseService -> Config)
  await circuit.dispose();
  // ignore: avoid_print
  print('Circuit successfully disposed.');
}
