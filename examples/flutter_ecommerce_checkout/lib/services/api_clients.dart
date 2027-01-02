import 'package:flutter_ecommerce_checkout/scopes/shop_scope.dart';

/// Shared HTTP API client differentiated via [ApiTarget] enum tags.
final class StoreApiClient({
  required final ApiTarget target,
  required final String baseUrl,
}) {
  bool _closed = false;

  /// Creates the catalog browsing client (usable as a tear-off).
  new catalog()
    : this(target: .catalog, baseUrl: 'https://catalog.shop.example');

  /// Creates the payments API client (usable as a tear-off).
  new payments()
    : this(target: .payments, baseUrl: 'https://payments.shop.example');

  /// Whether [close] has been invoked during scope disposal.
  bool get isClosed => _closed;

  /// Releases underlying client resources.
  void close() {
    _closed = true;
  }
}

/// Immutable catalog entry displayed on the storefront.
final class const CatalogProduct({
  required final String sku,
  required final String name,
  required final int unitPriceCents,
});

/// Sample catalog items available immediately at startup.
const List<CatalogProduct> sampleCatalog = [
  CatalogProduct(
    sku: 'kbd_01',
    name: 'Mechanical Keyboard',
    unitPriceCents: 12900,
  ),
  CatalogProduct(sku: 'mse_02', name: 'Ergonomic Mouse', unitPriceCents: 6400),
  CatalogProduct(sku: 'dck_03', name: 'USB-C Dock', unitPriceCents: 8900),
];

/// Formats integer cents as a USD price string (e.g. `12900` -> `$129.00`).
String formatUsd(int cents) {
  final dollars = cents ~/ 100;
  final remainder = (cents.abs() % 100).toString().padLeft(2, '0');
  return '\$$dollars.$remainder';
}
