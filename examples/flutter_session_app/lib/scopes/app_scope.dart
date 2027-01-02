/// Enum tags identifying nested [CircuitProvider] scopes in the session app.
///
/// Using enum tags allows descendants in deeply nested subtrees to resolve
/// ancestor containers in O(1) via `CircuitProvider.of(context, tag: ...)` or
/// `CircuitBuilder(circuitTag: ...)`.
enum AppScope {
  /// Root application scope owning shared infrastructure and auth state.
  global,

  /// Per-user scope mounted only while a user session is active.
  session,
}
