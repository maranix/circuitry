import 'package:circuitry/circuitry.dart';
import 'package:dart_plugin_testing/actions.dart';
import 'package:dart_plugin_testing/circuit.dart';
import 'package:dart_plugin_testing/gateways.dart';
import 'package:dart_plugin_testing/models.dart';
import 'package:test/test.dart';

final class _FakePaymentGateway(@override final GatewayRegion region)
    implements PaymentGateway {
  final List<ChargeRequest> charges = [];
  final List<PaymentReceipt> refunds = [];
  bool _isClosed = false;

  @override
  bool get isClosed => _isClosed;

  @override
  Future<PaymentReceipt> charge(ChargeRequest request) async {
    charges.add(request);
    return PaymentReceipt(
      transactionId: 'fake-${region.name}-${charges.length}',
      region: region,
      customerId: request.customerId,
      amountCents: request.amountCents,
      currency: request.currency,
    );
  }

  @override
  Future<RefundReceipt> refund(PaymentReceipt receipt) async {
    refunds.add(receipt);
    return RefundReceipt(
      refundId: 'fake-rf-${region.name}-${refunds.length}',
      originalTransactionId: receipt.transactionId,
      region: region,
      amountCents: receipt.amountCents,
    );
  }

  @override
  Future<void> close() async {
    _isClosed = true;
  }
}

final class _NodeA(final _NodeC dependency);
final class _NodeB(final _NodeA dependency);
final class _NodeC(final _NodeB dependency);
final class _NeedsLedger(final TransactionLedger ledger);

void main() {
  test(
    'routes US and EU charges and refunds to distinct tagged fake gateways',
    () async {
      final usFake = _FakePaymentGateway(.us);
      final euFake = _FakePaymentGateway(.eu);

      final circuit = await Circuit.build(
        buildPaymentWires(usOverride: usFake, euOverride: euFake),
      );

      final charge = circuit.get<ChargeCustomerAction>();
      final refund = circuit.get<RefundAction>();

      final usReceipt = await charge(
        const ChargeRequest(
          region: .us,
          customerId: 'c-us',
          amountCents: 1_500,
          currency: 'USD',
        ),
      );
      final euReceipt = await charge(
        const ChargeRequest(
          region: .eu,
          customerId: 'c-eu',
          amountCents: 3_000,
          currency: 'EUR',
        ),
      );
      final euRefund = await refund(euReceipt.transactionId);

      expect(
        circuit.getTagged<PaymentGateway, GatewayRegion>(.us),
        same(usFake),
      );
      expect(
        circuit.getTagged<PaymentGateway, GatewayRegion>(.eu),
        same(euFake),
      );
      expect(usReceipt.transactionId, equals('fake-us-1'));
      expect(euReceipt.transactionId, equals('fake-eu-1'));
      expect(euRefund.refundId, equals('fake-rf-eu-1'));
      expect(usFake.charges, hasLength(1));
      expect(usFake.refunds, isEmpty);
      expect(euFake.charges, hasLength(1));
      expect(euFake.refunds, hasLength(1));
      expect(circuit.get<TransactionLedger>().charges, hasLength(2));
      expect(circuit.get<TransactionLedger>().refunds, hasLength(1));

      await circuit.dispose();

      expect(usFake.isClosed, isTrue);
      expect(euFake.isClosed, isTrue);
    },
  );

  test('throws DuplicateWireException for duplicate untagged keys', () async {
    try {
      await Circuit.build([
        Wire(TransactionLedger.new),
        Wire(TransactionLedger.new),
      ]);
      fail('Expected DuplicateWireException');
    } on DuplicateWireException catch (error) {
      expect(error.key, equals((TransactionLedger, null)));
    }
  });

  test('throws MissingWireException with missingKey and requiredBy', () async {
    try {
      await Circuit.build([
        Wire.takes<TransactionLedger>().to(_NeedsLedger.new),
      ]);
      fail('Expected MissingWireException');
    } on MissingWireException catch (error) {
      expect(error.missingKey, equals((TransactionLedger, null)));
      expect(error.requiredBy, equals((_NeedsLedger, null)));
    }
  });

  test('throws CircularDependencyException with exact cycle path', () async {
    try {
      await Circuit.build([
        Wire.takes<_NodeC>().to(_NodeA.new),
        Wire.takes<_NodeA>().to(_NodeB.new),
        Wire.takes<_NodeB>().to(_NodeC.new),
      ]);
      fail('Expected CircularDependencyException');
    } on CircularDependencyException catch (error) {
      expect(
        error.cycle,
        equals([
          (_NodeA, null),
          (_NodeC, null),
          (_NodeB, null),
          (_NodeA, null),
        ]),
      );
    }
  });

  test(
    'throws DisposedCircuitException when calling get after dispose',
    () async {
      final circuit = await Circuit.build(buildPaymentWires());
      await circuit.dispose();

      expect(
        () => circuit.get<TransactionLedger>(),
        throwsA(isA<DisposedCircuitException>()),
      );
    },
  );

  test('empty circuit reports graph.maxLevel == -1', () async {
    final circuit = await Circuit.build([]);
    addTearDown(circuit.dispose);

    expect(circuit.graph.maxLevel, equals(-1));
    expect(circuit.graph.topologicalOrder, isEmpty);
  });
}
