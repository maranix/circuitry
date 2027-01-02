import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_ecommerce_checkout/actions/cart_actions.dart';
import 'package:flutter_ecommerce_checkout/actions/checkout_actions.dart';
import 'package:flutter_ecommerce_checkout/scopes/shop_scope.dart';
import 'package:flutter_ecommerce_checkout/services/cart_store.dart';
import 'package:flutter_ecommerce_checkout/services/checkout_services.dart';
import 'package:flutter_ecommerce_checkout/ui/catalog_screen.dart';
import 'package:flutter_ecommerce_checkout/ui/checkout_screen.dart';

void main() {
  if (kDebugMode) {
    CircuitRegistry.instance.registerVmServiceExtensions();
  }
  runApp(const ShopApp());
}

/// Root storefront app keeping startup instantaneous by deferring heavy async
/// checkout initialization to [CheckoutProviderHost].
final class const ShopApp({
  super.key,
  final PaymentGatewayConnector? connectPayments,
  final LifecycleEventCallback? onLifecycle,
  final CircuitStateListener? onStorefrontStateChange,
  final CircuitStateListener? onCheckoutStateChange,
}) extends StatefulWidget {
  @override
  State<ShopApp> createState() => _ShopAppState();
}

final class _ShopAppState extends State<ShopApp> {
  // Cached on State so widget rebuilds never allocate fresh wire instances.
  late final List<CircuitWire> _storefrontWires = buildStorefrontWires(
    onLifecycle: widget.onLifecycle,
  );
  bool _inCheckout = false;

  void _openCheckout() {
    setState(() {
      _inCheckout = true;
    });
  }

  void _closeCheckout() {
    setState(() {
      _inCheckout = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      color: const Color(0xFF1F6FEB),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (ctx, _, _) => builder(ctx),
      ),
      home: CircuitProvider(
        tag: ShopScope.storefront,
        wires: _storefrontWires,
        listener: (context, state) {
          switch (state) {
            case CircuitBuilding():
              debugPrint('[StorefrontScope] Compiling root graph...');
            case CircuitReady(:final circuit):
              // Read from state rather than CircuitProvider.of(context).
              debugPrint(
                '[StorefrontScope] Ready (${circuit.graph.wireMap.length} wires).',
              );
            case CircuitFailure(:final error):
              debugPrint('[StorefrontScope] Failed: $error');
          }
          widget.onStorefrontStateChange?.call(context, state);
        },
        builder: (_, state) => switch (state) {
          CircuitBuilding() => const ColoredBox(
            color: Color(0xFF0D1117),
            child: Center(
              child: Directionality(
                textDirection: .ltr,
                child: Text(
                  'Starting storefront...',
                  style: TextStyle(color: Color(0xFF9BA7B4), fontSize: 15),
                ),
              ),
            ),
          ),
          CircuitReady(:final circuit) =>
            _inCheckout
                ? CheckoutProviderHost(
                    cartStore: circuit.get<CartStore>(),
                    connectPayments: widget.connectPayments,
                    onLifecycle: widget.onLifecycle,
                    onCheckoutStateChange: widget.onCheckoutStateChange,
                    onBack: _closeCheckout,
                  )
                : CatalogScreen(onProceedToCheckout: _openCheckout),
          final CircuitFailure failure => CircuitErrorView(failure),
        },
      ),
    );
  }
}
