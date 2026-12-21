// ignore_for_file: prefer_initializing_formals

import '../entities/cart_entities.dart';
import '../entities/pos_enums.dart';
import '../entities/sale_entities.dart';
import '../entities/shop_entities.dart';
import '../errors/pos_failure.dart';
import '../repositories/sales_repository.dart';
import '../utils/uuid_generator.dart';
import 'calculate_tax_usecase.dart';

class CompleteSaleUseCase {
  const CompleteSaleUseCase({
    required SalesRepository salesRepository,
    CalculateTaxUseCase calculateTaxUseCase = const CalculateTaxUseCase(),
  }) : _salesRepository = salesRepository,
       _calculateTaxUseCase = calculateTaxUseCase;

  final SalesRepository _salesRepository;
  final CalculateTaxUseCase _calculateTaxUseCase;

  Future<SaleReceipt> execute({
    required UserSession session,
    required PriceTier priceTier,
    required List<PriceListInfo> priceLists,
    required List<CartLine> items,
    required int orderDiscount,
    required TaxMode taxMode,
    required double taxRatePercent,
    required List<PaymentEntry> payments,
    Customer? customer,
    String? customerName,
  }) async {
    if (!session.role.canSell) {
      throw const PosException('ဤအကောင့်တွင် အရောင်းပြုလုပ်ခွင့် မရှိပါ။');
    }
    if (items.isEmpty) {
      throw const PosException('ဈေးခြင်းတောင်းထဲတွင် ပစ္စည်းမရှိပါ။');
    }
    if (payments.isEmpty) {
      throw const PosException('ငွေပေးချေမှု ထည့်သွင်းပါ။');
    }

    final totals = _calculateTaxUseCase.execute(
      items: items,
      orderDiscount: orderDiscount,
      taxMode: taxMode,
      taxRatePercent: taxRatePercent,
    );

    final hasCredit = payments.any((p) => p.method == PaymentMethod.credit);
    if (hasCredit) {
      if (customer == null) {
        throw const PosException(
          'အကြွေးစနစ်အတွက် ဝယ်သူ (Customer) ရွေးချယ်ပါ။',
        );
      }
      final creditPortion = payments
          .where((p) => p.method == PaymentMethod.credit)
          .fold<int>(0, (sum, p) => sum + p.amount);
      if (customer.creditLimit > 0 &&
          customer.creditBalance + creditPortion > customer.creditLimit) {
        throw const PosException('ဝယ်သူ၏ အကြွေးကန့်သတ်ချက် ကျော်လွန်နေပါသည်။');
      }
    }

    final nonCashTotal = payments
        .where((p) => p.method != PaymentMethod.cash)
        .fold<int>(0, (sum, entry) => sum + entry.amount);
    if (nonCashTotal > totals.grandTotal) {
      throw PosException(
        'အမ်းငွေတွက်ချက်မှုကို ငွေသားပေးချေမှုအတွက်သာ သတ်မှတ်ထားပါသည်။ ငွေသားမဟုတ်သော ပေးချေမှုသည် ကျသင့်ငွေ (${totals.grandTotal} ကျပ်) ထက် မကျော်ရပါ။',
        code: 'NON_CASH_OVERPAYMENT',
      );
    }

    final tenderedTotal = payments.fold<int>(
      0,
      (sum, entry) => sum + entry.amount,
    );
    if (tenderedTotal < totals.grandTotal) {
      throw const PosException('ပေးချေငွေ မလုံလောက်ပါ။');
    }

    final reconciledPayments = _reconcileOverpaidCash(
      payments: payments,
      due: totals.grandTotal,
    );

    final priceListId = _resolvePriceListId(priceLists, priceTier);
    final receiptUuid = UuidGenerator.v7();

    return _salesRepository.submitSale(
      session: session,
      priceTier: priceTier,
      priceListId: priceListId,
      items: items,
      orderDiscount: totals.orderDiscount,
      taxAmount: totals.tax.taxAmount,
      grandTotal: totals.grandTotal,
      payments: reconciledPayments,
      tenderedTotal: tenderedTotal,
      receiptId: receiptUuid,
      idempotencyKey: receiptUuid,
      customerId: customer?.id,
      customerName:
          customer?.name ??
          (customerName?.trim().isNotEmpty == true
              ? customerName!.trim()
              : null),
    );
  }

  List<PaymentEntry> _reconcileOverpaidCash({
    required List<PaymentEntry> payments,
    required int due,
  }) {
    final tendered = payments.fold<int>(0, (sum, p) => sum + p.amount);
    if (tendered <= due) return payments;

    var remainingExcess = tendered - due;
    final result = <PaymentEntry>[];

    for (final p in payments) {
      if (remainingExcess > 0 && p.method == PaymentMethod.cash) {
        final deduct = remainingExcess.clamp(0, p.amount);
        final netCash = p.amount - deduct;
        remainingExcess -= deduct;
        if (netCash > 0) {
          result.add(
            PaymentEntry(
              method: p.method,
              amount: netCash,
              referenceNo: p.referenceNo,
            ),
          );
        }
      } else {
        result.add(p);
      }
    }
    return result;
  }

  String _resolvePriceListId(List<PriceListInfo> lists, PriceTier tier) {
    if (lists.isEmpty) return 'pl-retail';
    for (final list in lists) {
      if (list.priceType == tier) return list.id;
    }
    for (final list in lists) {
      if (list.isDefault) return list.id;
    }
    return lists.first.id;
  }
}
