import 'package:flutter/foundation.dart';
import 'package:flutter_ecommerce_checkout/services/api_clients.dart';

/// Immutable line item stored inside [CartStore].
final class const CartItem({
  required final CatalogProduct product,
  required final int quantity,
}) {
  /// Total price in cents for this line item.
  int get lineTotalCents => product.unitPriceCents * quantity;
}

/// Confirmed receipt produced when an order succeeds during Checkout.
final class const OrderReceipt({
  required final String orderId,
  required final int subtotalCents,
  required final int taxCents,
  required final int totalCents,
  required final int riskScore,
  required final String paymentReference,
});

/// Reactive cart state owned by `ShopScope.storefront`.
///
/// Exposes [ValueListenable] streams so UI widgets stay reactive via
/// [ValueListenableBuilder] while Circuitry handles DI and disposal.
final class CartStore() {
  final ValueNotifier<List<CartItem>> _items = ValueNotifier<List<CartItem>>(
    const [],
  );
  final ValueNotifier<OrderReceipt?> _lastOrder = ValueNotifier<OrderReceipt?>(
    null,
  );
  bool _disposed = false;

  /// Reactive cart line items.
  ValueListenable<List<CartItem>> get items => _items;

  /// Most recently confirmed order receipt, if any.
  ValueListenable<OrderReceipt?> get lastOrder => _lastOrder;

  /// Whether [dispose] has been called.
  bool get isDisposed => _disposed;

  /// Current subtotal in cents across all items.
  int get subtotalCents =>
      _items.value.fold(0, (sum, item) => sum + item.lineTotalCents);

  /// Total unit count currently in the cart.
  int get itemCount => _items.value.fold(0, (sum, item) => sum + item.quantity);

  /// Adds one unit of [product] to the cart.
  void addProduct(CatalogProduct product) {
    final current = _items.value;
    final updated = <CartItem>[];
    var found = false;
    for (final item in current) {
      if (item.product.sku == product.sku) {
        updated.add(CartItem(product: product, quantity: item.quantity + 1));
        found = true;
      } else {
        updated.add(item);
      }
    }
    if (!found) {
      updated.add(CartItem(product: product, quantity: 1));
    }
    _items.value = .unmodifiable(updated);
  }

  /// Removes one unit of the item matching [sku] from the cart.
  void decrementProduct(String sku) {
    final updated = <CartItem>[];
    for (final item in _items.value) {
      if (item.product.sku != sku) {
        updated.add(item);
      } else if (item.quantity > 1) {
        updated.add(
          CartItem(product: item.product, quantity: item.quantity - 1),
        );
      }
    }
    _items.value = .unmodifiable(updated);
  }

  /// Records a confirmed [receipt].
  void recordOrder(OrderReceipt receipt) {
    _lastOrder.value = receipt;
  }

  /// Empties the cart after checkout succeeds.
  void clear() {
    _items.value = const [];
  }

  /// Releases internal notifiers when the storefront circuit disposes.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _items.dispose();
    _lastOrder.dispose();
  }
}
