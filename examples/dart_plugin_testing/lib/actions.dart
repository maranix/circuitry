import 'package:circuitry/circuitry.dart';
import 'package:dart_plugin_testing/gateways.dart';
import 'package:dart_plugin_testing/models.dart';

PaymentGateway _selectGateway(
  GatewayRegion region,
  PaymentGateway usGateway,
  PaymentGateway euGateway,
) => switch (region) {
  .us => usGateway,
  .eu => euGateway,
};

/// Routes a customer charge to the regional gateway matching [ChargeRequest.region].
final class ChargeCustomerAction({
  required final PaymentGateway usGateway,
  required final PaymentGateway euGateway,
  required final TransactionLedger ledger,
}) implements CircuitAction {
  Future<PaymentReceipt> call(ChargeRequest request) async {
    final gateway = _selectGateway(request.region, usGateway, euGateway);
    final receipt = await gateway.charge(request);
    ledger.recordCharge(receipt);
    return receipt;
  }
}

/// Looks up a previously recorded charge and refunds it via the matching regional gateway.
final class RefundAction({
  required final PaymentGateway usGateway,
  required final PaymentGateway euGateway,
  required final TransactionLedger ledger,
}) implements CircuitAction {
  Future<RefundReceipt> call(String transactionId) async {
    final receipt = ledger.findCharge(transactionId);
    if (receipt == null) {
      throw ArgumentError.value(
        transactionId,
        'transactionId',
        'No recorded charge found for transaction ID.',
      );
    }
    final gateway = _selectGateway(receipt.region, usGateway, euGateway);
    final refund = await gateway.refund(receipt);
    ledger.recordRefund(refund);
    return refund;
  }
}
