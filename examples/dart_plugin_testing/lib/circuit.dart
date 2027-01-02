import 'package:circuitry/circuitry.dart';
import 'package:dart_plugin_testing/actions.dart';
import 'package:dart_plugin_testing/gateways.dart';
import 'package:dart_plugin_testing/models.dart';

/// Builds the payment processor DAG with optional tagged gateway overrides.
///
/// Pass [usOverride] or [euOverride] in tests to substitute fake implementations
/// without mocks, reflection, or code generation.
List<CircuitWire> buildPaymentWires({
  PaymentGateway? usOverride,
  PaymentGateway? euOverride,
}) => [
  switch (usOverride) {
    final gateway? => Wire.tag<PaymentGateway, GatewayRegion>(
      () => gateway,
      tag: .us,
      onDispose: (gw) => gw.close(),
    ),
    null => AsyncWire.tag<PaymentGateway, GatewayRegion>(
      () => RegionalPaymentGateway.connect(
        region: .us,
        endpoint: 'https://payments.us.example.com',
      ),
      tag: .us,
      onDispose: (gw) => gw.close(),
    ),
  },
  switch (euOverride) {
    final gateway? => Wire.tag<PaymentGateway, GatewayRegion>(
      () => gateway,
      tag: .eu,
      onDispose: (gw) => gw.close(),
    ),
    null => AsyncWire.tag<PaymentGateway, GatewayRegion>(
      () => RegionalPaymentGateway.connect(
        region: .eu,
        endpoint: 'https://payments.eu.example.com',
      ),
      tag: .eu,
      onDispose: (gw) => gw.close(),
    ),
  },
  Wire(TransactionLedger.new),
  TriggerWire.takesTagged<PaymentGateway, GatewayRegion>(.us)
      .takesTagged<PaymentGateway, GatewayRegion>(.eu)
      .takes<TransactionLedger>()
      .to(
        (deps) => ChargeCustomerAction(
          usGateway: deps.$1.$1,
          euGateway: deps.$1.$2,
          ledger: deps.$2,
        ),
      ),
  TriggerWire.takesTagged<PaymentGateway, GatewayRegion>(.us)
      .takesTagged<PaymentGateway, GatewayRegion>(.eu)
      .takes<TransactionLedger>()
      .to(
        (deps) => RefundAction(
          usGateway: deps.$1.$1,
          euGateway: deps.$1.$2,
          ledger: deps.$2,
        ),
      ),
];
