/// Processing region identifying a tagged `PaymentGateway` registration.
enum GatewayRegion { us, eu }

/// Request passed to `ChargeCustomerAction`.
final class const ChargeRequest({
  required final GatewayRegion region,
  required final String customerId,
  required final int amountCents,
  required final String currency,
});

/// Receipt returned after a regional gateway approves a charge.
final class const PaymentReceipt({
  required final String transactionId,
  required final GatewayRegion region,
  required final String customerId,
  required final int amountCents,
  required final String currency,
});

/// Receipt returned after a regional gateway refunds a prior charge.
final class const RefundReceipt({
  required final String refundId,
  required final String originalTransactionId,
  required final GatewayRegion region,
  required final int amountCents,
});
