import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_ecommerce_checkout/main.dart';
import 'package:flutter_ecommerce_checkout/services/cart_store.dart';
import 'package:flutter_ecommerce_checkout/services/checkout_services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'root renders immediately without checkout init, checkout runs parallel waves, places order, and disposes in reverse order',
    (tester) async {
      final events = <String>[];
      CartStore? cartStore;

      await tester.pumpWidget(
        ShopApp(
          onLifecycle: events.add,
          onStorefrontStateChange: (_, state) {
            if (state case CircuitReady(:final circuit)) {
              cartStore = circuit.get<CartStore>();
            }
          },
        ),
      );
      await tester.pump();

      // Storefront renders immediately with zero checkout initialization.
      expect(find.text('Storefront Catalog'), findsOneWidget);
      expect(events, isEmpty);
      expect(cartStore, isNotNull);

      // Add a product and enter Checkout.
      await tester.tap(find.byKey(const Key('add_kbd_01')));
      await tester.pump();
      expect(find.text('1 item(s) • Subtotal \$129.00'), findsOneWidget);

      await tester.tap(find.byKey(const Key('checkout_button')));
      await tester.pump();

      // Building skeleton appears while Wave 0 (TaxCalculator) starts.
      expect(find.text('Preparing checkout...'), findsOneWidget);
      expect(events, contains('init:start:tax_calculator'));
      expect(events, isNot(contains('init:start:checkout_coordinator')));

      // Advance past Wave 0 (120ms) so Wave 1 (gateway + fraud) runs concurrently.
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump();
      expect(
        events,
        containsAll([
          'init:start:payment_gateway',
          'init:start:fraud_analyzer',
          'init:done:tax_calculator',
        ]),
      );
      // Wave 2 must not start before Wave 1 completes.
      expect(events, isNot(contains('init:start:checkout_coordinator')));

      // Advance past Wave 1 (160ms max) and Wave 2 (40ms).
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pump();

      expect(find.text('Checkout Summary'), findsOneWidget);
      expect(events, contains('init:done:checkout_coordinator'));
      // Ancestor tagged ApiTarget.catalog client is readable from inside Checkout.
      expect(find.text('catalog=catalog'), findsOneWidget);
      // Subtotal $129.00 + 8% tax ($10.32) = $139.32.
      expect(find.text('\$139.32'), findsOneWidget);

      // Place order clears cart and displays confirmation receipt.
      await tester.tap(find.byKey(const Key('place_order_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();

      expect(find.byKey(const Key('order_confirmed')), findsOneWidget);
      expect(find.text('ORD-1001'), findsOneWidget);
      expect(cartStore!.itemCount, 0);

      // Leaving Checkout disposes wave 1 before wave 0, then payments client.
      events.clear();
      await tester.tap(find.byKey(const Key('back_to_catalog_button')));
      await tester.pump();

      expect(find.text('Storefront Catalog'), findsOneWidget);
      expect(
        find.text('Last order ORD-1001 confirmed (\$139.32).'),
        findsOneWidget,
      );
      expect(cartStore!.isDisposed, isFalse);

      final coordinatorIdx = events.indexOf('dispose:checkout_coordinator');
      final gatewayIdx = events.indexOf('dispose:payment_gateway');
      final fraudIdx = events.indexOf('dispose:fraud_analyzer');
      final taxIdx = events.indexOf('dispose:tax_calculator');
      final paymentsClientIdx = events.indexOf('dispose:payments_client');

      expect(coordinatorIdx, greaterThanOrEqualTo(0));
      expect(gatewayIdx, greaterThan(coordinatorIdx));
      expect(fraudIdx, greaterThan(coordinatorIdx));
      expect(taxIdx, greaterThan(coordinatorIdx));
      expect(paymentsClientIdx, greaterThan(gatewayIdx));
      expect(paymentsClientIdx, greaterThan(fraudIdx));
      // Global storefront catalog client was not disposed.
      expect(events, isNot(contains('dispose:catalog_client')));
    },
  );

  testWidgets(
    'checkout initialization failure renders CircuitErrorView and retry recovers',
    (tester) async {
      var attempts = 0;

      await tester.pumpWidget(
        ShopApp(
          connectPayments: (client) async {
            attempts++;
            if (attempts == 1) {
              throw StateError('Gateway unreachable');
            }
            return PaymentGateway.connect(client);
          },
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('add_mse_02')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('checkout_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();

      expect(find.byType(CircuitErrorView), findsOneWidget);
      expect(find.textContaining('Gateway unreachable'), findsOneWidget);
      expect(find.byKey(const Key('retry_checkout_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('retry_checkout_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pump();

      expect(find.text('Checkout Summary'), findsOneWidget);
      expect(attempts, 2);
    },
  );
}
