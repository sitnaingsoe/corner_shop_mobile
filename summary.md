# Corner Shop POS Mobile — Project အကျဉ်းချုပ်

## ပရောဂျက်အကြောင်း

ဤ repository သည် တစ်ဆိုင်တစ်ကောင်တာအတွက် Clean Architecture (Presentation, Domain, Data) ဖြင့် တည်ဆောက်ထားသော Flutter & Dart ဆိုင်အရောင်းစနစ် (POS) mobile app ဖြစ်သည်။ ဖုန်းနှင့် tablet နှစ်မျိုးလုံးအတွက် UI ကို ချိန်ညှိထားပြီး ငွေကြေးအဖြစ် MMK (ကျပ်) ကို သုံးကာ UI အများစုကို မြန်မာဘာသာဖြင့် ဖော်ပြထားသည်။ ကုဒ်အားလုံးသည် `lib/` အောက်တွင် ရှိပြီး စုစုပေါင်း လိုင်းရေ ၂၉,၀၀၀ ခန့် ရှိသည်။

## နည်းပညာများ (pubspec.yaml)

- Flutter / Dart SDK ^3.14.2, UI package `material_ui`
- State management: `flutter_riverpod` ^2.6.1
- Local database: `drift` (SQLite) + `sqlite3_flutter_libs`, `path_provider`, `path`
- Remote API: `dio` ^5.7.0
- Barcode စကင်န်: `mobile_scanner` ^6.0.2 (ကင်မရာ) + HID/keyboard listener (စကင်နာ/ကီးဘုတ်)
- Session သိမ်းဆည်းမှု: `shared_preferences`
- တက်စ်: `flutter_test`, `flutter_lints`

## ဗိသုကာဖွဲ့စည်းပုံ

### 1. Domain Layer (`lib/domain/`) — Pure Dart Business Logic
Flutter, Riverpod, Database နှင့် HTTP library များ လုံးဝမပါသော Business Logic အပိုင်း။

- **Entities (`lib/domain/entities/`)**
  - `shop_entities.dart` — `ShopInfo`, `CounterInfo`, `UserSession`, `StaffMember`, `PriceListInfo`, `Category`, `Customer`
  - `product_entities.dart` — `Product`, `ProductUnit`, `ProductVariantInfo` (အရောင်/အရွယ်/အရသာ variant)
  - `cart_entities.dart` — `CartLine`, `SaleTotals`, `TaxBreakdown`, `HeldBill`
  - `sale_entities.dart` — `SaleReceipt`, `ReceiptLine`, `PaymentEntry`
  - `inventory_entities.dart` — `InventoryItem`, `StockMovement`, `DailySalesSummary`
  - `shift_entities.dart` — `ShiftRecord`, `CashDrawerMovement`, `ShiftReportSummary` (X-Report/Z-Report)
  - `credit_entities.dart` — `CreditLedgerEntry`
  - `purchase_entities.dart` — `Supplier`, `PurchaseOrder`, `PurchaseOrderItem`, `SupplierLedgerEntry`, `CostUpdateSummary`
  - `audit_entities.dart` — `AuditLogEntry`
  - `barcode_label_entities.dart` — `BarcodeLabelItem`, `BarcodeLabelPrintConfig`
  - `printer_entities.dart` — `PrinterDevice`, `ReceiptPaperSize`
  - `pos_enums.dart` — `UserRole`, `PriceTier`, `PaymentMethod`, `StockAdjustmentType`, `TaxMode`, `SyncStatus`, `SyncHealthStatus`, `SaleStatus`, `AuditActionType`, `ShiftStatus`, `CashMovementType`, `CreditTransactionType`, `DiscountMode`, `PurchaseOrderStatus`, `SupplierTransactionType`, `BarcodeSymbology`, `LabelSize`, `LabelPrinterLanguage`

