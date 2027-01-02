import 'dart:io';

import 'package:circuitry/circuitry.dart';
import 'package:dart_plugin_testing/actions.dart';
import 'package:dart_plugin_testing/circuit.dart';
import 'package:dart_plugin_testing/gateways.dart';
import 'package:dart_plugin_testing/models.dart';

final class _NodeA(final _NodeC dependency);
final class _NodeB(final _NodeA dependency);
final class _NodeC(final _NodeB dependency);
final class _ServiceWithMissingDep(final TransactionLedger ledger);

Future<void> main() async {
  assert(() {
    CircuitRegistry.instance.registerVmServiceExtensions();
    return true;
  }());

  final circuit = await Circuit.build(
    buildPaymentWires(),
    debugTag: 'payment_processor',
  );

  try {
    final charge = circuit.get<ChargeCustomerAction>();
    final refund = circuit.get<RefundAction>();

    final usReceipt = await charge(
      const ChargeRequest(
        region: .us,
        customerId: 'cust-us-1',
        amountCents: 2_500,
        currency: 'USD',
      ),
    );
    final euReceipt = await charge(
      const ChargeRequest(
        region: .eu,
        customerId: 'cust-eu-1',
        amountCents: 4_200,
        currency: 'EUR',
      ),
    );
    final refundReceipt = await refund(usReceipt.transactionId);

    final usGateway = circuit.getTagged<PaymentGateway, GatewayRegion>(.us);
    stdout.writeln(
      'Charged ${usReceipt.transactionId} via ${usGateway.region.name} '
      'and ${euReceipt.transactionId}; refunded ${refundReceipt.refundId}.',
    );

    stdout.writeln('\nMermaid DAG:');
    stdout.writeln(circuit.inspect().toMermaid());
  } finally {
    await circuit.dispose();
  }

  stdout.writeln('\nDAG validation errors:');

  try {
    await Circuit.build([
      Wire(TransactionLedger.new),
      Wire(TransactionLedger.new),
    ]);
  } on DuplicateWireException catch (error) {
    stdout.writeln(
      '  DuplicateWireException: key=${error.key.format()} (${error.message})',
    );
  }

  try {
    await Circuit.build([
      Wire.takes<TransactionLedger>().to(_ServiceWithMissingDep.new),
    ]);
  } on MissingWireException catch (error) {
    stdout.writeln(
      '  MissingWireException: missing=${error.missingKey.format()}, '
      'requiredBy=${error.requiredBy?.format()}',
    );
  }

  try {
    await Circuit.build([
      Wire.takes<_NodeC>().to(_NodeA.new),
      Wire.takes<_NodeA>().to(_NodeB.new),
      Wire.takes<_NodeB>().to(_NodeC.new),
    ]);
  } on CircularDependencyException catch (error) {
    final path = error.cycle.map((key) => key.format()).join(' -> ');
    stdout.writeln('  CircularDependencyException: cycle=$path');
  }
}
