import 'package:flutter_ecommerce_checkout/services/api_clients.dart';
import 'package:flutter_ecommerce_checkout/services/cart_store.dart';

/// Callback used to observe initialization and reverse-order disposal events.
typedef LifecycleEventCallback = void Function(String event);

/// Heavy checkout service connected to `ApiTarget.payments` in wave 1.
final class PaymentGateway({
  required final StoreApiClient apiClient,
  final LifecycleEventCallback? onEvent,
}) {
  bool _disposed = false;
  int _chargeCounter = 1;

  /// Whether [disconnect] has been called.
  bool get isDisposed => _disposed;

  /// Opens a gateway session concurrently with FraudAnalyzer in wave 1.
  static Future<PaymentGateway> connect(
    StoreApiClient apiClient, {
    Duration delay = const Duration(milliseconds: 160),
    LifecycleEventCallback? onEvent,
  }) async {
    onEvent?.call('init:start:payment_gateway');
    await Future<void>.delayed(delay);
    onEvent?.call('init:done:payment_gateway');
    return PaymentGateway(apiClient: apiClient, onEvent: onEvent);
  }

  /// Simulates charging [amountCents] and returns a payment reference ID.
  Future<String> charge({required int amountCents}) async {
    if (_disposed) {
      throw StateError('PaymentGateway is already disconnected.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 40));
    return 'pay_${amountCents}_${_chargeCounter++}';
  }

  /// Disconnects from the gateway during checkout scope teardown.
  Future<void> disconnect() async {
    if (_disposed) return;
    _disposed = true;
    onEvent?.call('dispose:payment_gateway');
  }
}

/// Heavy fraud-scoring service warmed up in wave 1 alongside [PaymentGateway].
final class FraudAnalyzer({
  required final StoreApiClient apiClient,
  final LifecycleEventCallback? onEvent,
}) {
  bool _disposed = false;

  /// Whether [shutdown] has been called.
  bool get isDisposed => _disposed;

  /// Warms up risk rules concurrently with PaymentGateway in wave 1.
  static Future<FraudAnalyzer> warmUp(
    StoreApiClient apiClient, {
    Duration delay = const Duration(milliseconds: 140),
    LifecycleEventCallback? onEvent,
  }) async {
    onEvent?.call('init:start:fraud_analyzer');
    await Future<void>.delayed(delay);
    onEvent?.call('init:done:fraud_analyzer');
    return FraudAnalyzer(apiClient: apiClient, onEvent: onEvent);
  }

  /// Computes a deterministic risk score (0–100) for an order.
  Future<int> scoreOrder({
    required int subtotalCents,
    required int itemCount,
  }) async {
    if (_disposed) {
      throw StateError('FraudAnalyzer has already shut down.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 30));
    return (subtotalCents ~/ 5000 + itemCount * 2).clamp(1, 95);
  }

  /// Releases analyzer resources during checkout scope teardown.
  Future<void> shutdown() async {
    if (_disposed) return;
    _disposed = true;
    onEvent?.call('dispose:fraud_analyzer');
  }
}

/// Tax calculation service whose tables load asynchronously in wave 0.
final class TaxCalculator({final LifecycleEventCallback? onEvent}) {
  static const double _rate = 0.08;
  bool _disposed = false;

  /// Whether [dispose] has been called.
  bool get isDisposed => _disposed;

  /// Loads tax tables concurrently with other wave-0 checkout services.
  static Future<TaxCalculator> loadTables({
    Duration delay = const Duration(milliseconds: 120),
    LifecycleEventCallback? onEvent,
  }) async {
    onEvent?.call('init:start:tax_calculator');
    await Future<void>.delayed(delay);
    onEvent?.call('init:done:tax_calculator');
    return TaxCalculator(onEvent: onEvent);
  }

  /// Computes 8% sales tax rounded to the nearest cent.
  int calculateTaxCents(int subtotalCents) {
    if (_disposed) {
      throw StateError('TaxCalculator has already been disposed.');
    }
    return (subtotalCents * _rate).round();
  }

  /// Releases loaded tax tables during checkout scope teardown.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    onEvent?.call('dispose:tax_calculator');
  }
}

/// Wave-1 coordinator joining all wave-0 checkout services.
///
/// Because it depends on [PaymentGateway], [FraudAnalyzer], and [TaxCalculator],
/// Circuitry initializes it only after wave 0 completes and disposes it *before*
/// all three wave-0 services when leaving Checkout.
final class CheckoutCoordinator({
  required final PaymentGateway gateway,
  required final FraudAnalyzer fraud,
  required final TaxCalculator tax,
  final LifecycleEventCallback? onEvent,
}) {
  int _orderSequence = 1001;
  bool _disposed = false;

  /// Whether [dispose] has been called.
  bool get isDisposed => _disposed;

  /// Finalizes wave-1 readiness after wave-0 services are connected.
  static Future<CheckoutCoordinator> prepare({
    required PaymentGateway gateway,
    required FraudAnalyzer fraud,
    required TaxCalculator tax,
    LifecycleEventCallback? onEvent,
  }) async {
    onEvent?.call('init:start:checkout_coordinator');
    await Future<void>.delayed(const Duration(milliseconds: 40));
    onEvent?.call('init:done:checkout_coordinator');
    return CheckoutCoordinator(
      gateway: gateway,
      fraud: fraud,
      tax: tax,
      onEvent: onEvent,
    );
  }

  /// Prices, scores, and charges an order for the supplied cart totals.
  Future<OrderReceipt> execute({
    required int subtotalCents,
    required int itemCount,
  }) async {
    if (_disposed) {
      throw StateError('CheckoutCoordinator has already been disposed.');
    }
    final taxCents = tax.calculateTaxCents(subtotalCents);
    final totalCents = subtotalCents + taxCents;
    final riskScore = await fraud.scoreOrder(
      subtotalCents: subtotalCents,
      itemCount: itemCount,
    );
    final paymentRef = await gateway.charge(amountCents: totalCents);
    return OrderReceipt(
      orderId: 'ORD-${_orderSequence++}',
      subtotalCents: subtotalCents,
      taxCents: taxCents,
      totalCents: totalCents,
      riskScore: riskScore,
      paymentReference: paymentRef,
    );
  }

  /// Disposes coordinator state before wave-0 checkout services tear down.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    onEvent?.call('dispose:checkout_coordinator');
  }
}