- **UseCases (`lib/domain/usecases/`)**
  - `CalculateTaxUseCase` — အခွန်မပါ/ထပ်ပေါင်း/ပါဝင်ပြီး တွက်ချက်မှု
  - `CalculateWeightedAverageCostUseCase` — PO ကုန်အဝင်တွင် ပျမ်းမျှကုန်ကျစရိတ် (Weighted Average Cost) တွက်ချက်မှု
  - `ManageCartUseCase` — စတင်း၊ ယူနစ်ပြောင်း၊ လျှော့ဈေး၊ အခွန် စသည့် တွက်ချက်မှုများ
  - `CompleteSaleUseCase` — အရောင်းပြီးစီးမှု၊ UUID v7 idempotency key ဖန်တီးခြင်း
  - `CreateProductUseCase` — SKU မထည့်ပါက `ITEM-001` ကဲ့သို့ auto-generate
  - `AdjustInventoryUseCase`, `LoginUseCase`, `PrintReceiptUseCase`

- **Repositories (interface) (`lib/domain/repositories/`)** — `Auth`, `Catalog`, `Sales`, `Inventory`, `Printer`, `Audit`, `Shift`, `Credit`, `Purchase` repository interface ၉ ခု

- **Errors** — `PosException` (`pos_failure.dart`), error code များ (ဥပမာ `DUPLICATE_SALE`)

- **Utils** — `UuidGenerator` (UUID v7), `BarcodeGenerator`

### 2. Data Layer (`lib/data/`) — Drift SQLite, Dio API & Hardware

- **Local (`lib/data/local/`)**
  - `app_database.dart` — Drift SQLite (`corner_shop_pos.sqlite`), `AppDatabase.persistent()` / `.inMemory()`, foreign keys + synchronous FULL, schema auto-migration
  - ဇယားများ — `categories`, `price_lists`, `customers`, `products`, `sales`, `stock_movements`, `audit_logs`, `held_bills`, `shifts`, `cash_drawer_movements`, `credit_ledger`, `suppliers`, `purchase_orders`, `supplier_ledger`
  - `pos_local_datasource.dart` (လိုင်းရေ ၃,၆၀၀ ကျော်) — ဒေသတွင်း သိမ်းဆည်း/ဖတ်ယူမှုအားလုံး၊ ACID transaction (မအောင်မြင်ပါက အရောင်းနှင့် stock ပြန်လည်ပျက်ပြယ်)
  - `demo_seed_data.dart` — Demo ဆိုင် (`Corner Shop နမူနာဆိုင်`, ကောင်တာ `MAIN`), ဝန်ထမ်း ၄ ဦး (cashier/manager/owner/stock + PIN), ဈေးနှုန်းစာရင်း (Retail/Wholesale), Category ၅ ခု, Customer ၂ ဦး, Supplier ၃ ခု, ပစ္စည်း ၁၆ မျိုး (variant ပါဝင်)
  - `session_preferences.dart` — `SharedPreferences` ဖြင့် session, server URL, demo/live mode သိမ်းမှု

- **Remote (`lib/data/remote/`)**
  - `dio_pos_api_client.dart` — `/api/v1/...` REST API (login, products, sales, sync စသည်), `Idempotency-Key` header ပို့ခြင်း

- **Hardware (`lib/data/hardware/`)**
  - `printer_driver.dart` — `MethodChannelPrinterDriver` (Bluetooth / USB), native side ကို `scan`, `connect`, `disconnect`, `writeBytes`, `writeImage` ဖြင့် ခေါ်သည်
  - `esc_pos_receipt_builder.dart` — 58mm/80mm ESC/POS ပြေစာ byte generator
  - `tspl_label_builder.dart` — TSPL barcode label byte generator

- **Repositories (implementation) (`lib/data/repositories/`)** — `Auth`, `Catalog`, `Sales`, `Inventory`, `Printer`, `Audit`, `Shift`, `Credit`, `Purchase` repository ၉ ခု
  - Auth/Catalog/Sales/Inventory/Printer တို့သည် Demo (offline) နှင့် Live server (Dio) နှစ်မျိုးလုံး လုပ်ဆောင်သည်
  - Audit/Shift/Credit/Purchase တို့သည် ဒေသတွင်း SQLite ဖြင့် လုပ်ဆောင်သည်

