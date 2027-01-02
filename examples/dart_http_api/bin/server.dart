import 'dart:io';

import 'package:circuitry/circuitry.dart';
import 'package:dart_http_api/circuit.dart';
import 'package:dart_http_api/config.dart';

Future<void> main(List<String> args) async {
  // Enable DevTools VM service inspection only when assertions are active.
  assert(() {
    CircuitRegistry.instance.registerVmServiceExtensions();
    return true;
  }());

  var env = Environment.dev;
  var port = 8080;

  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--env' when i + 1 < args.length:
        final rawEnv = args[++i];
        env = switch (rawEnv) {
          'dev' => .dev,
          'prod' => .prod,
          'test' => .test,
          _ => throw FormatException('Unknown environment: $rawEnv'),
        };
      case '--port' when i + 1 < args.length:
        port = int.parse(args[++i]);
      default:
        stderr.writeln(
          'Usage: dart run bin/server.dart [--env dev|prod|test] [--port <port>]',
        );
        exitCode = 64;
        return;
    }
  }

  final config = ApiConfig(
    environment: env,
    host: InternetAddress.loopbackIPv4.address,
    port: port,
  );
  final circuit = await buildApiCircuit(config: config);
  try {
    final server = circuit.get<ApiServer>()..start(circuit.inspect);
    stdout.writeln(
      'Serving ${env.name} API on http://${server.address.address}:${server.port}',
    );
    await ProcessSignal.sigint.watch().first;
    stdout.writeln('Shutting down...');
  } finally {
    await circuit.dispose();
  }
}
