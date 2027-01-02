import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_ecommerce_checkout/actions/cart_actions.dart';
import 'package:flutter_ecommerce_checkout/scopes/shop_scope.dart';
import 'package:flutter_ecommerce_checkout/services/api_clients.dart';
import 'package:flutter_ecommerce_checkout/services/cart_store.dart';

/// Fast-loading storefront screen backed solely by synchronous storefront wires.
final class const CatalogScreen({
  super.key,
  required final VoidCallback onProceedToCheckout,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0D1117),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Padding(
            padding: const .all(24),
            child: Column(
              crossAxisAlignment: .stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: .start,
                        children: [
                          Text(
                            'Storefront Catalog',
                            style: TextStyle(
                              color: Color(0xFFE6EDF3),
                              fontSize: 22,
                              fontWeight: .bold,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Fast root scope — checkout services stay uninitialized.',
                            style: TextStyle(
                              color: Color(0xFF9BA7B4),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    CircuitBuilder<StoreApiClient>.tagged(
                      tag: ApiTarget.catalog,
                      circuitTag: ShopScope.storefront,
                      builder: (_, client) => DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xFF161B22),
                          borderRadius: const .all(.circular(6)),
                          border: Border.all(color: const Color(0xFF30363D)),
                        ),
                        child: Padding(
                          padding: const .symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Text(
                            client.target.name,
                            style: const TextStyle(
                              color: Color(0xFF58A6FF),
                              fontSize: 11,
                              fontWeight: .w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                CircuitBuilder<CartStore>(
                  builder: (_, cart) => ValueListenableBuilder<OrderReceipt?>(
                    valueListenable: cart.lastOrder,
                    builder: (_, receipt, _) => switch (receipt) {
                      null => const SizedBox.shrink(),
                      final r => Padding(
                        padding: const .only(bottom: 14),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xFF12261E),
                            borderRadius: const .all(.circular(8)),
                            border: Border.all(color: const Color(0xFF238636)),
                          ),
                          child: Padding(
                            padding: const .all(12),
                            child: Text(
                              'Last order ${r.orderId} confirmed (${formatUsd(r.totalCents)}).',
                              style: const TextStyle(
                                color: Color(0xFF3FB950),
                                fontSize: 13,
                                fontWeight: .w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    },
                  ),
                ),
                Expanded(
                  child: CircuitBuilder<CartStore>(
                    builder: (_, cart) => CircuitBuilder<AddToCartAction>(
                      builder: (_, addToCart) =>
                          CircuitBuilder<RemoveFromCartAction>(
                            builder: (_, removeFromCart) =>
                                ValueListenableBuilder<List<CartItem>>(
                                  valueListenable: cart.items,
                                  builder: (_, items, _) {
                                    final quantities = {
                                      for (final item in items)
                                        item.product.sku: item.quantity,
                                    };
                                    return ListView.separated(
                                      itemCount: sampleCatalog.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: 10),
                                      itemBuilder: (_, index) {
                                        final product = sampleCatalog[index];
                                        final qty =
                                            quantities[product.sku] ?? 0;
                                        return _ProductRow(
                                          product: product,
                                          quantity: qty,
                                          onAdd: () => addToCart(product),
                                          onRemove: () =>
                                              removeFromCart(product.sku),
                                        );
                                      },
                                    );
                                  },
                                ),
                          ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                CircuitBuilder<CartStore>(
                  builder: (_, cart) => ValueListenableBuilder<List<CartItem>>(
                    valueListenable: cart.items,
                    builder: (_, _, _) {
                      final count = cart.itemCount;
                      final subtotal = formatUsd(cart.subtotalCents);
                      final enabled = count > 0;
                      return DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xFF161B22),
                          borderRadius: const .all(.circular(10)),
                          border: Border.all(color: const Color(0xFF30363D)),
                        ),
                        child: Padding(
                          padding: const .all(14),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '$count item(s) • Subtotal $subtotal',
                                  key: const Key('cart_summary'),
                                  style: const TextStyle(
                                    color: Color(0xFFE6EDF3),
                                    fontSize: 14,
                                    fontWeight: .w600,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                key: const Key('checkout_button'),
                                onTap: enabled ? onProceedToCheckout : null,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: enabled
                                        ? const Color(0xFF1F6FEB)
                                        : const Color(0xFF30363D),
                                    borderRadius: const .all(.circular(8)),
                                  ),
                                  child: const Padding(
                                    padding: .symmetric(
                                      horizontal: 16,
                                      vertical: 10,
                                    ),
                                    child: Text(
                                      'Checkout',
                                      style: TextStyle(
                                        color: Color(0xFFFFFFFF),
                                        fontSize: 13,
                                        fontWeight: .w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class const _ProductRow({
  required final CatalogProduct product,
  required final int quantity,
  required final VoidCallback onAdd,
  required final VoidCallback onRemove,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: const .all(.circular(10)),
        border: Border.all(color: const Color(0xFF30363D)),
      ),
      child: Padding(
        padding: const .symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: .start,
                children: [
                  Text(
                    product.name,
                    style: const TextStyle(
                      color: Color(0xFFE6EDF3),
                      fontSize: 15,
                      fontWeight: .w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatUsd(product.unitPriceCents),
                    style: const TextStyle(
                      color: Color(0xFF9BA7B4),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            if (quantity > 0) ...[
              GestureDetector(
                key: Key('remove_${product.sku}'),
                onTap: onRemove,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF21262D),
                    borderRadius: const .all(.circular(6)),
                    border: Border.all(color: const Color(0xFF30363D)),
                  ),
                  child: const Padding(
                    padding: .symmetric(horizontal: 10, vertical: 6),
                    child: Text(
                      '-',
                      style: TextStyle(
                        color: Color(0xFFE6EDF3),
                        fontSize: 14,
                        fontWeight: .bold,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const .symmetric(horizontal: 10),
                child: Text(
                  '$quantity',
                  style: const TextStyle(
                    color: Color(0xFFE6EDF3),
                    fontSize: 14,
                    fontWeight: .w600,
                  ),
                ),
              ),
            ],
            GestureDetector(
              key: Key('add_${product.sku}'),
              onTap: onAdd,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xFF238636),
                  borderRadius: .all(.circular(6)),
                ),
                child: Padding(
                  padding: .symmetric(horizontal: 12, vertical: 6),
                  child: Text(
                    '+',
                    style: TextStyle(
                      color: Color(0xFFFFFFFF),
                      fontSize: 14,
                      fontWeight: .bold,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