### 3. Presentation Layer (`lib/presentation/`) — Riverpod + UI

- **Providers (`lib/presentation/providers/`)**
  - `di_providers.dart` — repository, datasource, usecase အားလုံးကို ချိတ်ဆက်ပေးသော DI; `connectivityProbeProvider`, `autoSyncIntervalProvider` (၁၅ စက္ကန့် auto sync)
  - Notifier များ — `authNotifierProvider`, `cartNotifierProvider` (+ `cartTotalsProvider`), `catalogNotifierProvider`, `inventoryNotifierProvider`, `salesNotifierProvider`, `printerNotifierProvider`, `shiftNotifierProvider`, `creditNotifierProvider`, `purchaseNotifierProvider`
  - `pos_providers.dart` — provider အားလုံးကို ပြန်ထုတ်ပေးသည်

- **Screens (`lib/presentation/screens/`)**
  - `login_screen.dart` — အီးမေးလ်/စကားဝှက် ဝင်ရောက်ခြင်း၊ Demo Cashier/Owner ခလုတ်များ၊ Server (Demo/Live) ရွေးချယ်မှု
  - `pos_screen.dart` — Tab ၄ ခု: POS အရောင်း, ပြေစာမှတ်တမ်း, Stock / ပစ္စည်း, အစီရင်ခံစာ။ Shift မဖွင့်ရသေးပါက ဖွင့်ရန် တောင်းဆိုသည်။ ဖုန်းတွင် bottom cart bar, tablet တွင် side cart panel
  - `sales_history_screen.dart` — အရောင်းပြေစာ မှတ်တမ်းနှင့် ပြေစာကြည့်ရှုခြင်း
  - `inventory_screen.dart` — ပစ္စည်းစာရင်း၊ Stock ညှိနှိုင်းခြင်း၊ ပစ္စည်းအသစ်ထည့်ခြင်း
  - `reports_screen.dart` — နေ့စဉ်အရောင်းအစီရင်ခံစာ၊ အမြတ်အစွန်း၊ လက်ကျန်နည်းပစ္စည်း

- **Widgets (`lib/presentation/widgets/`)** — `cart_panel.dart`, `checkout_dialog.dart` (ငွေသား/ပိုက်ဆံအိတ်/ကတ်/ဘဏ်လွှဲ/အကြွေး + ခွဲပေးချေမှု), `receipt_dialog.dart`, `printable_receipt_widget.dart`, `printer_settings_dialog.dart`, `camera_scanner_sheet.dart`, `hid_barcode_listener.dart`, `variant_picker_dialog.dart`, `pin_dialogs.dart` (Manager PIN တောင်းခံခြင်း/ဝန်ထမ်းပြောင်းဝင်ခြင်း), `shift_dialogs.dart` (Shift ဖွင့်/ပိတ်, Cash In/Out, Z-Report), `credit_ledger_dialog.dart`, `purchase_management_view.dart`, `barcode_graphic_widget.dart`, `printable_barcode_label_widget.dart`, `barcode_label_print_dialog.dart`, `low_stock_alert_dialog.dart`, `sync_status_dialog.dart`

- **Theme & Utils** — `theme/pos_theme.dart`, `utils/formatters.dart` (`ကျပ်`/ရက်စွဲ helper), `printing/receipt_widget_capture.dart` (ပြေစာ/စတစ်ကာကို image အဖြစ် capture)

## အဓိက လုပ်ဆောင်ချက်များ

