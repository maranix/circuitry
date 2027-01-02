import 'dart:convert';
import 'dart:io';

import 'package:circuitry/circuitry.dart';
import 'package:dart_http_api/circuit.dart';
import 'package:dart_http_api/config.dart';
import 'package:dart_http_api/services.dart';
import 'package:test/test.dart';

Future<({int statusCode, Map<String, Object?> body})> _sendJson(
  HttpClient client,
  String method,
  Uri uri, {
  Object? payload,
}) async {
  final request = await client.openUrl(method, uri);
  if (payload != null) {
    request.headers.contentType = .json;
    request.write(jsonEncode(payload));
  }
  final response = await request.close();
  final raw = await utf8.decoder.bind(response).join();
  final decoded = jsonDecode(raw);
  return (
    statusCode: response.statusCode,
    body: Map<String, Object?>.from(decoded as Map<Object?, Object?>),
  );
}

void main() {
  late HttpClient client;
  late List<String> events;
  late Circuit circuit;
  late Uri baseUri;

  setUp(() async {
    client = HttpClient();
    events = [];
    final fixedNow = DateTime.utc(2027, 1, 2, 12);
    circuit = await buildApiCircuit(
      config: ApiConfig(
        environment: .test,
        host: InternetAddress.loopbackIPv4.address,
        port: 0,
      ),
      logger: Logger(events.add),
      clock: Clock(() => fixedNow),
    );
    final server = circuit.get<ApiServer>()..start(circuit.inspect);
    baseUri = Uri.parse('http://${server.address.address}:${server.port}');
  });

  tearDown(() async {
    client.close(force: true);
    if (!circuit.isDisposed) {
      await circuit.dispose();
    }
  });

  test('serves /health, /users, /orders, POST /orders, and /graph', () async {
    final health = await _sendJson(client, 'GET', baseUri.resolve('/health'));
    expect(health.statusCode, HttpStatus.ok);
    expect(health.body['status'], 'ok');
    expect(health.body['environment'], 'test');
    expect(health.body['cacheConnected'], isTrue);
    final graphSummary = health.body['graph'] as Map<Object?, Object?>;
    expect(graphSummary['maxWaveLevel'], 5);
    expect(graphSummary['waveCount'], 6);

    final primary = circuit.getTagged<UserStore, StoreRole>(.primary);
    final replica = circuit.getTagged<UserStore, StoreRole>(.readReplica);
    expect(identical(primary, replica), isFalse);

    final users = await _sendJson(client, 'GET', baseUri.resolve('/users'));
    expect(users.statusCode, HttpStatus.ok);
    expect(users.body['role'], 'readReplica');
    expect(users.body['reads'], 1);
    expect(replica.readCount, 1);
    expect(primary.readCount, 0);
    expect(primary.lookupCount, 0);

    final create = await _sendJson(
      client,
      'POST',
      baseUri.resolve('/orders'),
      payload: {'userId': 'u1', 'item': 'Circuit Board', 'quantity': 2},
    );
    expect(create.statusCode, HttpStatus.created);
    expect(create.body['id'], 'ord_1');
    expect(create.body['userId'], 'u1');
    expect(primary.lookupCount, 1);
    expect(replica.readCount, 1);

    final orders = await _sendJson(client, 'GET', baseUri.resolve('/orders'));
    expect(orders.statusCode, HttpStatus.ok);
    expect(orders.body['cachedCount'], 1);
    final orderList = orders.body['orders'] as List<Object?>;
    expect(orderList, hasLength(1));

    final graph = await _sendJson(client, 'GET', baseUri.resolve('/graph'));
    expect(graph.statusCode, HttpStatus.ok);
    expect(graph.body['maxWaveLevel'], 5);
    final wires = (graph.body['wires'] as List<Object?>)
        .cast<Map<Object?, Object?>>();
    int levelOf(String key) =>
        wires.firstWhere((w) => w['key'] == key)['topologicalLevel'] as int;

    // Parallel Wave 1: both stores and cache share level 1.
    expect(levelOf('UserStore#StoreRole.primary'), 1);
    expect(levelOf('UserStore#StoreRole.readReplica'), 1);
    expect(levelOf('CacheClient'), 1);
    expect(levelOf('OrderRepository'), 2);
    expect(levelOf('ApiServer'), 5);
  });

  test(
    'returns proper error statuses for invalid payloads and routes',
    () async {
      final missingUser = await _sendJson(
        client,
        'POST',
        baseUri.resolve('/orders'),
        payload: {'userId': 'missing', 'item': 'Cable', 'quantity': 1},
      );
      expect(missingUser.statusCode, HttpStatus.notFound);

      final badQty = await _sendJson(
        client,
        'POST',
        baseUri.resolve('/orders'),
        payload: {'userId': 'u1', 'item': 'Cable', 'quantity': 0},
      );
      expect(badQty.statusCode, HttpStatus.badRequest);

      final badJsonRequest = await client.postUrl(baseUri.resolve('/orders'));
      badJsonRequest.headers.contentType = .json;
      badJsonRequest.write('{not valid json');
      final badJsonResponse = await badJsonRequest.close();
      await badJsonResponse.drain<void>();
      expect(badJsonResponse.statusCode, HttpStatus.badRequest);

      final notFound = await _sendJson(client, 'GET', baseUri.resolve('/nope'));
      expect(notFound.statusCode, HttpStatus.notFound);

      final wrongMethod = await _sendJson(
        client,
        'DELETE',
        baseUri.resolve('/orders'),
      );
      expect(wrongMethod.statusCode, HttpStatus.methodNotAllowed);
    },
  );

  test('disposes server before repository, stores/cache, and logger', () async {
    await circuit.dispose();

    final serverIdx = events.indexOf('dispose:server');
    final repoIdx = events.indexOf('dispose:order_repository');
    final primaryIdx = events.indexOf('dispose:user_store:primary');
    final replicaIdx = events.indexOf('dispose:user_store:readReplica');
    final cacheIdx = events.indexOf('dispose:cache');
    final loggerIdx = events.indexOf('dispose:logger');

    expect(serverIdx, isNonNegative);
    expect(serverIdx, lessThan(repoIdx));
    expect(repoIdx, lessThan(primaryIdx));
    expect(repoIdx, lessThan(replicaIdx));
    expect(repoIdx, lessThan(cacheIdx));
    expect(primaryIdx, lessThan(loggerIdx));
    expect(replicaIdx, lessThan(loggerIdx));
    expect(cacheIdx, lessThan(loggerIdx));
  });
}
