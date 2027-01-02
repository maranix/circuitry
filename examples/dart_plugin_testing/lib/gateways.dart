import 'package:dart_plugin_testing/models.dart';

/// Seam implemented by production and test payment gateways.
abstract interface class PaymentGateway {
  GatewayRegion get region;
  bool get isClosed;
  Future<PaymentReceipt> charge(ChargeRequest request);
  Future<RefundReceipt> refund(PaymentReceipt receipt);
  Future<void> close();
}

/// Default regional [PaymentGateway] implementation simulating an async connection.
final class RegionalPaymentGateway({
  @override required final GatewayRegion region,
  required final String endpoint,
}) implements PaymentGateway {
  int _sequence = 0;
  bool _isClosed = false;

  @override
  bool get isClosed => _isClosed;

  /// Connects to the payment gateway for [region] at [endpoint].
  static Future<PaymentGateway> connect({
    required GatewayRegion region,
    required String endpoint,
  }) async => RegionalPaymentGateway(region: region, endpoint: endpoint);

  @override
  Future<PaymentReceipt> charge(ChargeRequest request) async {
    _ensureOpen();
    final id = '${region.name}-tx-${++_sequence}';
    return PaymentReceipt(
      transactionId: id,
      region: region,
      customerId: request.customerId,
      amountCents: request.amountCents,
      currency: request.currency,
    );
  }

  @override
  Future<RefundReceipt> refund(PaymentReceipt receipt) async {
    _ensureOpen();
    final id = '${region.name}-rf-${++_sequence}';
    return RefundReceipt(
      refundId: id,
      originalTransactionId: receipt.transactionId,
      region: region,
      amountCents: receipt.amountCents,
    );
  }

  @override
  Future<void> close() async {
    _isClosed = true;
  }

  void _ensureOpen() {
    if (_isClosed) {
      throw StateError(
        'PaymentGateway (${region.name}) at $endpoint is closed.',
      );
    }
  }
}

/// In-memory ledger recording processed charges and refunds.
final class TransactionLedger {
  final List<PaymentReceipt> _charges = [];
  final List<RefundReceipt> _refunds = [];

  List<PaymentReceipt> get charges => .unmodifiable(_charges);
  List<RefundReceipt> get refunds => .unmodifiable(_refunds);

  void recordCharge(PaymentReceipt receipt) => _charges.add(receipt);

  void recordRefund(RefundReceipt receipt) => _refunds.add(receipt);

  PaymentReceipt? findCharge(String transactionId) {
    for (final charge in _charges) {
      if (charge.transactionId == transactionId) return charge;
    }
    return null;
  }
}
