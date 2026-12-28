enum UserRole {
  owner('OWNER', 'ဆိုင်ပိုင်ရှင်'),
  branchManager('BRANCH_MANAGER', 'ဆိုင်မန်နေဂျာ'),
  cashier('CASHIER', 'ငွေကိုင်'),
  inventoryStaff('INVENTORY_STAFF', 'ကုန်ပစ္စည်းဝန်ထမ်း');

  const UserRole(this.apiValue, this.label);

  final String apiValue;
  final String label;

  bool get canManageCatalogAndStock =>
      this == owner || this == branchManager || this == inventoryStaff;

  bool get canSell => this == owner || this == branchManager || this == cashier;

  bool get canManageShiftAndCash => canSell;

  bool get isManagerOrOwner => this == owner || this == branchManager;

  bool get canApproveDiscount => isManagerOrOwner;

  bool get canVoidSale => isManagerOrOwner;

  bool get canRefundSale => isManagerOrOwner;

  bool get canViewCostAndProfit => isManagerOrOwner;

  bool get canEditCostPrice => isManagerOrOwner;

  bool get canManageSuppliersAndPurchases => canManageCatalogAndStock;

  bool get canRecordSupplierPayment => isManagerOrOwner;

  bool get canDeleteCustomer => this == owner;

  bool get canDeleteSupplier => this == owner;

  static UserRole fromApi(String raw) {
    return UserRole.values.firstWhere(
      (r) => r.apiValue == raw.toUpperCase(),
      orElse: () => UserRole.cashier,
    );
  }
}

enum PriceTier {
  retail('RETAIL', 'လက်လီ'),
  wholesale('WHOLESALE', 'လက်ကား');

  const PriceTier(this.apiValue, this.label);

  final String apiValue;
  final String label;
}

enum PaymentMethod {
  cash('CASH', 'ငွေသား'),
  mobileWallet('MOBILE_WALLET', 'မိုဘိုင်းပိုက်ဆံအိတ် (KBZ/Wave)'),
  card('CARD', 'ကတ်'),
  bankTransfer('BANK_TRANSFER', 'ဘဏ်လွှဲ'),
  credit('CREDIT', 'အကြွေး');

  const PaymentMethod(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PaymentMethod fromApi(String raw) {
    return PaymentMethod.values.firstWhere(
      (m) => m.apiValue == raw.toUpperCase(),
      orElse: () => PaymentMethod.cash,
    );
  }
}

enum StockAdjustmentType {
  purchaseReceive('PURCHASE_RECEIVE', 'ကုန်အဝင် (Receive)'),
  adjustment('ADJUSTMENT', 'လက်ကျန်ညှိနှိုင်းခြင်း'),
  damage('DAMAGE', 'ပျက်စီး (Damage)'),
  loss('LOSS', 'ပျောက်ဆုံး / သက်တမ်းကုန် (Loss)');

  const StockAdjustmentType(this.apiValue, this.label);

  final String apiValue;
  final String label;

  bool get isDeduction => this == damage || this == loss;

  static StockAdjustmentType fromApi(String raw) {
    return StockAdjustmentType.values.firstWhere(
      (t) => t.apiValue == raw.toUpperCase(),
      orElse: () => StockAdjustmentType.adjustment,
    );
  }
}

enum TaxMode {
  none('NONE', 'အခွန်မပါ'),
  exclusive('EXCLUSIVE', 'အခွန်ထပ်ပေါင်း'),
  inclusive('INCLUSIVE', 'အခွန်ပါဝင်ပြီး');

  const TaxMode(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static TaxMode fromApi(String raw) {
    return TaxMode.values.firstWhere(
      (m) => m.apiValue == raw.toUpperCase(),
      orElse: () => TaxMode.none,
    );
  }
}

enum SyncStatus {
  synced('SYNCED', 'Sync ပြီး'),
  pending('PENDING', 'Sync စောင့်ဆိုင်း'),
  needsAttention('NEEDS_ATTENTION', 'သတိပြုရန်');

  const SyncStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static SyncStatus fromApi(String raw) {
    return SyncStatus.values.firstWhere(
      (s) => s.apiValue == raw.toUpperCase(),
      orElse: () => SyncStatus.synced,
    );
  }
}

enum SyncHealthStatus {
  synced('SYNCED', 'Sync ပြီး'),
  syncing('SYNCING', 'Sync လုပ်နေသည်...'),
  waiting('WAITING', 'Sync စောင့်ဆိုင်း'),
  needsAttention('NEEDS_ATTENTION', 'သတိပြုရန်');

