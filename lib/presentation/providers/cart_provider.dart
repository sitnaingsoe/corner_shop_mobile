import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/audit_entities.dart';
import '../../domain/entities/cart_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/product_entities.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/usecases/manage_cart_usecase.dart';
import '../../domain/utils/uuid_generator.dart';
import 'auth_provider.dart';
import 'catalog_provider.dart';
import 'credit_provider.dart';
import 'di_providers.dart';
import 'inventory_provider.dart';
import 'sales_provider.dart';
import 'shift_provider.dart';

class BarcodeScanResult {
  const BarcodeScanResult._({
    this.product,
    this.cartBaseQty = 0,
    this.errorMessage,
  });

  const BarcodeScanResult.success({
    required Product product,
    required double cartBaseQty,
  }) : this._(product: product, cartBaseQty: cartBaseQty);

  const BarcodeScanResult.failure(String message)
    : this._(errorMessage: message);

  final Product? product;
  final double cartBaseQty;
  final String? errorMessage;

  bool get isSuccess => errorMessage == null && product != null;
}

class CartState {
  const CartState({
    this.cart = const [],
    this.priceTier = PriceTier.retail,
    this.orderDiscountMode = DiscountMode.amount,
    this.orderDiscountValue = 0,
    this.orderDiscount = 0,
    this.selectedCustomer,
    this.customerName = '',
    this.heldBills = const [],
    this.isSubmittingSale = false,
    this.errorMessage,
  });

  final List<CartLine> cart;
  final PriceTier priceTier;
  final DiscountMode orderDiscountMode;
  final int orderDiscountValue;
  final int orderDiscount;
  final Customer? selectedCustomer;
  final String customerName;
  final List<HeldBill> heldBills;
  final bool isSubmittingSale;
  final String? errorMessage;

  String get displayCustomerName => selectedCustomer?.name ?? customerName;

  int get subtotal => cart.fold<int>(0, (sum, line) => sum + line.netTotal);

