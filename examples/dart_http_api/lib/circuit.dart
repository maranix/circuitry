import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:circuitry/circuitry.dart';

import 'actions.dart';
import 'config.dart';
import 'services.dart';

/// Pure `dart:io` HTTP request router wired to domain services and actions.
final class ApiRouter({
  required final UserStore _readReplica,
  required final OrderRepository _orders,
  required final CreateOrderAction _createOrder,
  required final GetHealthAction _getHealth,
  required final Logger _logger,
}) {
  /// Dispatches [request] and writes a JSON response.
  Future<void> handle(
    HttpRequest request, {
    required CircuitIntrospection Function() inspect,
  }) async {
    final response = request.response;
    try {
      switch ((request.method, request.uri.path)) {
        case ('GET', '/health'):
          await _writeJson(
            response,
            HttpStatus.ok,
            _getHealth(snapshot: inspect()),
          );
        case ('GET', '/users'):
          final users = _readReplica.listAll();
          await _writeJson(response, HttpStatus.ok, {
            'role': _readReplica.role.name,
            'reads': _readReplica.readCount,
            'users': [for (final user in users) user.toJson()],
          });
        case ('GET', '/orders'):
          final snapshot = _orders.listOrders();
          await _writeJson(response, HttpStatus.ok, {
            'cachedCount': snapshot.cachedCount,
            'orders': [for (final order in snapshot.orders) order.toJson()],
          });
        case ('POST', '/orders'):
          await _handleCreateOrder(request);
        case ('GET', '/graph'):
          await _writeJson(response, HttpStatus.ok, inspect().toJson());
        case (_, '/health' || '/users' || '/orders' || '/graph'):
          await _writeJson(response, HttpStatus.methodNotAllowed, {
            'error':
                'Method ${request.method} not allowed for ${request.uri.path}.',
          });
        default:
          await _writeJson(response, HttpStatus.notFound, {
            'error': 'Route not found: ${request.uri.path}.',
          });
      }
    } catch (error) {
      _logger.log('error:${request.method} ${request.uri.path}: $error');
      await _writeJson(response, HttpStatus.internalServerError, {
        'error': 'Internal server error.',
      });
    }
  }

  Future<void> _handleCreateOrder(HttpRequest request) async {
    final rawBody = await utf8.decoder.bind(request).join();
    final Object? decoded;
    try {
      decoded = jsonDecode(rawBody);
    } on FormatException {
      await _writeJson(request.response, HttpStatus.badRequest, {
        'error': 'Request body must be valid JSON.',
      });
      return;
    }

    if (decoded case {
      'userId': final String userId,
      'item': final String item,
      'quantity': final int quantity,
    }) {
      final result = _createOrder(
        userId: userId,
        item: item,
        quantity: quantity,
      );
      switch (result) {
        case OrderCreated(:final order):
          await _writeJson(
            request.response,
            HttpStatus.created,
            order.toJson(),
          );
        case UserNotFound(:final userId):
          await _writeJson(request.response, HttpStatus.notFound, {
            'error': 'User not found: $userId.',
          });
        case InvalidOrder(:final message):
          await _writeJson(request.response, HttpStatus.badRequest, {
            'error': message,
          });
      }
      return;
    }

    await _writeJson(request.response, HttpStatus.badRequest, {
      'error':
          'Expected JSON with String userId, String item, and int quantity.',
    });
  }

  Future<void> _writeJson(
    HttpResponse response,
    int statusCode,
    Map<String, Object?> body,
  ) async {
    response
      ..statusCode = statusCode
      ..headers.contentType = .json
      ..write(jsonEncode(body));
    await response.close();
  }
}

/// Manages a bound [HttpServer] lifecycle inside the Circuitry DAG.
final class ApiServer._(
  final HttpServer _server,
  final ApiRouter _router,
  final Logger _logger,
) {
  StreamSubscription<HttpRequest>? _subscription;
  bool _isClosed = false;

  /// Bound local address.
  InternetAddress get address => _server.address;

  /// Bound port (useful when configured with ephemeral port `0`).
  int get port => _server.port;

  /// Whether [close] has been invoked.
  bool get isClosed => _isClosed;

  /// Binds the server socket without attaching a request listener yet so
  /// [start] can supply `circuit.inspect` immediately after [Circuit.build].
  static Future<ApiServer> bind(
    ApiConfig config,
    ApiRouter router,
    Logger logger,
  ) async {
    final server = await HttpServer.bind(config.host, config.port);
    logger.log('open:server:${server.address.address}:${server.port}');
    return ApiServer._(server, router, logger);
  }

  /// Starts dispatching queued and incoming requests through [_router].
  void start(CircuitIntrospection Function() inspect) {
    if (_subscription != null || _isClosed) return;
    _subscription = _server.listen((request) {
      unawaited(_router.handle(request, inspect: inspect));
    });
  }

  /// Cancels request streaming and forcibly closes the bound socket.
  Future<void> close() async {
    if (_isClosed) return;
    _logger.log('dispose:server');
    _isClosed = true;
    await _subscription?.cancel();
    _subscription = null;
    await _server.close(force: true);
  }
}

