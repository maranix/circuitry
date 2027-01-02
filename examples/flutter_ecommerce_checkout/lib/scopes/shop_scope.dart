/// Enum tags identifying nested [CircuitProvider] scopes in the storefront app.
enum ShopScope {
  /// Lightweight root scope mounted immediately on launch.
  storefront,

  /// Deferred scope mounted only while the user is inside Checkout.
  checkout,
}

/// Enum tags distinguishing multiple [StoreApiClient] registrations without
/// inventing single-use wrapper classes.
enum ApiTarget {
  /// Catalog browsing API endpoint.
  catalog,

  /// Payments and fraud-screening API endpoint.
  payments,
}
