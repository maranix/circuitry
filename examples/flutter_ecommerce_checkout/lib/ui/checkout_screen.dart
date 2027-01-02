import 'dart:async';

import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_ecommerce_checkout/actions/checkout_actions.dart';
import 'package:flutter_ecommerce_checkout/scopes/shop_scope.dart';
import 'package:flutter_ecommerce_checkout/services/api_clients.dart';
import 'package:flutter_ecommerce_checkout/services/cart_store.dart';
import 'package:flutter_ecommerce_checkout/services/checkout_services.dart';

/// Mounts the deferred `ShopScope.checkout` sub-circuit only while the user is
/// on the checkout screen, disposing all checkout services on unmount.
final class const CheckoutProviderHost({
  super.key,
  required final CartStore cartStore,
  required final VoidCallback onBack,
  final PaymentGatewayConnector? connectPayments,
  final LifecycleEventCallback? onLifecycle,
  final CircuitStateListener? onCheckoutStateChange,
}) extends StatefulWidget {
  @override
  State<CheckoutProviderHost> createState() => _CheckoutProviderHostState();
}

final class _CheckoutProviderHostState extends State<CheckoutProviderHost> {
  // Cached on State so unrelated rebuilds preserve the compiled circuit.
  late List<CircuitWire> _checkoutWires = _createWires();

  List<CircuitWire> _createWires() => buildCheckoutWires(
    cartStore: widget.cartStore,
    connectPayments: widget.connectPayments,
    onLifecycle: widget.onLifecycle,
  );

  @override
  void didUpdateWidget(covariant CheckoutProviderHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.cartStore, oldWidget.cartStore) ||
        widget.connectPayments != oldWidget.connectPayments ||
        widget.onLifecycle != oldWidget.onLifecycle) {
      _checkoutWires = _createWires();
    }
  }

  void _retry() {
    setState(() {
      _checkoutWires = _createWires();
    });
  }

  @override
  Widget build(BuildContext context) {
    return CircuitProvider(
      tag: ShopScope.checkout,
      wires: _checkoutWires,
      listener: (context, state) {
        switch (state) {
          case CircuitBuilding():
            debugPrint(
              '[CheckoutScope] Warming up gateway, fraud, and tax waves...',
            );
          case CircuitReady(:final circuit):
            // Read from state rather than CircuitProvider.of(context).
            debugPrint(
              '[CheckoutScope] Ready (${circuit.graph.wireMap.length} wires, '
              'maxLevel=${circuit.graph.maxLevel}).',
            );
          case CircuitFailure(:final error):
            debugPrint('[CheckoutScope] Initialization failed: $error');
        }
        widget.onCheckoutStateChange?.call(context, state);
      },
      builder: (_, state) => switch (state) {
        CircuitBuilding() => _CheckoutSkeleton(onBack: widget.onBack),
        CircuitReady() => CheckoutScreen(onBack: widget.onBack),
        final CircuitFailure failure => _CheckoutFailureView(
          failure: failure,
          onRetry: _retry,
          onBack: widget.onBack,
        ),
      },
    );
  }
}

