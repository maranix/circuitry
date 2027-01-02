import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter_ecommerce_checkout/scopes/shop_scope.dart';
import 'package:flutter_ecommerce_checkout/services/api_clients.dart';
import 'package:flutter_ecommerce_checkout/services/cart_store.dart';
import 'package:flutter_ecommerce_checkout/services/checkout_services.dart';

/// Action that adds one unit of a [CatalogProduct] to the cart.
final class AddToCartAction(final CartStore _cart) implements CircuitAction {
  /// Adds [product] to the cart.
  void call(CatalogProduct product) => _cart.addProduct(product);
}

/// Action that removes one unit of a SKU from the cart.
final class RemoveFromCartAction(final CartStore _cart)
    implements CircuitAction {
  /// Decrements the item matching [sku].
  void call(String sku) => _cart.decrementProduct(sku);
}

/// Builds the fast, synchronous-only root graph for `ShopScope.storefront`.
///
/// Keeping heavy async services out of the root scope ensures the catalog
/// renders immediately on launch.
List<CircuitWire> buildStorefrontWires({LifecycleEventCallback? onLifecycle}) =>
    [
      Wire.tag<StoreApiClient, ApiTarget>(
        StoreApiClient.catalog,
        tag: .catalog,
        onDispose: (client) {
          client.close();
          onLifecycle?.call('dispose:catalog_client');
        },
      ),
      Wire<CartStore>(
        CartStore.new,
        onDispose: (cart) {
          cart.dispose();
          onLifecycle?.call('dispose:cart_store');
        },
      ),
      TriggerWire.takes<CartStore>().to(AddToCartAction.new),
      TriggerWire.takes<CartStore>().to(RemoveFromCartAction.new),
    ];