  const SyncHealthStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;
}

enum SaleStatus {
  completed('COMPLETED', 'ပြီးစီး'),
  voided('VOIDED', 'ပယ်ဖျက်ပြီး (Void)'),
  refunded('REFUNDED', 'ငွေပြန်အမ်းပြီး (Refund)');

  const SaleStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static SaleStatus fromApi(String raw) {
    return SaleStatus.values.firstWhere(
      (s) => s.apiValue == raw.toUpperCase(),
      orElse: () => SaleStatus.completed,
    );
  }
}

enum AuditActionType {
  staffPinSwitch('STAFF_PIN_SWITCH', 'PIN ဖြင့် ဝန်ထမ်းပြောင်းဝင်ခြင်း'),
  discountApplied('DISCOUNT_APPLIED', 'လျှော့ဈေးပေးခြင်း'),
  saleVoided('SALE_VOIDED', 'ဘောင်ချာပယ်ဖျက်ခြင်း (Void)'),
  saleRefunded('SALE_REFUNDED', 'ငွေပြန်အမ်းခြင်း (Refund)'),
  shiftOpened('SHIFT_OPENED', 'ဆိုင်ဖွင့်ခြင်း (Shift Open)'),
  shiftClosed('SHIFT_CLOSED', 'ဆိုင်ပိတ်စာရင်းချုပ် (Z-Report)'),
  cashIn('CASH_IN', 'အံဆွဲထဲ ငွေသွင်းခြင်း (Cash In)'),
  cashOut('CASH_OUT', 'အသေးသုံး ငွေထုတ်ခြင်း (Cash Out)'),
  stockAdjusted('STOCK_ADJUSTED', 'Stock ပြင်ဆင်/ပျက်စီးနှုတ်ခြင်း'),
  productUpdated('PRODUCT_UPDATED', 'ပစ္စည်းအချက်အလက် ပြင်ဆင်ခြင်း'),
  productArchived('PRODUCT_ARCHIVED', 'ပစ္စည်း Archive လုပ်ခြင်း'),
  productRestored('PRODUCT_RESTORED', 'ပစ္စည်း ပြန်ဖွင့်ခြင်း'),
  productDeleted('PRODUCT_DELETED', 'ပစ္စည်း အပြီးဖျက်ခြင်း'),
  creditRepayment('CREDIT_REPAYMENT', 'အကြွေးပြန်ဆပ်မှတ်တမ်း'),
  customerDeleted('CUSTOMER_DELETED', 'ဖောက်သည် အပြီးဖျက်ခြင်း'),
  costProfitUnlocked(
    'COST_PROFIT_UNLOCKED',
    'Manager PIN ဖြင့် အရင်း/အမြတ် ကြည့်ရှုခြင်း',
  ),
  purchaseOrderCreated('PURCHASE_ORDER_CREATED', 'အဝယ်အော်ဒါ (PO) ဖွင့်ခြင်း'),
  purchaseStockReceived(
    'PURCHASE_STOCK_RECEIVED',
    'PO ကုန်အဝင်လက်ခံ & COGS တွက်ခြင်း',
  ),
  supplierPayment('SUPPLIER_PAYMENT', 'Supplier ပေးရန်ကျန် (AP) ပေးချေခြင်း'),
  supplierDeleted('SUPPLIER_DELETED', 'Supplier အပြီးဖျက်ခြင်း'),
  barcodeLabelsPrinted(
    'BARCODE_LABELS_PRINTED',
    'Barcode စတစ်ကာ Print ထုတ်ခြင်း',
  );

  const AuditActionType(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static AuditActionType fromApi(String raw) {
    return AuditActionType.values.firstWhere(
      (a) => a.apiValue == raw.toUpperCase(),
      orElse: () => AuditActionType.discountApplied,
    );
  }
}

enum ShiftStatus {
  open('OPEN', 'ဖွင့်ထားသည်'),
  closed('CLOSED', 'ပိတ်ပြီး');

  const ShiftStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static ShiftStatus fromApi(String raw) {
    return ShiftStatus.values.firstWhere(
      (s) => s.apiValue == raw.toUpperCase(),
      orElse: () => ShiftStatus.open,
    );
  }
}

enum CashMovementType {
  cashIn('CASH_IN', 'ငွေသွင်း (Cash In)'),
  cashOut('CASH_OUT', 'ငွေထုတ် / အသေးသုံး (Cash Out)');

