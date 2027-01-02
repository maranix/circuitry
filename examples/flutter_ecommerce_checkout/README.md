# flutter_ecommerce_checkout

Storefront app demonstrating instant root startup paired with a deferred, multi-wave async checkout sub-circuit using `circuitry_flutter` (pure `package:flutter/widgets.dart`, zero Material dependency).

## Parallel Wave Topology

`ShopScope.storefront` mounts synchronously with zero `AsyncWire`s so the catalog renders immediately:

- `StoreApiClient` (`tag: ApiTarget.catalog`)
- `CartStore` (`ValueListenable` cart & receipt state)
- `AddToCartAction`, `RemoveFromCartAction` (`TriggerWire`)

`ShopScope.checkout` mounts only inside `CheckoutProviderHost`:

- **Wave 0 (parallel)**: `PaymentGateway`, `FraudAnalyzer` (both depending on `StoreApiClient#payments`), and `TaxCalculator`
- **Wave 1**: `CheckoutCoordinator` (joining all three wave-0 services)
- **Action**: `PlaceOrderAction` (`TriggerWire`)

Leaving Checkout unmounts `CheckoutProviderHost`, disposing wave 1 (`CheckoutCoordinator`) before wave 0 (`PaymentGateway`, `FraudAnalyzer`, `TaxCalculator`), and wave 0 before `StoreApiClient#payments`, while keeping `CartStore` and `StoreApiClient#catalog` alive.

## Layout

- `lib/scopes/shop_scope.dart` — `ShopScope` and `ApiTarget` enum tags.
- `lib/services/` — `StoreApiClient`, `CartStore`, and checkout wave services.
- `lib/actions/` — Storefront and checkout actions + wire builders.
- `lib/ui/` — `CatalogScreen`, `CheckoutProviderHost`, and `CheckoutScreen`.
- `lib/main.dart` — `ShopApp` switching views inside `ShopScope.storefront` so Checkout remains a descendant of the storefront scope.
- `test/checkout_flow_test.dart` — Verifies fast startup, parallel wave order, cross-scope reads, order confirmation, reverse disposal order, and `CircuitErrorView`.

## Commands

```bash
cd examples/flutter_ecommerce_checkout
flutter test
flutter run
```