final class const _CheckoutSkeleton({required final VoidCallback onBack})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0D1117),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const .all(24),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF161B22),
                borderRadius: const .all(.circular(12)),
                border: Border.all(color: const Color(0xFF30363D)),
              ),
              child: Padding(
                padding: const .all(24),
                child: Column(
                  mainAxisSize: .min,
                  crossAxisAlignment: .stretch,
                  children: [
                    const Text(
                      'Preparing checkout...',
                      style: TextStyle(
                        color: Color(0xFFE6EDF3),
                        fontSize: 18,
                        fontWeight: .bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Initializing PaymentGateway, FraudAnalyzer, and '
                      'TaxCalculator in parallel waves.',
                      style: TextStyle(color: Color(0xFF9BA7B4), fontSize: 13),
                    ),
                    const SizedBox(height: 20),
                    _BackButton(onBack: onBack),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class const _CheckoutFailureView({
  required final CircuitFailure failure,
  required final VoidCallback onRetry,
  required final VoidCallback onBack,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0D1117),
      child: Column(
        children: [
          Expanded(child: CircuitErrorView(failure)),
          Padding(
            padding: const .all(16),
            child: Row(
              mainAxisAlignment: .center,
              children: [
                GestureDetector(
                  key: const Key('retry_checkout_button'),
                  onTap: onRetry,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color(0xFF1F6FEB),
                      borderRadius: .all(.circular(8)),
                    ),
                    child: Padding(
                      padding: .symmetric(horizontal: 16, vertical: 10),
                      child: Text(
                        'Retry Checkout',
                        style: TextStyle(
                          color: Color(0xFFFFFFFF),
                          fontSize: 13,
                          fontWeight: .w600,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                _BackButton(onBack: onBack),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Ready checkout screen combining ancestor `ShopScope.storefront` reads with
/// local `ShopScope.checkout` actions and calculators.
final class const CheckoutScreen({
  super.key,
  required final VoidCallback onBack,
}) extends StatefulWidget {
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

final class _CheckoutScreenState extends State<CheckoutScreen> {
  bool _submitting = false;
  OrderReceipt? _receipt;
  String? _errorMessage;

  Future<void> _submitOrder(PlaceOrderAction placeOrder) async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    try {
      final receipt = await placeOrder();
      if (!mounted) return;
      setState(() {
        _receipt = receipt;
      });
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.message;
      });
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0D1117),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const .all(24),
            child: switch (_receipt) {
              final receipt? => _OrderConfirmationCard(
                receipt: receipt,
                onBack: widget.onBack,
              ),
              null => CircuitBuilder<CartStore>(
                circuitTag: ShopScope.storefront,
                builder: (_, cart) => CircuitBuilder<StoreApiClient>.tagged(
                  tag: ApiTarget.catalog,
                  circuitTag: ShopScope.storefront,
                  builder: (_, catalogClient) => CircuitBuilder<TaxCalculator>(
                    builder: (_, taxCalculator) => CircuitBuilder<PlaceOrderAction>(
                      builder: (_, placeOrder) =>
                          ValueListenableBuilder<List<CartItem>>(
                            valueListenable: cart.items,
                            builder: (_, items, _) {
                              final subtotal = cart.subtotalCents;
                              final tax = taxCalculator.calculateTaxCents(
                                subtotal,
                              );
                              final total = subtotal + tax;
                              return DecoratedBox(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF161B22),
                                  borderRadius: const .all(.circular(12)),
                                  border: Border.all(
                                    color: const Color(0xFF30363D),
                                  ),
                                ),
                                child: Padding(
                                  padding: const .all(24),
                                  child: Column(
                                    mainAxisSize: .min,
                                    crossAxisAlignment: .stretch,
                                    children: [
                                      Row(
                                        children: [
                                          const Expanded(
                                            child: Text(
                                              'Checkout Summary',
                                              style: TextStyle(
                                                color: Color(0xFFE6EDF3),
                                                fontSize: 20,
                                                fontWeight: .bold,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            'catalog=${catalogClient.target.name}',
                                            style: const TextStyle(
                                              color: Color(0xFF9BA7B4),
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 16),
                                      for (final item in items) ...[
                                        Padding(
                                          padding: const .only(bottom: 8),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  '${item.quantity}x ${item.product.name}',
                                                  style: const TextStyle(
                                                    color: Color(0xFFE6EDF3),
                                                    fontSize: 14,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                formatUsd(item.lineTotalCents),
                                                style: const TextStyle(
                                                  color: Color(0xFF9BA7B4),
                                                  fontSize: 14,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 12),
                                      _AmountRow(
                                        label: 'Subtotal',
                                        value: formatUsd(subtotal),
                                      ),
                                      const SizedBox(height: 4),
                                      _AmountRow(
                                        label: 'Estimated tax (8%)',
                                        value: formatUsd(tax),
                                      ),
                                      const SizedBox(height: 8),
                                      _AmountRow(
                                        label: 'Total',
                                        value: formatUsd(total),
                                        highlight: true,
                                      ),
                                      if (_errorMessage case final msg?) ...[
                                        const SizedBox(height: 10),
                                        Text(
                                          msg,
                                          style: const TextStyle(
                                            color: Color(0xFFF87171),
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 20),
                                      Row(
                                        children: [
                                          _BackButton(onBack: widget.onBack),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: GestureDetector(
                                              key: const Key(
                                                'place_order_button',
                                              ),
                                              onTap:
                                                  _submitting || items.isEmpty
                                                  ? null
                                                  : () => unawaited(
                                                      _submitOrder(placeOrder),
                                                    ),
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  color: _submitting
                                                      ? const Color(0xFF30363D)
                                                      : const Color(0xFF238636),
                                                  borderRadius: const .all(
                                                    .circular(8),
                                                  ),
                                                ),
                                                child: Padding(
                                                  padding: const .symmetric(
                                                    vertical: 12,
                                                  ),
                                                  child: Text(
                                                    _submitting
                                                        ? 'Processing...'
                                                        : 'Place Order',
                                                    textAlign: .center,
                                                    style: const TextStyle(
                                                      color: Color(0xFFFFFFFF),
                                                      fontSize: 14,
                                                      fontWeight: .w600,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                    ),
                  ),
                ),
              ),
            },
          ),
        ),
      ),
    );
  }
}

final class const _OrderConfirmationCard({
  required final OrderReceipt receipt,
  required final VoidCallback onBack,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: const Key('order_confirmed'),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: const .all(.circular(12)),
        border: Border.all(color: const Color(0xFF238636)),
      ),
      child: Padding(
        padding: const .all(24),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          children: [
            const Text(
              'Order Confirmed',
              style: TextStyle(
                color: Color(0xFF3FB950),
                fontSize: 22,
                fontWeight: .bold,
              ),
            ),
            const SizedBox(height: 12),
            _AmountRow(label: 'Order ID', value: receipt.orderId),
            const SizedBox(height: 4),
            _AmountRow(label: 'Payment Ref', value: receipt.paymentReference),
            const SizedBox(height: 4),
            _AmountRow(label: 'Fraud Score', value: '${receipt.riskScore}'),
            const SizedBox(height: 8),
            _AmountRow(
              label: 'Total Charged',
              value: formatUsd(receipt.totalCents),
              highlight: true,
            ),
            const SizedBox(height: 20),
            _BackButton(onBack: onBack, label: 'Back to Catalog'),
          ],
        ),
      ),
    );
  }
}

final class const _AmountRow({
  required final String label,
  required final String value,
  final bool highlight = false,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: highlight
                  ? const Color(0xFFE6EDF3)
                  : const Color(0xFF9BA7B4),
              fontSize: highlight ? 15 : 13,
              fontWeight: highlight ? .bold : .normal,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: highlight
                ? const Color(0xFFE6EDF3)
                : const Color(0xFF9BA7B4),
            fontSize: highlight ? 15 : 13,
            fontWeight: highlight ? .bold : .w600,
          ),
        ),
      ],
    );
  }
}

final class const _BackButton({
  required final VoidCallback onBack,
  final String label = 'Back to Catalog',
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key('back_to_catalog_button'),
      onTap: onBack,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFF21262D),
          borderRadius: const .all(.circular(8)),
          border: Border.all(color: const Color(0xFF30363D)),
        ),
        child: Padding(
          padding: const .symmetric(horizontal: 14, vertical: 10),
          child: Text(
            label,
            textAlign: .center,
            style: const TextStyle(
              color: Color(0xFFE6EDF3),
              fontSize: 13,
              fontWeight: .w600,
            ),
          ),
        ),
      ),
    );
  }
}
