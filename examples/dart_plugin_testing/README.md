# dart_plugin_testing

Multi-region payment processor built with `circuitry` showing enum-tagged gateway implementations, zero-codegen test overrides, and DAG validation errors.

## Highlights

- **Tagged gateways**: `GatewayRegion.us` and `GatewayRegion.eu` distinguish two `PaymentGateway` registrations (`Wire.tag`, `AsyncWire.tag`, `takesTagged`, `getTagged`).
- **Composable overrides**: `buildPaymentWires(usOverride: ..., euOverride: ...)` swaps real gateways for in-memory fakes with no mocks, reflection, or code generation.
- **Validation errors**: `bin/demo.dart` catches and formats `DuplicateWireException`, `MissingWireException`, and `CircularDependencyException` (with exact cycle paths).

## Run

```bash
cd examples/dart_plugin_testing
dart run bin/demo.dart
dart test
```
