import 'package:circuitry/circuitry.dart';

import 'config.dart';
import 'services.dart';

/// Creates a validated order via [OrderRepository].
final class CreateOrderAction(final OrderRepository _orders)
    implements CircuitAction {
  /// Validates the referenced user on the primary store and saves the order.
  CreateOrderResult call({
    required String userId,
    required String item,
    required int quantity,
  }) => _orders.createOrder(userId: userId, item: item, quantity: quantity);
}

/// Builds the health check payload with optional DAG introspection stats.
final class GetHealthAction({
  required final ApiConfig _config,
  required final CacheClient _cache,
  required final Clock _clock,
}) implements CircuitAction {
  /// Returns runtime status and wave metadata from [snapshot] when provided.
  Map<String, Object?> call({CircuitIntrospection? snapshot}) => {
    'status': _cache.isConnected ? 'ok' : 'degraded',
    'environment': _config.environment.name,
    'timestamp': _clock.now().toIso8601String(),
    'cacheConnected': _cache.isConnected,
    if (snapshot != null)
      'graph': {
        'wireCount': snapshot.wires.length,
        'waveCount': snapshot.maxWaveLevel + 1,
        'maxWaveLevel': snapshot.maxWaveLevel,
        'initializedCount': snapshot.wires.where((w) => w.isInitialized).length,
      },
  };
}
