import 'config.dart';

/// Domain user record returned by [UserStore].
final class const User({
  required final String id,
  required final String name,
  required final String email,
}) {
  /// Serializes this user to JSON.
  Map<String, Object?> toJson() => {'id': id, 'name': name, 'email': email};
}

/// Domain order record stored in [OrderRepository].
final class Order({
  required final String id,
  required final String userId,
  required final String item,
  required final int quantity,
  required final DateTime createdAt,
}) {
  /// Serializes this order to JSON.
  Map<String, Object?> toJson() => {
    'id': id,
    'userId': userId,
    'item': item,
    'quantity': quantity,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };
}

/// Outcome of attempting to create an order.
sealed class CreateOrderResult;

/// Returned when the order was validated and saved.
final class OrderCreated(final Order order) extends CreateOrderResult;

/// Returned when the referenced user does not exist on the primary store.
final class UserNotFound(final String userId) extends CreateOrderResult;

/// Returned when the order payload fails domain validation.
final class InvalidOrder(final String message) extends CreateOrderResult;

/// Async user store instantiated separately for [StoreRole.primary] and [StoreRole.readReplica].
final class UserStore._({
  required final StoreRole role,
  required final Logger _logger,
  required final Map<String, User> _users,
}) {
  int _readCount = 0;
  int _lookupCount = 0;
  bool _isClosed = false;

  /// Number of [listAll] reads served by this store instance.
  int get readCount => _readCount;

  /// Number of [findById] lookups served by this store instance.
  int get lookupCount => _lookupCount;

  /// Whether [close] has been invoked on this store.
  bool get isClosed => _isClosed;

  /// Opens a [UserStore] for [role] concurrently in Wave 1.
  static Future<UserStore> open(
    ApiConfig config,
    Logger logger, {
    required StoreRole role,
  }) async {
    logger.log('open:user_store:${role.name}');
    if (config.startupDelay > Duration.zero) {
      await Future<void>.delayed(config.startupDelay);
    }
    return UserStore._(
      role: role,
      logger: logger,
      users: {
        'u1': const User(id: 'u1', name: 'Alice', email: 'alice@example.com'),
        'u2': const User(id: 'u2', name: 'Bob', email: 'bob@example.com'),
      },
    );
  }

  /// Returns all users and increments [readCount].
  List<User> listAll() {
    _checkOpen();
    _readCount++;
    return .unmodifiable(_users.values);
  }

  /// Looks up a single user by [id] and increments [lookupCount].
  User? findById(String id) {
    _checkOpen();
    _lookupCount++;
    return _users[id];
  }

  /// Closes the store and clears in-memory rows.
  Future<void> close() async {
    if (_isClosed) return;
    _logger.log('dispose:user_store:${role.name}');
    _isClosed = true;
    _users.clear();
  }

  void _checkOpen() {
    if (_isClosed) {
      throw StateError('UserStore(${role.name}) has been closed.');
    }
  }
}

/// Async in-memory cache client initialized in parallel with [UserStore] instances.
final class CacheClient._(final Logger _logger) {
  final Map<String, Object?> _entries = {};
  bool _isClosed = false;

  /// Whether this cache client is currently open.
  bool get isConnected => !_isClosed;

  /// Connects the cache client during Wave 1.
  static Future<CacheClient> connect(ApiConfig config, Logger logger) async {
    logger.log('open:cache');
    if (config.startupDelay > Duration.zero) {
      await Future<void>.delayed(config.startupDelay);
    }
    return CacheClient._(logger);
  }

  /// Reads a cached value by [key], or `null` on a miss.
  Object? get(String key) {
    _checkOpen();
    return _entries[key];
  }

  /// Stores [value] under [key].
  void put(String key, Object? value) {
    _checkOpen();
    _entries[key] = value;
  }

  /// Evicts [key] from the cache.
  void invalidate(String key) {
    _checkOpen();
    _entries.remove(key);
  }

  /// Flushes cached entries and marks the client closed.
  Future<void> close() async {
    if (_isClosed) return;
    _logger.log('dispose:cache');
    _isClosed = true;
    _entries.clear();
  }

  void _checkOpen() {
    if (_isClosed) {
      throw StateError('CacheClient has been closed.');
    }
  }
}

/// Repository storing orders and validating users against the primary [UserStore].
final class OrderRepository({
  required final UserStore _primaryUsers,
  required final CacheClient _cache,
  required final Clock _clock,
  required final Logger _logger,
}) {
  static const _orderCountKey = 'orders:count';

  final List<Order> _orders = [];
  int _nextId = 1;
  bool _isClosed = false;

  /// Whether [close] has been invoked on this repository.
  bool get isClosed => _isClosed;

  /// Validates input and user existence, then saves the order and invalidates cached count.
  CreateOrderResult createOrder({
    required String userId,
    required String item,
    required int quantity,
  }) {
    _checkOpen();
    final trimmedUserId = userId.trim();
    final trimmedItem = item.trim();
    if (trimmedUserId.isEmpty) {
      return InvalidOrder('userId cannot be empty.');
    }
    if (trimmedItem.isEmpty) {
      return InvalidOrder('item cannot be empty.');
    }
    if (quantity <= 0) {
      return InvalidOrder('quantity must be greater than zero.');
    }
    if (_primaryUsers.findById(trimmedUserId) == null) {
      return UserNotFound(trimmedUserId);
    }

    final order = Order(
      id: 'ord_${_nextId++}',
      userId: trimmedUserId,
      item: trimmedItem,
      quantity: quantity,
      createdAt: _clock.now(),
    );
    _orders.add(order);
    _cache.invalidate(_orderCountKey);
    return OrderCreated(order);
  }

  /// Returns an unmodifiable snapshot of orders and the cached order count.
  ({List<Order> orders, int cachedCount}) listOrders() {
    _checkOpen();
    final cached = _cache.get(_orderCountKey);
    final int count;
    if (cached is int) {
      count = cached;
    } else {
      count = _orders.length;
      _cache.put(_orderCountKey, count);
    }
    return (orders: .unmodifiable(_orders), cachedCount: count);
  }

  /// Closes the repository and clears in-memory orders.
  Future<void> close() async {
    if (_isClosed) return;
    _logger.log('dispose:order_repository');
    _isClosed = true;
    _orders.clear();
  }

  void _checkOpen() {
    if (_isClosed) {
      throw StateError('OrderRepository has been closed.');
    }
  }
}
