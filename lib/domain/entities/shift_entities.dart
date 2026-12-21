import 'pos_enums.dart';

/// Petty cash / cash drawer adjustment recorded during an active shift.
class CashDrawerMovement {
  const CashDrawerMovement({
    required this.id,
    required this.shiftId,
    required this.type,
    required this.amount,
    required this.reason,
    required this.actorUserId,
    required this.actorName,
    required this.actorRole,
    required this.createdAt,
    this.note,
  });

  final String id;
  final String shiftId;
  final CashMovementType type;
  final int amount;
  final String reason;
  final String? note;
  final String actorUserId;
  final String actorName;
  final UserRole actorRole;
  final DateTime createdAt;

  /// Signed impact on cash drawer balance (`+amount` for Cash In, `-amount` for Cash Out).
  int get signedAmount => type == CashMovementType.cashIn ? amount : -amount;
}

/// Represents a register shift from opening cash entry to Z-Report close reconciliation.
class ShiftRecord {
  const ShiftRecord({
    required this.id,
    required this.counterId,
    required this.counterName,
    required this.shopName,
    required this.status,
    required this.openingCash,
    required this.openedByUserId,
    required this.openedByName,
    required this.openedAt,
    this.openingNote,
    this.closedByUserId,
    this.closedByName,
    this.closedAt,
    this.actualCash,
    this.expectedCash,
    this.varianceAmount,
    this.closingNote,
  });

  final String id;
  final String counterId;
  final String counterName;
  final String shopName;
  final ShiftStatus status;
  final int openingCash;
  final String openedByUserId;
  final String openedByName;
  final DateTime openedAt;
  final String? openingNote;
  final String? closedByUserId;
  final String? closedByName;
  final DateTime? closedAt;
  final int? actualCash;
  final int? expectedCash;
  final int? varianceAmount;
  final String? closingNote;

  bool get isOpen => status == ShiftStatus.open;
  bool get isClosed => status == ShiftStatus.closed;
}

/// Complete X-Report (mid-shift live) or Z-Report (end-of-shift closed) summary.
class ShiftReportSummary {
  const ShiftReportSummary({
    required this.shift,
    required this.generatedAt,
    required this.saleCount,
    required this.subtotalAmount,
    required this.discountAmount,
    required this.taxAmount,
    required this.netSalesAmount,
    required this.voidedCount,
    required this.voidedAmount,
    required this.refundedCount,
    required this.refundedAmount,
    required this.cashSalesNet,
    required this.mobileWalletSales,
    required this.cardSales,
    required this.bankTransferSales,
    required this.creditSales,
    required this.priorShiftCashRefunds,
    required this.cashInTotal,
    required this.cashOutTotal,
    required this.cashMovements,
  });

  final ShiftRecord shift;
  final DateTime generatedAt;
  final int saleCount;
  final int subtotalAmount;
  final int discountAmount;
  final int taxAmount;
  final int netSalesAmount;
  final int voidedCount;
  final int voidedAmount;
  final int refundedCount;
  final int refundedAmount;
  final int cashSalesNet;
  final int mobileWalletSales;
  final int cardSales;
  final int bankTransferSales;
  final int creditSales;
  final int priorShiftCashRefunds;
  final int cashInTotal;
  final int cashOutTotal;
  final List<CashDrawerMovement> cashMovements;

  bool get isZReport => shift.isClosed;

  int get nonCashCollectedSales =>
      mobileWalletSales + cardSales + bankTransferSales;

  int get expectedCash =>
      shift.expectedCash ??
      (shift.openingCash +
          cashSalesNet -
          priorShiftCashRefunds +
          cashInTotal -
          cashOutTotal);

  int? get actualCash => shift.actualCash;

  /// Positive = Over (ပိုငွေ), Negative = Short (လိုငွေ), Zero = Balanced (ကိုက်ညီသည်).
  int? get variance =>
      shift.varianceAmount ??
      (actualCash == null ? null : actualCash! - expectedCash);
}