  CartState copyWith({
    List<CartLine>? cart,
    PriceTier? priceTier,
    DiscountMode? orderDiscountMode,
    int? orderDiscountValue,
    int? orderDiscount,
    Object? selectedCustomer = _sentinel,
    String? customerName,
    List<HeldBill>? heldBills,
    bool? isSubmittingSale,
    Object? errorMessage = _sentinel,
  }) {
    return CartState(
      cart: cart ?? this.cart,
      priceTier: priceTier ?? this.priceTier,
      orderDiscountMode: orderDiscountMode ?? this.orderDiscountMode,
      orderDiscountValue: orderDiscountValue ?? this.orderDiscountValue,
      orderDiscount: orderDiscount ?? this.orderDiscount,
      selectedCustomer: identical(selectedCustomer, _sentinel)
          ? this.selectedCustomer
          : selectedCustomer as Customer?,
      customerName: customerName ?? this.customerName,
      heldBills: heldBills ?? this.heldBills,
      isSubmittingSale: isSubmittingSale ?? this.isSubmittingSale,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

const Object _sentinel = Object();

final cartNotifierProvider = NotifierProvider<CartNotifier, CartState>(
  CartNotifier.new,
);

/// Reactive sale totals combining cart items/discount with the active tax settings.
final cartTotalsProvider = Provider<SaleTotals>((ref) {
  final cartState = ref.watch(cartNotifierProvider);
  final taxMode = ref.watch(authNotifierProvider.select((s) => s.taxMode));
  final taxRatePercent = ref.watch(
    authNotifierProvider.select((s) => s.taxRatePercent),
  );
  return ref
      .watch(calculateTaxUseCaseProvider)
      .execute(
        items: cartState.cart,
        orderDiscount: cartState.orderDiscount,
        taxMode: taxMode,
        taxRatePercent: taxRatePercent,
      );
});

/// Manages active shopping cart lines, pricing tier, discounts, customer, and checkout.
class CartNotifier extends Notifier<CartState> {
  @override
  CartState build() => const CartState();

  ManageCartUseCase get _cartUseCase => ref.read(manageCartUseCaseProvider);

  bool get _allowNegativeStock =>
      ref.read(authNotifierProvider).session?.counter.allowNegativeStock ??
      false;

  void setPriceTier(PriceTier tier) {
    if (state.priceTier == tier) return;
    final updatedCart = _cartUseCase.applyPriceTier(state.cart, tier);
    state = state.copyWith(priceTier: tier, cart: updatedCart);
    _clampOrderDiscount();
  }

  double remainingBaseStock(Product product) {
    return _cartUseCase.remainingBaseStock(state.cart, product);
  }

  String? addProductToCart(
    Product product, {
    ProductUnit? unit,
    double qty = 1,
  }) {
    final res = _cartUseCase.addProduct(
      cart: state.cart,
      product: product,
      priceTier: state.priceTier,
      allowNegativeStock: _allowNegativeStock,
      unit: unit,
      qty: qty,
    );
    if (res.errorMessage != null) return res.errorMessage;
    state = state.copyWith(cart: res.items);
    return null;
  }

  String? scanBarcodeOrSku(String rawCode) {
    return scanBarcodeOrSkuDetailed(rawCode).errorMessage;
  }

  BarcodeScanResult scanBarcodeOrSkuDetailed(String rawCode) {
    final trimmed = rawCode.trim();
    if (trimmed.isEmpty) {
      return const BarcodeScanResult.failure(
        'ဘားကုဒ် သို့မဟုတ် SKU ထည့်သွင်းပါ။',
      );
    }
    final products = ref.read(catalogNotifierProvider).products;
    final matched = _cartUseCase.findByBarcodeOrSku(products, trimmed);
    if (matched == null) {
      return BarcodeScanResult.failure(
        '"$trimmed" နှင့် ကိုက်ညီသော ပစ္စည်းမတွေ့ပါ။',
      );
    }
    final error = addProductToCart(matched);
    if (error != null) {
      return BarcodeScanResult.failure(error);
    }
    return BarcodeScanResult.success(
      product: matched,
      cartBaseQty: baseQtyInCart(matched.id),
    );
  }

  double baseQtyInCart(String productId) {
    return state.cart
        .where((line) => line.product.id == productId)
        .fold<double>(0, (sum, line) => sum + line.baseQty);
  }

  /// Decrements the last matching cart line for [product] by 1 unit, or removes
  /// that line when its quantity reaches 0.
  String? decrementOrRemoveProduct(Product product) {
    final index = state.cart.lastIndexWhere(
      (line) => line.product.id == product.id,
    );
    if (index < 0) return null;
    final line = state.cart[index];
    if (line.qty > 1) {
      return updateLineQty(index, line.qty - 1);
    }
    removeLine(index);
    return null;
  }

  String? updateLineQty(int index, double newQty) {
    final res = _cartUseCase.updateLineQuantity(
      cart: state.cart,
      index: index,
      newQty: newQty,
      allowNegativeStock: _allowNegativeStock,
    );
    if (res.errorMessage != null) return res.errorMessage;
    state = state.copyWith(cart: res.items);
    _clampOrderDiscount();
    return null;
  }

  String? changeLineUnit(int index, ProductUnit newUnit) {
    final res = _cartUseCase.changeLineUnit(
      cart: state.cart,
      index: index,
      newUnit: newUnit,
      priceTier: state.priceTier,
      allowNegativeStock: _allowNegativeStock,
    );
    if (res.errorMessage != null) return res.errorMessage;
    state = state.copyWith(cart: res.items);
    _clampOrderDiscount();
    return null;
  }

  void updateLineDiscount(
    int index,
    int discountValue, {
    DiscountMode mode = DiscountMode.amount,
    StaffMember? approvedBy,
  }) {
    if (discountValue > 0) {
      _assertDiscountPermission(approvedBy: approvedBy);
    }
    final updated = _cartUseCase.updateLineDiscount(
      state.cart,
      index,
      discountValue,
      mode: mode,
    );
    state = state.copyWith(cart: updated);
    _clampOrderDiscount();

    if (discountValue > 0 && index >= 0 && index < updated.length) {
      final line = updated[index];
      if (line.discountAmount > 0) {
        final modeLabel = mode == DiscountMode.percent
            ? ' (${line.discountValue}%)'
            : '';
        _recordDiscountAudit(
          amountMmk: line.discountAmount,
          details: '${line.product.name} ပစ္စည်းလျှော့ဈေး$modeLabel',
          approvedBy: approvedBy,
        );
      }
    }
  }

  void removeProduct(Product product) {
    final updated = state.cart
        .where((line) => line.product.id != product.id)
        .toList();
    if (updated.length == state.cart.length) return;
    state = state.copyWith(cart: updated);
    _clampOrderDiscount();
  }

  void removeLine(int index) {
    if (index < 0 || index >= state.cart.length) return;
    final updated = List<CartLine>.from(state.cart)..removeAt(index);
    state = state.copyWith(cart: updated);
    _clampOrderDiscount();
  }

  void setOrderDiscount(
    int discountValue, {
    DiscountMode mode = DiscountMode.amount,
    StaffMember? approvedBy,
  }) {
    if (discountValue > 0) {
      _assertDiscountPermission(approvedBy: approvedBy);
    }
    final safeValue = mode == DiscountMode.percent
        ? discountValue.clamp(0, 100)
        : discountValue.clamp(0, state.subtotal);
    final computed = DiscountMath.computeDiscountAmount(
      baseAmount: state.subtotal,
      mode: mode,
      value: safeValue,
    );
    state = state.copyWith(
      orderDiscountMode: safeValue <= 0 ? DiscountMode.amount : mode,
      orderDiscountValue: safeValue <= 0 ? 0 : safeValue,
      orderDiscount: computed,
    );

    if (computed > 0) {
      final modeLabel = mode == DiscountMode.percent ? ' ($safeValue%)' : '';
      _recordDiscountAudit(
        amountMmk: computed,
        details: 'ဘောင်ချာတစ်ခုလုံး လျှော့ဈေး$modeLabel',
        approvedBy: approvedBy,
      );
    }
  }

  void _assertDiscountPermission({StaffMember? approvedBy}) {
    final session = ref.read(authNotifierProvider).session;
    final hasRole = session?.role.canApproveDiscount ?? false;
    final hasApprover = approvedBy?.role.canApproveDiscount ?? false;
    if (!hasRole && !hasApprover) {
      throw const PosException(
        'လျှော့ဈေးပေးရန် Manager ခွင့်ပြုချက် (PIN) လိုအပ်ပါသည်။',
      );
    }
  }

  void _recordDiscountAudit({
    required int amountMmk,
    required String details,
    StaffMember? approvedBy,
  }) {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return;
    unawaited(
      ref
          .read(auditRepositoryProvider)
          .recordAuditLog(
            AuditLogEntry(
              id: UuidGenerator.v7(),
              action: AuditActionType.discountApplied,
              actorUserId: session.userId,
              actorName: session.fullName,
              actorRole: session.role,
              approvedByUserId: approvedBy?.userId ?? session.userId,
              approvedByName: approvedBy?.fullName ?? session.fullName,
              approvedByRole: approvedBy?.role ?? session.role,
              amountMmk: amountMmk,
              details: details,
              createdAt: DateTime.now(),
            ),
          ),
    );
  }

  void _clampOrderDiscount() {
    if (state.orderDiscountMode == DiscountMode.percent) {
      final recomputed = DiscountMath.computeDiscountAmount(
        baseAmount: state.subtotal,
        mode: DiscountMode.percent,
        value: state.orderDiscountValue,
      );
      if (recomputed != state.orderDiscount) {
        state = state.copyWith(orderDiscount: recomputed);
      }
      return;
    }
    if (state.orderDiscount > state.subtotal) {
      state = state.copyWith(
        orderDiscount: state.subtotal,
        orderDiscountValue: state.subtotal,
      );
    }
  }

  void setCustomerName(String name) {
    state = state.copyWith(selectedCustomer: null, customerName: name);
  }

  void clearCustomerIfDeleted(String customerId) {
    if (state.selectedCustomer?.id == customerId) {
      state = state.copyWith(selectedCustomer: null, customerName: '');
    }
  }

  Future<void> loadHeldBills() async {
    final catalog = ref.read(catalogNotifierProvider);
    final bills = await ref
        .read(posLocalDataSourceProvider)
        .getHeldBills(products: catalog.products, customers: catalog.customers);
    state = state.copyWith(heldBills: bills);
  }

  Future<HeldBill?> holdCurrentBill({String? label}) async {
    if (state.cart.isEmpty) return null;
    final session = ref.read(authNotifierProvider).session;
    final cleanLabel = label?.trim() ?? '';
    final fallbackCustomer = state.displayCustomerName.trim();
    final effectiveLabel = cleanLabel.isNotEmpty
        ? cleanLabel
        : (fallbackCustomer.isNotEmpty
              ? fallbackCustomer
              : 'ဆိုင်းဘောင်ချာ #${state.heldBills.length + 1}');

    final bill = HeldBill(
      id: UuidGenerator.v7(),
      label: effectiveLabel,
      items: List<CartLine>.from(state.cart),
      priceTier: state.priceTier,
      orderDiscountMode: state.orderDiscountMode,
      orderDiscountValue: state.orderDiscountValue,
      orderDiscount: state.orderDiscount,
      selectedCustomer: state.selectedCustomer,
      customerName: state.customerName,
      heldByName: session?.fullName ?? 'ဝန်ထမ်း',
      heldAt: DateTime.now(),
    );

    await ref.read(posLocalDataSourceProvider).upsertHeldBill(bill);
    state = state.copyWith(
      heldBills: [bill, ...state.heldBills],
      cart: const [],
      orderDiscountMode: DiscountMode.amount,
      orderDiscountValue: 0,
      orderDiscount: 0,
      selectedCustomer: null,
      customerName: '',
    );
    return bill;
  }

  Future<String?> resumeHeldBill(
    String heldBillId, {
    bool parkCurrentFirst = true,
  }) async {
    final targetIndex = state.heldBills.indexWhere((b) => b.id == heldBillId);
    if (targetIndex < 0) return 'ဆိုင်းထားသော ဘောင်ချာကို မတွေ့ပါ။';
    final bill = state.heldBills[targetIndex];

    if (state.cart.isNotEmpty && parkCurrentFirst) {
      await holdCurrentBill();
    }

    final liveProducts = ref.read(catalogNotifierProvider).products;
    final productById = {for (final p in liveProducts) p.id: p};
    final restoredLines = <CartLine>[];
    String? warningMessage;

    for (final line in bill.items) {
      final liveProduct = productById[line.product.id] ?? line.product;
      final unit = liveProduct.units.firstWhere(
        (u) => u.id == line.unit.id,
        orElse: () => liveProduct.defaultUnit,
      );
      var targetQty = line.qty;
      if (liveProduct.trackInventory && !_allowNegativeStock) {
        final alreadyReserved = _cartUseCase.reservedBaseQtyForProduct(
          restoredLines,
          liveProduct.id,
        );
        final availableBase = (liveProduct.stockOnHand - alreadyReserved).clamp(
          0.0,
          double.infinity,
        );
        final maxUnits = (availableBase / unit.conversionToBase)
            .floorToDouble();
        if (maxUnits <= 0) {
          warningMessage =
              '${liveProduct.name} လက်ကျန်ကုန်သွားသဖြင့် ဖယ်ရှားထားပါသည်။';
          continue;
        }
        if (targetQty > maxUnits) {
          targetQty = maxUnits;
          warningMessage =
              '${liveProduct.name} လက်ကျန် ${maxUnits.toInt()} ${unit.unitName} သာ ကျန်ရှိသဖြင့် ညှိပေးထားပါသည်။';
        }
      }
      final nextGross = CartLine(
        product: liveProduct,
        unit: unit,
        qty: targetQty,
        unitPrice: line.unitPrice,
      ).grossTotal;
      final nextDiscount = DiscountMath.computeDiscountAmount(
        baseAmount: nextGross,
        mode: line.discountMode,
        value: line.discountMode == DiscountMode.percent
            ? line.discountValue
            : line.discountAmount,
      );
      restoredLines.add(
        CartLine(
          product: liveProduct,
          unit: unit,
          qty: targetQty,
          unitPrice: line.unitPrice,
          discountMode: line.discountMode,
          discountValue: line.discountMode == DiscountMode.percent
              ? line.discountValue
              : nextDiscount,
          discountAmount: nextDiscount,
        ),
      );
    }

    await ref.read(posLocalDataSourceProvider).deleteHeldBill(heldBillId);
    final remainingHeld = state.heldBills
        .where((b) => b.id != heldBillId)
        .toList();
    final nextSubtotal = restoredLines.fold<int>(
      0,
      (sum, l) => sum + l.netTotal,
    );
    final nextOrderDiscount = DiscountMath.computeDiscountAmount(
      baseAmount: nextSubtotal,
      mode: bill.orderDiscountMode,
      value: bill.orderDiscountMode == DiscountMode.percent
          ? bill.orderDiscountValue
          : bill.orderDiscount,
    );

    state = state.copyWith(
      cart: restoredLines,
      priceTier: bill.priceTier,
      orderDiscountMode: bill.orderDiscountMode,
      orderDiscountValue: bill.orderDiscountMode == DiscountMode.percent
          ? bill.orderDiscountValue
          : nextOrderDiscount,
      orderDiscount: nextOrderDiscount,
      selectedCustomer: bill.selectedCustomer,
      customerName: bill.customerName,
      heldBills: remainingHeld,
    );
    return warningMessage;
  }

  Future<void> removeHeldBill(String heldBillId) async {
    await ref.read(posLocalDataSourceProvider).deleteHeldBill(heldBillId);
    state = state.copyWith(
      heldBills: state.heldBills.where((b) => b.id != heldBillId).toList(),
    );
  }

  void clearCart() {
    state = state.copyWith(
      cart: const [],
      orderDiscountMode: DiscountMode.amount,
      orderDiscountValue: 0,
      orderDiscount: 0,
      selectedCustomer: null,
      customerName: '',
    );
  }

  void reset() {
    state = CartState(heldBills: state.heldBills);
  }

  Future<SaleReceipt?> completeSale({
    required List<PaymentEntry> payments,
    Customer? overrideCustomer,
  }) async {
    final authState = ref.read(authNotifierProvider);
    final session = authState.session;
    if (session == null || state.cart.isEmpty) return null;
    if (!authState.canMakeSale) {
      state = state.copyWith(errorMessage: authState.accountStatusMessage);
      return null;
    }

    var hasOpenShift = ref.read(shiftNotifierProvider).hasOpenShift;
    if (!hasOpenShift) {
      await ref
          .read(shiftNotifierProvider.notifier)
          .refreshShiftState(session: session);
      hasOpenShift = ref.read(shiftNotifierProvider).hasOpenShift;
    }
    if (!hasOpenShift) {
      state = state.copyWith(
        errorMessage:
            'အရောင်းမပြုလုပ်မီ ဆိုင်း (Shift) ဖွင့်ထားရန် လိုအပ်ပါသည်။',
      );
      return null;
    }

    state = state.copyWith(isSubmittingSale: true, errorMessage: null);
    try {
      final priceLists = ref.read(catalogNotifierProvider).priceLists;
      final customer = overrideCustomer ?? state.selectedCustomer;
      final receipt = await ref
          .read(completeSaleUseCaseProvider)
          .execute(
            session: session,
            priceTier: state.priceTier,
            priceLists: priceLists,
            items: state.cart,
            orderDiscount: state.orderDiscount,
            taxMode: authState.taxMode,
            taxRatePercent: authState.taxRatePercent,
            payments: payments,
            customer: customer,
            customerName: state.customerName,
          );

      await Future.wait([
        ref
            .read(catalogNotifierProvider.notifier)
            .refreshCatalog(session: session),
        ref.read(salesNotifierProvider.notifier).handleSaleSubmitted(receipt),
        ref
            .read(shiftNotifierProvider.notifier)
            .refreshShiftState(session: session),
        ref
            .read(inventoryNotifierProvider.notifier)
            .refreshLowStockAlerts(session: session),
        ref
            .read(creditNotifierProvider.notifier)
            .refreshCreditState(session: session),
      ]);

      state = state.copyWith(
        cart: const [],
        orderDiscountMode: DiscountMode.amount,
        orderDiscountValue: 0,
        orderDiscount: 0,
        selectedCustomer: null,
        customerName: '',
        isSubmittingSale: false,
      );
      return receipt;
    } on PosException catch (e) {
      state = state.copyWith(isSubmittingSale: false, errorMessage: e.message);
      return null;
    } catch (_) {
      state = state.copyWith(
        isSubmittingSale: false,
        errorMessage: 'အရောင်းမှတ်တမ်းတင်၍ မရပါ။ ထပ်မံကြိုးစားကြည့်ပါ။',
      );
      return null;
    }
  }
}