### အရောင်းနှင့် ငွေရှင်းခြင်း
- ကုန်ပစ္စည်းရှာဖွေခြင်း၊ ဘားကုဒ်/SKU စကင်န် (ကင်မရာ + စကင်နာ/ကီးဘုတ် HID)၊ လက်လီ/လက်ကားဈေး၊ ယူနစ်ပြောင်းခြင်း (ဥပမာ ဘူး → တွဲ(၆) → ဖာ(၂၄))
- Variant ရှိသောပစ္စည်း (အရောင်/အရွယ်/အရသာ) ရွေးချယ်ခြင်း
- လျှော့ဈေး (ငွေပမာဏ/ရာခိုင်နှုန်း) — Manager/Owner PIN ဖြင့် အတည်ပြုရသည်၊ audit log မှတ်သည်
- အခွန် (မပါ/ထပ်ပေါင်း/ပါဝင်ပြီး) တွက်ချက်မှု
- ငွေသား၊ မိုဘိုင်းပိုက်ဆံအိတ် (KBZ/Wave), ကတ်၊ ဘဏ်လွှဲ၊ အကြွေး နှင့် ခွဲပေးချေမှု
- ဘေလ်ခေတ္တသိမ်းခြင်း (Held Bills)
- Sale Void နှင့် Refund (Manager/Owner PIN လိုအပ်)
- UUID v7 idempotency key — ထပ်နှစ်ခါ မှတ်တမ်းတင်ခြင်းကို ဒေသတွင်းနှင့် server နှစ်ဖက်လုံး တားဆီးသည်

### Offline-first နှင့် Sync
- Demo (Offline) နှင့် Live Server နှစ်မျိုးလုံး ပံ့ပိုးမှု
- ဒေသတွင်း Drift (SQLite) တွင် အရောင်းများ သိမ်းဆည်းပြီး Pending Sale Sync လုပ်ခြင်း (auto sync ၁၅ စက္ကန့်တစ်ခါ၊ Sync Status dialog မှ လက်ဖြင့်လည်း လုပ်နိုင်)
- `DUPLICATE_SALE` (409) ပြန်ရလျှင် ပြီးသားပြေစာအဖြစ် ပြန်လည်သတ်မှတ်ခြင်း
- POS sale တစ်ခုလုံး ACID transaction ဖြင့် မအောင်မြင်ပါက stock နှင့် မှတ်တမ်း လုံးဝ မပြောင်းလဲ

### အခန်းကဏ္ဍနှင့် စစ်ဆေးမှု (Roles)
- Owner (`ဆိုင်ပိုင်ရှင်`), Branch Manager (`ဆိုင်မန်နေဂျာ`), Cashier (`ငွေကိုင်`), Inventory Staff (`ကုန်ပစ္စည်းဝန်ထမ်း`)
- Cashier သည် stock မညှိနှိုင်းနိုင်၊ လျှော့ဈေး/Void/Refund အတွက် Manager PIN လိုအပ်
- အရင်း/အမြတ် ကြည့်ရှုခြင်းကို Manager PIN ဖြင့် ဖွင့်ရသည်
- ဝန်ထမ်းများသည် PIN ဖြင့် လက်ရှိစက်ပေါ်တွင် ပြောင်းဝင်နိုင်သည် (audit log မှတ်သည်)

### Shift နှင့် ငွေအံဆွဲ
- Shift ဖွင့် (ငွေစဖွင့်ပမာဏ) နှင့် မဖွင့်ဘဲ အရောင်းမရ
- Cash In / Cash Out (အသေးသုံး) မှတ်တမ်း
- X-Report (လက်ရှိ) နှင့် Z-Report (ပိတ်ချိန်) — ငွေသား/ပိုက်ဆံအိတ်/ကတ်/ဘဏ်လွှဲ/အကြွေး ခွဲပြခြင်း၊ လက်ရှိငွေနှင့် တွက်ချက်ငွေ ကွာခြားမှု (ပို/လို/ကိုက်)

### Stock, ပစ္စည်းနှင့် အစီရင်ခံစာ
- Stock ညှိနှိုင်းခြင်း (ကုန်အဝင်/ညှိနှိုင်း/ပျက်စီး/ပျောက်ဆုံး) နှင့် Stock Movement မှတ်တမ်း
- ပစ္စည်းအသစ်ထည့်ခြင်း — SKU မထည့်ပါက `ITEM-001` ကဲ့သို့ အလိုအလျောက်ဖန်တီးသည်
- လက်ကျန်နည်းသတိပေးချက် (Low Stock Alert)
- နေ့စဉ်အရောင်းအစီရင်ခံစာ၊ အရင်း/အမြတ် တွက်ချက်မှု