  const CashMovementType(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static CashMovementType fromApi(String raw) {
    return CashMovementType.values.firstWhere(
      (t) => t.apiValue == raw.toUpperCase(),
      orElse: () => CashMovementType.cashOut,
    );
  }
}

enum CreditTransactionType {
  creditSale('CREDIT_SALE', 'အကြွေးရောင်း'),
  repayment('REPAYMENT', 'အကြွေးပြန်ဆပ်'),
  voidReversal('VOID_REVERSAL', 'Void/Refund ပြန်လျှော့');

  const CreditTransactionType(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static CreditTransactionType fromApi(String raw) {
    return CreditTransactionType.values.firstWhere(
      (t) => t.apiValue == raw.toUpperCase(),
      orElse: () => CreditTransactionType.creditSale,
    );
  }
}

enum DiscountMode {
  amount('AMOUNT', 'ငွေပမာဏ (ကျပ်)'),
  percent('PERCENT', 'ရာခိုင်နှုန်း (%)');

  const DiscountMode(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static DiscountMode fromApi(String raw) {
    return DiscountMode.values.firstWhere(
      (m) => m.apiValue == raw.toUpperCase(),
      orElse: () => DiscountMode.amount,
    );
  }
}

enum PurchaseOrderStatus {
  ordered('ORDERED', 'အော်ဒါတင်ပြီး'),
  partiallyReceived('PARTIALLY_RECEIVED', 'တစ်စိတ်တစ်ပိုင်း လက်ခံပြီး'),
  received('RECEIVED', 'ပစ္စည်းစုံ လက်ခံပြီး'),
  cancelled('CANCELLED', 'ပယ်ဖျက်ပြီး');

  const PurchaseOrderStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PurchaseOrderStatus fromApi(String raw) {
    return PurchaseOrderStatus.values.firstWhere(
      (s) => s.apiValue == raw.toUpperCase(),
      orElse: () => PurchaseOrderStatus.ordered,
    );
  }
}

enum SupplierTransactionType {
  purchaseReceive('PURCHASE_RECEIVE', 'ကုန်ဝယ်အကြွေး (PO)'),
  payment('PAYMENT', 'Supplier ငွေပေးချေမှု'),
  adjustment('ADJUSTMENT', 'စာရင်းညှိနှိုင်းမှု');

  const SupplierTransactionType(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static SupplierTransactionType fromApi(String raw) {
    return SupplierTransactionType.values.firstWhere(
      (t) => t.apiValue == raw.toUpperCase(),
      orElse: () => SupplierTransactionType.purchaseReceive,
    );
  }
}

enum BarcodeSymbology {
  code128('CODE_128', 'Code 128'),
  ean13('EAN_13', 'EAN-13');

  const BarcodeSymbology(this.apiValue, this.label);

  final String apiValue;
  final String label;
}

/// Supported thermal barcode label sizes at 203 DPI (8 dots per mm).
enum LabelSize {
  mm30x20(30, 20, 240, 160, '30×20 mm'),
  mm40x30(40, 30, 320, 240, '40×30 mm'),
  mm50x30(50, 30, 400, 240, '50×30 mm'),
  mm58Roll(58, 30, 384, 240, '58mm Roll');

  const LabelSize(
    this.widthMm,
    this.heightMm,
    this.widthPx,
    this.heightPx,
    this.label,
  );

  final int widthMm;
  final int heightMm;
  final int widthPx;
  final int heightPx;
  final String label;
}

enum LabelPrinterLanguage {
  tspl('TSPL', 'TSPL (Label Printer)'),
  escPosRaster('ESC_POS', 'ESC/POS (58mm/80mm)');

  const LabelPrinterLanguage(this.apiValue, this.label);

  final String apiValue;
  final String label;
}

enum DeliveryStatus {
  pending('PENDING', 'ပြင်ဆင်ဆဲ'),
  ready('READY', 'ပို့ရန်အသင့်'),
  delivered('DELIVERED', 'ပို့ဆောင်ပြီး');

  const DeliveryStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static DeliveryStatus? tryFromApi(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final normalized = raw.trim().toUpperCase();
    for (final value in values) {
      if (value.apiValue == normalized) return value;
    }
    return null;
  }
}
