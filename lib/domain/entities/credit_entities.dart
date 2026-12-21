import 'pos_enums.dart';

/// Immutable customer debt ledger record for credit sales, repayments, and void/refund reversals.
class CreditLedgerEntry {
  const CreditLedgerEntry({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.type,
    required this.amount,
    required this.balanceAfter,
    required this.actorUserId,
    required this.actorName,
    required this.createdAt,
    this.paymentMethod,
    this.referenceNo,
    this.saleId,
    this.invoiceNumber,
    this.note,
  });

  final String id;
  final String customerId;
  final String customerName;
  final CreditTransactionType type;
  final int amount;
  final int balanceAfter;
  final PaymentMethod? paymentMethod;
  final String? referenceNo;
  final String? saleId;
  final String? invoiceNumber;
  final String? note;
  final String actorUserId;
  final String actorName;
  final DateTime createdAt;

  bool get increasesDebt => type == CreditTransactionType.creditSale;
}