/// Builds the multi-wave wire list for the HTTP API server.
///
/// Wave 0: [ApiConfig] (tagged by [Environment]), [Clock], [Logger]
/// Wave 1 (parallel async): [UserStore] primary, [UserStore] readReplica, [CacheClient]
/// Wave 2: [OrderRepository], [GetHealthAction]
/// Wave 3: [CreateOrderAction]
/// Wave 4: [ApiRouter]
/// Wave 5: [ApiServer]
List<CircuitWire> buildApiWires({
  required ApiConfig config,
  Logger? logger,
  Clock? clock,
}) {
  final env = config.environment;
  return [
    Wire.tag<ApiConfig, Environment>(() => config, tag: env),
    if (clock case final injectedClock?)
      Wire(() => injectedClock)
    else
      Wire(Clock.system),
    Wire(
      () => logger ?? Logger(stdout.writeln),
      onDispose: (log) => log.close(),
    ),
    AsyncWire.takesTagged<ApiConfig, Environment>(env)
        .takes<Logger>()
        .to<UserStore>(
          (deps) => UserStore.open(deps.$1, deps.$2, role: .primary),
          tag: StoreRole.primary,
          onDispose: (store) => store.close(),
        ),
    AsyncWire.takesTagged<ApiConfig, Environment>(env)
        .takes<Logger>()
        .to<UserStore>(
          (deps) => UserStore.open(deps.$1, deps.$2, role: .readReplica),
          tag: StoreRole.readReplica,
          onDispose: (store) => store.close(),
        ),
    AsyncWire.takesTagged<ApiConfig, Environment>(env).takes<Logger>().to(
      (deps) => CacheClient.connect(deps.$1, deps.$2),
      onDispose: (cache) => cache.close(),
    ),
    Wire.takesTagged<UserStore, StoreRole>(.primary)
        .takes<CacheClient>()
        .takes<Clock>()
        .takes<Logger>()
        .to((deps) {
          final (((primary, cache), clockDep), log) = deps;
          return OrderRepository(
            primaryUsers: primary,
            cache: cache,
            clock: clockDep,
            logger: log,
          );
        }, onDispose: (repo) => repo.close()),
    TriggerWire.takesTagged<ApiConfig, Environment>(env)
        .takes<CacheClient>()
        .takes<Clock>()
        .to((deps) {
          final ((cfg, cache), clockDep) = deps;
          return GetHealthAction(config: cfg, cache: cache, clock: clockDep);
        }),
    TriggerWire.takes<OrderRepository>().to(CreateOrderAction.new),
    Wire.takesTagged<UserStore, StoreRole>(.readReplica)
        .takes<OrderRepository>()
        .takes<CreateOrderAction>()
        .takes<GetHealthAction>()
        .takes<Logger>()
        .to((deps) {
          final ((((replica, orders), createOrder), getHealth), log) = deps;
          return ApiRouter(
            readReplica: replica,
            orders: orders,
            createOrder: createOrder,
            getHealth: getHealth,
            logger: log,
          );
        }),
    AsyncWire.takesTagged<ApiConfig, Environment>(env)
        .takes<ApiRouter>()
        .takes<Logger>()
        .to((deps) {
          final ((cfg, router), log) = deps;
          return ApiServer.bind(cfg, router, log);
        }, onDispose: (server) => server.close()),
  ];
}

/// Builds and initializes the HTTP API [Circuit].
Future<Circuit> buildApiCircuit({
  required ApiConfig config,
  Logger? logger,
  Clock? clock,
}) => Circuit.build(
  buildApiWires(config: config, logger: logger, clock: clock),
  debugTag: 'http_api_${config.environment.name}',
);
