import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';

void main() {
  runApp(const CircuitryExampleApp());
}

/// Simple logging service.
final class LoggerService {
  static final Wire<LoggerService> wire = .new(LoggerService.new);

  void log(String message) {
    // ignore: avoid_print
    print('[AppLog] $message');
  }
}

/// Mock database service that requires an async connection handshake.
final class AppDatabase({
  required final String connectionString,
  final LoggerService? _logger,
}) {
  static Future<AppDatabase> connect(LoggerService logger) async {
    logger.log('Connecting to database...');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    logger.log('Database connected successfully.');
    return AppDatabase(
      connectionString: 'db://production.cluster',
      logger: logger,
    );
  }

  Future<void> close() async {
    _logger?.log('Closing database connection...');
  }
}

/// Action that pings the active [AppDatabase] and returns a status message.
final class PingDatabaseAction(final AppDatabase _database)
    implements CircuitAction {
  String call() => 'Ping OK: ${_database.connectionString}';
}

/// Application configuration model.
final class const AppConfig({
  required final String appName,
  required final String environment,
});

/// Root application widget demonstrating [CircuitProvider].
final class const CircuitryExampleApp({super.key}) extends StatefulWidget {
  @override
  State<CircuitryExampleApp> createState() => _CircuitryExampleAppState();
}

class _CircuitryExampleAppState extends State<CircuitryExampleApp> {
  late final List<CircuitWire> _wires;

  @override
  void initState() {
    super.initState();
    // 1. Declare synchronous, asynchronous, and action trigger wires
    final configWire = Wire(
      () => const AppConfig(
        appName: 'Circuitry Flutter Example',
        environment: 'production',
      ),
    );

    // Asynchronous wire taking LoggerService with an onDispose lifecycle hook
    final dbWire = AsyncWire.takes<LoggerService>().to(
      AppDatabase.connect,
      onDispose: (db) => db.close(),
    );

    // Action singleton wire evaluated lazily on first lookup
    final pingWire = TriggerWire.takes<AppDatabase>().to(
      PingDatabaseAction.new,
    );

    _wires = [LoggerService.wire, configWire, dbWire, pingWire];
  }

  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      color: const Color(0xFF3F51B5),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (ctx, _, _) => builder(ctx),
      ),
      home: CircuitProvider(
        wires: _wires,
        listener: (_, state) => switch (state) {
          CircuitBuilding() => debugPrint(
            '[Circuitry] Compiling dependency graph...',
          ),
          // Read from CircuitReady's circuit rather than CircuitProvider.of(context)
          CircuitReady(:final circuit) => circuit.get<LoggerService>().log(
            'Circuit ready (${circuit.graph.wireMap.length} wires).',
          ),
          CircuitFailure(:final error) => debugPrint(
            '[Circuitry] Initialization failed: $error',
          ),
        },
        builder: (context, state) => switch (state) {
          CircuitBuilding() => const Center(
            child: Directionality(
              textDirection: .ltr,
              child: Text(
                'Compiling dependency graph...',
                style: TextStyle(color: Color(0xFFFFFFFF), fontSize: 16),
              ),
            ),
          ),
          CircuitReady() => const HomeScreen(),
          final CircuitFailure failure => CircuitErrorView(failure),
        },
      ),
    );
  }
}

/// Main application screen demonstrating [CircuitProvider.of] and [CircuitBuilder].
final class const HomeScreen({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // 2. Retrieve the active circuit from BuildContext
    final circuit = CircuitProvider.of(context);
    final config = circuit.get<AppConfig>();
    final pingDatabase = circuit.get<PingDatabaseAction>();

    return Container(
      color: const Color(0xFF1E1E2E),
      alignment: .center,
      child: Directionality(
        textDirection: .ltr,
        child: Padding(
          padding: const .all(24),
          child: Column(
            mainAxisAlignment: .center,
            children: [
              Text(
                config.appName,
                style: const TextStyle(
                  color: Color(0xFF89B4FA),
                  fontSize: 24,
                  fontWeight: .bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Environment: ${config.environment}',
                style: const TextStyle(color: Color(0xFFA6ADC8), fontSize: 14),
              ),
              const SizedBox(height: 24),
              CircuitBuilder<AppDatabase>(
                builder: (_, db) => Text(
                  'Active Database: ${db.connectionString}',
                  style: const TextStyle(
                    color: Color(0xFFA6E3A1),
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                pingDatabase(),
                style: const TextStyle(color: Color(0xFF94E2D5), fontSize: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