### အကြွေးစာရင်း (Credit / Debt)
- ဖောက်သည်အကြွေးဖြင့် ရောင်းချခြင်း၊ အကြွေးပြန်ဆပ်ခြင်း၊ Void/Refund ပြန်လျှော့ခြင်း
- Customer ledger နှင့် credit limit

### အဝယ်အော်ဒါနှင့် Supplier (Purchase / AP)
- Supplier စာရင်း၊ Purchase Order (PO) ဖွင့်ခြင်း
- PO ကုန်အဝင်လက်ခံခြင်း (အစိတ်အပိုင်း/အပြည့်) — Weighted Average Cost ဖြင့် ကုန်ကျစရိတ် အလိုအလျောက်ပြင်ဆင်သည်
- Supplier ပေးရန်ကျန် (AP) နှင့် ငွေပေးချေမှု မှတ်တမ်း

### ပရင်တာနှင့် Barcode စတစ်ကာ
- Bluetooth/USB Thermal Printer ချိတ်ဆက်ခြင်း
- ပြေစာ Print — ESC/POS (58mm/80mm) နှင့် widget ကို image ပြောင်း print နည်းလမ်းနှစ်မျိုး
- Barcode စတစ်ကာ Print — TSPL သို့မဟုတ် ESC/POS, Code 128 / EAN-13, အရွယ်အစား 30×20 / 40×30 / 50×30 / 58mm Roll, လက်လီ/လက်ကားဈေး ပြသနိုင်သည်

## နောက်တစ်ဆင့် — ဆိုင်ခွဲတိုးချဲ့မှု (MVP နောက်ပိုင်း)

- MVP တွင် ဆိုင်ခွဲတစ်ခုစီအတွက် စက်တစ်လုံးစီ သီးခြားသုံးမည်။
- ဆိုင်ခွဲတစ်ခုစီ၏ ဒေတာကို local-first (local SQLite) ဖြင့် စီမံသည်။
- Owner က ဆိုင်ခွဲအားလုံး၏ report ကို တစ်နေရာတည်းမှ ကြည့်လိုပါက server sync ကို နောက်အဆင့်တွင် ထည့်ရမည်။

## စမ်းသပ်မှုများ (`test/widget_test.dart`)

- Tax တွက်ချက်မှု (none/exclusive/inclusive)
- ESC/POS byte stream
- Dio API + cash change ညှိနှိုင်းမှု
- Riverpod providers (login, barcode, checkout, auto-SKU, reports, role ကန့်သတ်ချက်)
- Tablet split-view နှင့် Phone layout widget tests
- ACID rollback, UUID v7 idempotency (local + server 409)
- 58mm/80mm ပြေစာ PNG capture နှင့် print

## စတင်အသုံးပြုရန်နှင့် စမ်းသပ်ရန်

```sh
flutter pub get
flutter test
flutter run
```

Demo အကောင့်များ (login screen မှ Demo ခလုတ်ဖြင့်လည်း ဝင်နိုင်သည်) —
- Cashier: `cashier@cornershop.local` / `Cashier@12345` (PIN 1111)
- Manager: `manager@cornershop.local` / PIN 2222
- Owner: `owner@cornershop.local` / `Owner@12345` (PIN 9999)
- Inventory Staff: `stock@cornershop.local` / PIN 3333

## မှတ်ချက်

- `android/app/src/main/kotlin/.../MainActivity.kt` နှင့် platform channel မှတစ်ဆင့် printer native ကုဒ်ကို ခေါ်သည်။ ပရင်တာ အမှန်တကယ်အလုပ်လုပ်မှုကို စက်ပစ္စည်းနှင့် native implementation ပေါ်တွင် မူတည်သည်။
- State management ကို `flutter_riverpod` (`NotifierProvider`) ဖြင့် ရိုးရှင်းစွာ ရေးထားသည်။
