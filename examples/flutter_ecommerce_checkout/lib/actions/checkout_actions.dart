import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter_ecommerce_checkout/scopes/shop_scope.dart';
import 'package:flutter_ecommerce_checkout/services/api_clients.dart';
import 'package:flutter_ecommerce_checkout/services/cart_store.dart';
import 'package:flutter_ecommerce_checkout/services/checkout_services.dart';

/// Signature for connecting [PaymentGateway] inside the checkout sub-circuit.
typedef PaymentGatewayConnector = Future<PaymentGateway> Function(
  StoreApiClient client,
);

/// Action that charges the current cart through [CheckoutCoordinator], stores
/// the receipt on [CartStore], and clears the cart.
final class PlaceOrderAction(
  final CartStore _cart,
  final CheckoutCoordinator _coordinator,
) implements CircuitAction {
  /// Places an order for the items currently in the cart.
  Future<OrderReceipt> call() async {
    final subtotal = _cart.subtotalCents;
    final count = _cart.itemCount;
    if (count == 0) {
      throw StateError('Cannot place an order with an empty cart.');
    }
    final receipt = await _coordinator.execute(
      subtotalCents: subtotal,
      itemCount: count,
    );
    _cart.recordOrder(receipt);
    _cart.clear();
    return receipt;
  }
}

/// Builds the deferred multi-wave graph for `ShopScope.checkout`.
///
/// Wave 0 initializes `StoreApiClient#ApiTarget.payments` (sync) alongside
/// [TaxCalculator.loadTables] (async). Wave 1 runs [PaymentGateway.connect] and
/// [FraudAnalyzer.warmUp] concurrently once the payments client is ready.
/// Wave 2 constructs [CheckoutCoordinator] once all three async services settle.
/// Leaving Checkout tears down Wave 2 first, then Wave 1, then Wave 0.
///
/// [cartStore] is borrowed from `ShopScope.storefront` without an `onDispose`
/// hook so closing Checkout never disposes the user's cart.
List<CircuitWire> buildCheckoutWires({
  required CartStore cartStore,
  PaymentGatewayConnector? connectPayments,
  LifecycleEventCallback? onLifecycle,
}) => [
  Wire<CartStore>(() => cartStore),
  Wire.tag<StoreApiClient, ApiTarget>(
    StoreApiClient.payments,
    tag: .payments,
    onDispose: (client) {
      client.close();
      onLifecycle?.call('dispose:payments_client');
    },
  ),
  AsyncWire.takesTagged<StoreApiClient, ApiTarget>(.payments).to(
    (client) => switch (connectPayments) {
      final connector? => connector(client),
      null => PaymentGateway.connect(client, onEvent: onLifecycle),
    },
    onDispose: (gateway) => gateway.disconnect(),
  ),
  AsyncWire.takesTagged<StoreApiClient, ApiTarget>(.payments).to(
    (client) => FraudAnalyzer.warmUp(client, onEvent: onLifecycle),
    onDispose: (analyzer) => analyzer.shutdown(),
  ),
  AsyncWire<TaxCalculator>(
    () => TaxCalculator.loadTables(onEvent: onLifecycle),
    onDispose: (calculator) => calculator.dispose(),
  ),
  AsyncWire.takes<PaymentGateway>()
      .takes<FraudAnalyzer>()
      .takes<TaxCalculator>()
      .to((deps) {
        final ((gateway, fraud), tax) = deps;
        return CheckoutCoordinator.prepare(
          gateway: gateway,
          fraud: fraud,
          tax: tax,
          onEvent: onLifecycle,
        );
      }, onDispose: (coordinator) => coordinator.dispose()),
  TriggerWire.takes<CartStore>().takes<CheckoutCoordinator>().to(
    (deps) => PlaceOrderAction(deps.$1, deps.$2),
  ),
];
