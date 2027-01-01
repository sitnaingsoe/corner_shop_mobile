import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:corner_shop_mobile/data/hardware/esc_pos_receipt_builder.dart';
import 'package:corner_shop_mobile/data/hardware/printer_driver.dart';
import 'package:corner_shop_mobile/data/hardware/tspl_label_builder.dart';
import 'package:corner_shop_mobile/data/local/app_database.dart';
import 'package:corner_shop_mobile/data/local/auth_local_store.dart';
import 'package:corner_shop_mobile/data/local/backup_cipher.dart';
import 'support/test_support.dart';
import 'package:corner_shop_mobile/data/local/pos_local_datasource.dart';
import 'package:corner_shop_mobile/data/local/session_preferences.dart';
import 'package:corner_shop_mobile/data/remote/dio_auth_api_client.dart';
import 'package:corner_shop_mobile/data/remote/dio_platform_account_api_client.dart';
import 'package:corner_shop_mobile/data/remote/dio_pos_api_client.dart';
import 'package:corner_shop_mobile/data/repositories/auth_repository_impl.dart';
import 'package:corner_shop_mobile/data/repositories/sales_repository_impl.dart';
import 'package:corner_shop_mobile/domain/entities/barcode_label_entities.dart';
import 'package:corner_shop_mobile/domain/entities/cart_entities.dart';
import 'package:corner_shop_mobile/domain/entities/pos_enums.dart';
import 'package:corner_shop_mobile/domain/entities/printer_entities.dart';
import 'package:corner_shop_mobile/domain/entities/product_entities.dart';
import 'package:corner_shop_mobile/domain/entities/purchase_entities.dart';
import 'package:corner_shop_mobile/domain/entities/sale_entities.dart';
import 'package:corner_shop_mobile/domain/entities/shop_entities.dart';
import 'package:corner_shop_mobile/domain/errors/pos_failure.dart';
import 'package:corner_shop_mobile/domain/usecases/calculate_tax_usecase.dart';
import 'package:corner_shop_mobile/domain/usecases/calculate_weighted_average_cost_usecase.dart';
import 'package:corner_shop_mobile/domain/usecases/complete_sale_usecase.dart';
import 'package:corner_shop_mobile/domain/utils/barcode_generator.dart';
import 'package:corner_shop_mobile/domain/utils/uuid_generator.dart';
import 'package:corner_shop_mobile/main.dart';
import 'package:corner_shop_mobile/presentation/printing/receipt_widget_capture.dart';
import 'package:corner_shop_mobile/presentation/providers/pos_providers.dart';
import 'package:corner_shop_mobile/presentation/widgets/hid_barcode_listener.dart';

class _FakeDioAdapter implements HttpClientAdapter {
  _FakeDioAdapter(this._handler);

  final Future<ResponseBody> Function(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
  )
  _handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return _handler(options, requestStream);
  }
}

ResponseBody _jsonResponse(Map<String, dynamic> data, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(data),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  test(
    'Domain CalculateTaxUseCase calculates none, exclusive, and inclusive tax',
    () {
      const useCase = CalculateTaxUseCase();
      const product = Product(
        id: 'p-1',
        sku: 'BEV-001',
        name: 'Coca-Cola',
        categoryId: null,
        baseUnitName: 'Can',
        barcodes: ['1001'],
        stockOnHand: 50,
        units: [
          ProductUnit(
            id: 'u-1',
            unitName: 'Can',
            conversionToBase: 1,
            isBase: true,
            retailPrice: 1000,
            wholesalePrice: 900,
          ),
        ],
      );
      final cart = [
        CartLine(
          product: product,
          unit: product.defaultUnit,
          qty: 2,
          unitPrice: 1000,
        ),
      ];

      final none = useCase.execute(
        items: cart,
        orderDiscount: 0,
        taxMode: TaxMode.none,
        taxRatePercent: 5,
      );
      expect(none.tax.taxAmount, 0);
      expect(none.grandTotal, 2000);

      final exclusive = useCase.execute(
        items: cart,
        orderDiscount: 0,
        taxMode: TaxMode.exclusive,
        taxRatePercent: 5,
      );
      expect(exclusive.tax.taxAmount, 100);
      expect(exclusive.grandTotal, 2100);

      final inclusive = useCase.execute(
        items: [
          CartLine(
            product: product,
            unit: product.defaultUnit,
            qty: 1,
            unitPrice: 1050,
          ),
        ],
        orderDiscount: 0,
        taxMode: TaxMode.inclusive,
        taxRatePercent: 5,
      );
      expect(inclusive.tax.taxableAmount, 1000);
      expect(inclusive.tax.taxAmount, 50);
      expect(inclusive.grandTotal, 1050);
    },
  );

  test(
    'Data EscPosReceiptBuilder builds valid thermal ESC/POS byte stream',
    () {
      const builder = EscPosReceiptBuilder();
      final bytes = builder.buildReceipt(
        SaleReceipt(
          id: 's-1',
          invoiceNumber: 'INV-MAIN-1001',
          createdAt: DateTime(2026, 12, 15, 10, 30),
          shopName: 'Corner Shop',
          counterName: 'Counter 1',
          counterCode: 'MAIN',
          cashierName: 'Cashier',
          priceTier: PriceTier.retail,
          items: const [
            ReceiptLine(
              productId: 'p-1',
              productName: 'Water 1L',
              unitName: 'Bottle',
              qty: 2,
              unitPrice: 700,
              discountAmount: 0,
              lineTotal: 1400,
            ),
          ],
          subtotal: 1400,
          itemDiscountsTotal: 0,
          orderDiscount: 0,
          taxAmount: 0,
          totalAmount: 1400,
          payments: const [
            PaymentEntry(method: PaymentMethod.cash, amount: 2000),
          ],
          paidAmount: 2000,
          changeAmount: 600,
        ),
      );
      expect(bytes.take(2), [0x1B, 0x40]); // ESC @ init
      expect(bytes.skip(bytes.length - 3), [0x1D, 0x56, 0x00]); // GS V cut
      expect(
        utf8.decode(bytes, allowMalformed: true),
        contains('INV-MAIN-1001'),
      );
    },
  );

  test(
    'Live mode PIN login and manager PIN use server staff (demo PINs disabled)',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3000'));
      dio.httpClientAdapter = _FakeDioAdapter((options, stream) async {
        if (options.path == '/api/v1/auth/pin-login') {
          final body = options.data as Map<String, dynamic>;
          if (body['pin'] == '4321') {
            return _jsonResponse({
              'ok': true,
              'data': {
                'token': 'jwt-staff',
                'user': {
                  'id': 'u-real-staff',
                  'email': 'real@shop.example',
                  'fullName': 'Real Staff',
                },
                'memberships': [
                  {
                    'tenantId': 't-1',
                    'tenantName': 'Real Shop',
                    'tenantSlug': 'real-shop',
                    'currencyCode': 'MMK',
                    'role': 'CASHIER',
                    'branches': [
                      {'id': 'b-1', 'code': 'MAIN', 'name': 'Main Counter'},
                    ],
                  },
                ],
              },
            });
          }
          return _jsonResponse({
            'ok': false,
            'error': {'code': 'UNAUTHORIZED', 'message': 'Invalid PIN'},
          }, statusCode: 401);
        }
        if (options.path == '/api/v1/auth/verify-manager-pin') {
          final body = options.data as Map<String, dynamic>;
          if (body['pin'] == '9876') {
            return _jsonResponse({
              'ok': true,
              'data': {
                'staff': {
                  'id': 'u-real-manager',
                  'email': 'manager@shop.example',
                  'fullName': 'Real Manager',
                  'role': 'BRANCH_MANAGER',
                },
              },
            });
          }
          return _jsonResponse({
            'ok': false,
            'error': {'code': 'UNAUTHORIZED', 'message': 'Invalid PIN'},
          }, statusCode: 401);
        }
        return _jsonResponse({
          'ok': false,
          'error': {'code': 'NOT_FOUND', 'message': 'Not found'},
        }, statusCode: 404);
      });

      final prefs = SessionPreferences(enabled: false);
      await prefs.saveModeAndUrl(
        useLiveServer: true,
        baseUrl: 'http://localhost:3000',
      );
      final authStore = AuthLocalStore(enabled: false);
      final repo = AuthRepositoryImpl(
        preferences: prefs,
        authStore: authStore,
        apiClient: DioAuthApiClient(baseUrl: 'http://localhost:3000', dio: dio),
      );

      // Real server PIN works.
      final staffSession = await repo.loginWithPin(pin: '4321');
      expect(staffSession.fullName, 'Real Staff');
      expect(staffSession.email, 'real@shop.example');

      // Demo PINs (1111/2222/9999/3333) are rejected in live mode.
      await expectLater(
        () => repo.loginWithPin(pin: '1111'),
        throwsA(isA<PosException>()),
      );

      final manager = await repo.verifyManagerPin(pin: '9876');
      expect(manager.fullName, 'Real Manager');
      expect(manager.role, UserRole.branchManager);
      await expectLater(
        () => repo.verifyManagerPin(pin: '2222'),
        throwsA(isA<PosException>()),
      );
    },
  );

  test(
    'Encrypted backup cipher round trip and wrong password rejection',
    () async {
      const payload = '{"format":"corner-shop-backup","sales":[1,2,3]}';
      final encrypted = BackupCipher.encrypt(payload, 'secret-123');
      expect(encrypted, startsWith('CSBAK1.'));
      expect(encrypted.contains(payload), isFalse);
      expect(BackupCipher.decrypt(encrypted, 'secret-123'), payload);
      expect(
        () => BackupCipher.decrypt(encrypted, 'wrong-pass'),
        throwsA(isA<PosException>()),
      );
      expect(
        () => BackupCipher.decrypt(
          '${encrypted.substring(0, encrypted.length - 4)}AAAA',
          'secret-123',
        ),
        throwsA(isA<PosException>()),
      );
    },
  );

  test(
    'Data DioPosApiClient + CompleteSaleUseCase reconcile cash change',
    () async {
      Map<String, dynamic>? capturedSaleBody;
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3000'));
      dio.httpClientAdapter = _FakeDioAdapter((options, stream) async {
        if (options.path == '/api/v1/auth/login') {
          return _jsonResponse({
            'ok': true,
            'data': {
              'token': 'jwt-123',
              'user': {
                'id': 'u-1',
                'email': 'cashier@cornershop.local',
                'fullName': 'Main Cashier',
              },
              'memberships': [
                {
                  'tenantId': 't-1',
                  'tenantName': 'Corner Shop',
                  'tenantSlug': 'corner-shop',
                  'currencyCode': 'MMK',
                  'role': 'CASHIER',
                  'branches': [
                    {
                      'id': 'b-1',
                      'code': 'MAIN',
                      'name': 'Main Counter',
                      'allowNegativeStock': false,
                    },
                  ],
                },
              ],
            },
          });
        }
        if (options.path == '/api/v1/products') {
          return _jsonResponse({
            'ok': true,
            'data': {
              'products': [
                {
                  'id': 'p-1',
                  'sku': 'BEV-001',
                  'name': 'Coca-Cola 330ml',
                  'categoryId': 'c-1',
                  'categoryName': 'Beverages',
                  'baseUnitName': 'Can',
                  'trackInventory': true,
                  'stockOnHand': '50.0000',
                  'barcodes': [
                    {'id': 'bc-1', 'barcode': '1001', 'isPrimary': true},
                  ],
                  'units': [
                    {
                      'id': 'pu-1',
                      'unitName': 'Can',
                      'conversionToBase': '1.000000',
                      'isBase': true,
                      'prices': [
                        {
                          'id': 'pp-1',
                          'priceListId': 'pl-1',
                          'priceType': 'RETAIL',
                          'price': '1200.00',
                        },
                      ],
                    },
                  ],
                },
              ],
            },
          });
        }
        if (options.path == '/api/v1/sales' && options.method == 'POST') {
          capturedSaleBody = options.data as Map<String, dynamic>;
          return _jsonResponse({
            'ok': true,
            'data': {
              'sale': {
                'id': 's-1',
                'invoiceNumber': 'INV-MAIN-20261215-1',
                'subtotalAmount': '2400.00',
                'discountAmount': '0.00',
                'totalAmount': '2400.00',
                'paidAmount': '2400.00',
                'creditAmount': '0.00',
                'soldAt': '2026-12-15T06:00:00.000Z',
                'branch': {'id': 'b-1', 'code': 'MAIN', 'name': 'Main Counter'},
                'cashierName': 'Main Cashier',
                'priceList': {
                  'id': 'pl-1',
                  'name': 'Default Retail',
                  'priceType': 'RETAIL',
                },
                'items': [
                  {
                    'id': 'si-1',
                    'productId': 'p-1',
                    'productUnitId': 'pu-1',
                    'productName': 'Coca-Cola 330ml',
                    'unitName': 'Can',
                    'qty': '2',
                    'unitPrice': '1200.00',
                    'discountAmount': '0.00',
                    'lineTotal': '2400.00',
                  },
                ],
                'payments': [
                  {
                    'id': 'pay-1',
                    'method': 'CASH',
                    'amount': '2400.00',
                    'referenceNo': null,
                  },
                ],
              },
            },
          }, statusCode: 201);
        }
        return _jsonResponse({
          'ok': false,
          'error': {'code': 'NOT_FOUND', 'message': 'Not found'},
        }, statusCode: 404);
      });

      final authApi = DioAuthApiClient(
        baseUrl: 'http://localhost:3000',
        dio: dio,
      );
      final session = await authApi.login(
        email: 'cashier@cornershop.local',
        password: 'Cashier@12345',
      );
      final api = DioPosApiClient(baseUrl: 'http://localhost:3000', dio: dio);
      expect(session.token, 'jwt-123');
      expect(session.counter.code, 'MAIN');

      final products = await api.fetchProducts(
        token: session.token,
        tenantId: session.shop.id,
        counterId: session.counter.id,
      );
      expect(products.length, 1);

      final receipt = await api.submitSale(
        session: session,
        priceTier: PriceTier.retail,
        priceListId: 'pl-1',
        items: [
          CartLine(
            product: products.first,
            unit: products.first.defaultUnit,
            qty: 2,
            unitPrice: 1200,
          ),
        ],
        orderDiscount: 0,
        taxAmount: 0,
        payments: const [
          PaymentEntry(method: PaymentMethod.cash, amount: 2400),
        ],
        tenderedTotal: 5000,
        idempotencyKey: 'idem-1',
      );

      final sentPayments = capturedSaleBody!['payments'] as List<dynamic>;
      expect((sentPayments.first as Map<String, dynamic>)['amount'], '2400.00');
      expect(receipt.paidAmount, 5000);
      expect(receipt.changeAmount, 2600);
    },
  );

  test('Riverpod split providers handle login, barcode, checkout, auto-SKU, and reports', () async {
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(),
      ],
    );
    addTearDown(container.dispose);

    final authNotifier = container.read(authNotifierProvider.notifier);
    final cartNotifier = container.read(cartNotifierProvider.notifier);
    final inventoryNotifier = container.read(
      inventoryNotifierProvider.notifier,
    );

    final ok = await authNotifier.login(
      email: 'cashier@cornershop.local',
      password: 'Cashier@12345',
    );
    expect(ok, isTrue);
    expect(
      container.read(authNotifierProvider).session?.counter.name,
      'ပင်မကောင်တာ',
    );
    expect(
      await container
          .read(shiftNotifierProvider.notifier)
          .openShift(openingCash: 50000),
      isNotNull,
    );

    expect(cartNotifier.scanBarcodeOrSku('1001'), isNull);
    final coke = container.read(cartNotifierProvider).cart.first.product;
    final packUnit = coke.units.firstWhere((u) => u.unitName == 'တွဲ (၆)');
    expect(cartNotifier.changeLineUnit(0, packUnit), isNull);
    cartNotifier.setPriceTier(PriceTier.wholesale);
    expect(
      () => cartNotifier.setOrderDiscount(200),
      throwsA(isA<PosException>()),
    );
    final manager = await authNotifier.verifyManagerPin('2222');
    cartNotifier.setOrderDiscount(200, approvedBy: manager);
    expect(container.read(cartTotalsProvider).grandTotal, 6000);

    final receipt = await cartNotifier.completeSale(
      payments: const [PaymentEntry(method: PaymentMethod.cash, amount: 10000)],
    );
    expect(receipt, isNotNull);
    expect(receipt!.totalAmount, 6000);
    expect(receipt.changeAmount, 4000);
    expect(receipt.invoiceNumber, startsWith('INV-MAIN-'));

    // Cashier cannot adjust stock
    final cashierAdjustErr = await inventoryNotifier.adjustStock(
      productId: coke.id,
      movementType: StockAdjustmentType.purchaseReceive,
      qtyChange: 6,
    );
    expect(cashierAdjustErr, isNotNull);

    // Owner logs in and adjusts stock (+6 cans -> 120) + creates product without SKU
    await authNotifier.logout();
    final ownerOk = await authNotifier.login(
      email: 'owner@cornershop.local',
      password: 'Owner@12345',
    );
    expect(ownerOk, isTrue);

    final adjustErr = await inventoryNotifier.adjustStock(
      productId: coke.id,
      movementType: StockAdjustmentType.purchaseReceive,
      qtyChange: 6,
      note: 'Restock test',
    );
    expect(adjustErr, isNull);
    final restocked = container
        .read(catalogNotifierProvider)
        .products
        .firstWhere((p) => p.sku == 'BEV-001');
    expect(restocked.stockOnHand, 120);

    // Create product without SKU (auto-generated)
    final createErr = await inventoryNotifier.createNewProduct(
      const CreateProductInput(
        name: 'လက်ဖက်ရည်ထုပ်',
        baseUnitName: 'ထုပ်',
        retailPrice: 1500,
        initialStock: 20,
      ),
    );
    expect(createErr, isNull);
    final created = container
        .read(catalogNotifierProvider)
        .products
        .firstWhere((p) => p.name == 'လက်ဖက်ရည်ထုပ်');
    expect(created.sku, startsWith('ITEM-'));
    expect(created.stockOnHand, 20);

    await inventoryNotifier.refreshReports();
    expect(
      container.read(inventoryNotifierProvider).dailySummary?.saleCount,
      1,
    );
    expect(container.read(inventoryNotifierProvider).lowStockItems, isNotEmpty);
  });

  testWidgets(
    'Owner tablet split-view checkout, history, auto-SKU product creation, and reports',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverrides(),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await loginThroughUi(
        tester,
        email: 'owner@cornershop.local',
        password: 'Owner@12345',
      );

      // Open shift before selling
      await tester.tap(find.byKey(const Key('shift_drawer_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_open_shift_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_tab_register')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tablet_cart_panel')), findsOneWidget);
      await tester.tap(find.byKey(const Key('product_card_BEV-001')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('cart_line_inc_BEV-001')));
      await tester.pump();

      expect(find.text('2,400 ကျပ်'), findsWidgets);

      await tester.tap(find.byKey(const Key('charge_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('confirm_payment_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_payment_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('print_receipt_button')), findsOneWidget);
      expect(find.byKey(const Key('receipt_done_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('receipt_done_button')));
      await tester.pumpAndSettle();

      // Sales History tab
      await tester.tap(find.byKey(const Key('nav_tab_history')));
      await tester.pumpAndSettle();
      expect(find.text('အရောင်းပြေစာ မှတ်တမ်းများ'), findsOneWidget);
      expect(find.textContaining('INV-MAIN-'), findsOneWidget);

      // Inventory tab: adjust stock & create product without SKU
      await tester.tap(find.byKey(const Key('nav_tab_inventory')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('stock_actions_BEV-001')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('adjust_stock_BEV-001')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_adjust_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_product_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('create_product_name_field')),
        'နို့ဆီ',
      );
      await tester.enterText(
        find.byKey(const Key('create_product_retail_field')),
        '2500',
      );
      final submitProductBtn = find.byKey(
        const Key('create_product_submit_button'),
      );
      await tester.ensureVisible(submitProductBtn);
      await tester.pumpAndSettle();
      await tester.tap(submitProductBtn);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('နို့ဆီ'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('နို့ဆီ'), findsOneWidget);

      // Reports tab
      await tester.tap(find.byKey(const Key('nav_tab_reports')));
      await tester.pumpAndSettle();
      expect(find.text('ယနေ့ အရောင်းအစီရင်ခံစာ'), findsOneWidget);
      expect(find.text('1 ကြိမ်'), findsAtLeastNWidgets(1));
    },
  );

  testWidgets('Phone layout bottom cart bar, barcode scan, and server toggle', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...testOverrides(),
        ],
        child: const CornerShopPosApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('toggle_server_settings')));
    await tester.pumpAndSettle();
    expect(find.text('Live Server'), findsOneWidget);

    await loginThroughUi(
      tester,
      email: 'cashier@cornershop.local',
      password: 'Cashier@12345',
    );

    expect(find.byKey(const Key('mobile_cart_bar')), findsOneWidget);
    expect(find.byKey(const Key('tablet_cart_panel')), findsNothing);

    await tester.tap(find.byKey(const Key('barcode_scan_button')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('barcode_input_field')),
      '1002',
    );
    await tester.tap(find.byKey(const Key('barcode_submit_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('mobile_view_cart_button')));
    await tester.pumpAndSettle();

    expect(find.text('လက်ရှိအရောင်း (1)'), findsOneWidget);
    expect(find.text('Alpine သောက်ရေသန့် 1L'), findsWidgets);
  });

  test('Test seed fixtures keep single shop and counter', () {
    expect(DemoSeedData.demoCounter.code, 'MAIN');
    expect(DemoSeedData.demoProducts, isNotEmpty);
  });

  test(
    'PosLocalDataSource enforces ACID transaction rollback on failed sale',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final ds = PosLocalDataSource(db);
      await seedTestCatalog(db);

      final products = await ds.getProducts();
      final first = products[0];
      final second = products[1];
      final initialFirstStock = first.stockOnHand;

      const session = UserSession(
        userId: 'u-1',
        email: 'cashier@cornershop.local',
        fullName: 'Test Cashier',
        role: UserRole.cashier,
        token: 'tok',
        shop: DemoSeedData.demoShop,
        counter: DemoSeedData.demoCounter,
      );
      await ds.openLocalShift(session: session, openingCash: 10000);

      await expectLater(
        () => ds.recordLocalSale(
          session: session,
          priceTier: PriceTier.retail,
          priceListId: 'pl-retail',
          items: [
            CartLine(
              product: first,
              unit: first.defaultUnit,
              qty: 1,
              unitPrice: first.defaultUnit.retailPrice,
            ),
            CartLine(
              product: second,
              unit: second.defaultUnit,
              qty: second.stockOnHand + 100,
              unitPrice: second.defaultUnit.retailPrice,
            ),
          ],
          orderDiscount: 0,
          taxAmount: 0,
          grandTotal: first.defaultUnit.retailPrice,
          payments: [
            PaymentEntry(
              method: PaymentMethod.cash,
              amount: first.defaultUnit.retailPrice,
            ),
          ],
          tenderedTotal: first.defaultUnit.retailPrice,
          idempotencyKey: 'acid-test-1',
        ),
        throwsA(isA<PosException>()),
      );

      final afterProducts = await ds.getProducts();
      final afterFirst = afterProducts.firstWhere((p) => p.id == first.id);
      expect(afterFirst.stockOnHand, initialFirstStock);
      expect(await ds.getSalesHistory(), isEmpty);
      final snapshot = await ds.getInventorySnapshot();
      expect(snapshot.recentMovements, isEmpty);
    },
  );

  test('UuidGenerator.v7 generates valid unique UUIDs and local/server idempotency rejects duplicates', () async {
    final ids = List.generate(20, (_) => UuidGenerator.v7());
    expect(ids.toSet().length, 20);
    for (final id in ids) {
      expect(UuidGenerator.isValidUuid(id), isTrue);
      expect(id[14], '7');
    }

    // Local DB duplicate UUID rejection without double stock deduction
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final ds = PosLocalDataSource(db);
    await seedTestCatalog(db);

    final products = await ds.getProducts();
    final coke = products.first;
    final initialStock = coke.stockOnHand;
    const session = UserSession(
      userId: 'u-1',
      email: 'cashier@cornershop.local',
      fullName: 'Test Cashier',
      role: UserRole.cashier,
      token: 'tok',
      shop: DemoSeedData.demoShop,
      counter: DemoSeedData.demoCounter,
    );
    await ds.openLocalShift(session: session, openingCash: 10000);

    final receiptUuid = UuidGenerator.v7();
    final firstReceipt = await ds.recordLocalSale(
      session: session,
      priceTier: PriceTier.retail,
      priceListId: 'pl-retail',
      items: [
        CartLine(
          product: coke,
          unit: coke.defaultUnit,
          qty: 2,
          unitPrice: coke.defaultUnit.retailPrice,
        ),
      ],
      orderDiscount: 0,
      taxAmount: 0,
      grandTotal: coke.defaultUnit.retailPrice * 2,
      payments: [
        PaymentEntry(
          method: PaymentMethod.cash,
          amount: coke.defaultUnit.retailPrice * 2,
        ),
      ],
      tenderedTotal: coke.defaultUnit.retailPrice * 2,
      receiptId: receiptUuid,
      idempotencyKey: receiptUuid,
      syncStatus: SyncStatus.pending,
    );
    expect(firstReceipt.id, receiptUuid);

    await expectLater(
      () => ds.recordLocalSale(
        session: session,
        priceTier: PriceTier.retail,
        priceListId: 'pl-retail',
        items: [
          CartLine(
            product: coke,
            unit: coke.defaultUnit,
            qty: 2,
            unitPrice: coke.defaultUnit.retailPrice,
          ),
        ],
        orderDiscount: 0,
        taxAmount: 0,
        grandTotal: coke.defaultUnit.retailPrice * 2,
        payments: [
          PaymentEntry(
            method: PaymentMethod.cash,
            amount: coke.defaultUnit.retailPrice * 2,
          ),
        ],
        tenderedTotal: coke.defaultUnit.retailPrice * 2,
        receiptId: receiptUuid,
        idempotencyKey: receiptUuid,
        syncStatus: SyncStatus.pending,
      ),
      throwsA(
        predicate<Object>(
          (e) => e is PosException && e.code == 'DUPLICATE_SALE',
        ),
      ),
    );

    final afterProducts = await ds.getProducts();
    expect(
      afterProducts.firstWhere((p) => p.id == coke.id).stockOnHand,
      initialStock - 2,
    );
    expect((await ds.getSalesHistory()).length, 1);

    // Server idempotency: duplicate UUID rejected with 409 DUPLICATE_SALE,
    // and syncPendingSales reconciles the already-accepted pending receipt.
    final seenUuids = <String>{};
    String? capturedHeaderKey;
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3000'));
    dio.httpClientAdapter = _FakeDioAdapter((options, stream) async {
      if (options.path == '/api/v1/sales' && options.method == 'POST') {
        capturedHeaderKey = options.headers['Idempotency-Key'] as String?;
        final body = options.data as Map<String, dynamic>;
        final key = body['idempotencyKey'] as String;
        if (!seenUuids.add(key)) {
          return _jsonResponse({
            'ok': false,
            'error': {
              'code': 'DUPLICATE_SALE',
              'message': 'Duplicate receipt UUID',
            },
          }, statusCode: 409);
        }
        return _jsonResponse({
          'ok': true,
          'data': {
            'sale': {
              'id': body['id'],
              'invoiceNumber': 'INV-MAIN-SYNC-1',
              'subtotalAmount': '${coke.defaultUnit.retailPrice * 2}.00',
              'discountAmount': '0.00',
              'totalAmount': '${coke.defaultUnit.retailPrice * 2}.00',
              'paidAmount': '${coke.defaultUnit.retailPrice * 2}.00',
              'creditAmount': '0.00',
              'soldAt': '2026-12-15T06:00:00.000Z',
              'branch': {'id': 'b-1', 'code': 'MAIN', 'name': 'Main Counter'},
              'cashierName': 'Test Cashier',
              'priceList': {
                'id': 'pl-retail',
                'name': 'Default Retail',
                'priceType': 'RETAIL',
              },
              'items': const [],
              'payments': const [],
            },
          },
        }, statusCode: 201);
      }
      return _jsonResponse({'ok': false}, statusCode: 404);
    });

    final api = DioPosApiClient(baseUrl: 'http://localhost:3000', dio: dio);
    final prefs = SessionPreferences(enabled: false);
    await prefs.saveModeAndUrl(
      useLiveServer: true,
      baseUrl: 'http://localhost:3000',
    );
    final repo = SalesRepositoryImpl(
      preferences: prefs,
      localDataSource: ds,
      apiClient: api,
      enableServerSync: true,
    );

    // First sync succeeds
    final synced1 = await repo.syncPendingSales(session: session);
    expect(synced1, 1);
    expect(capturedHeaderKey, receiptUuid);

    // Direct duplicate submit with the same UUID is rejected by server
    await expectLater(
      () => api.submitSale(
        session: session,
        priceTier: PriceTier.retail,
        priceListId: 'pl-retail',
        items: [
          CartLine(
            product: coke,
            unit: coke.defaultUnit,
            qty: 2,
            unitPrice: coke.defaultUnit.retailPrice,
          ),
        ],
        orderDiscount: 0,
        taxAmount: 0,
        payments: [
          PaymentEntry(
            method: PaymentMethod.cash,
            amount: coke.defaultUnit.retailPrice * 2,
          ),
        ],
        tenderedTotal: coke.defaultUnit.retailPrice * 2,
        receiptId: receiptUuid,
        idempotencyKey: receiptUuid,
      ),
      throwsA(
        predicate<Object>(
          (e) => e is PosException && e.code == 'DUPLICATE_SALE',
        ),
      ),
    );
    expect(seenUuids.length, 1);

    // CompleteSaleUseCase generates a valid UUID v7 automatically
    final useCase = CompleteSaleUseCase(salesRepository: repo);
    final newReceipt = await useCase.execute(
      session: session,
      priceTier: PriceTier.retail,
      priceLists: DemoSeedData.demoPriceLists,
      items: [
        CartLine(
          product: coke,
          unit: coke.defaultUnit,
          qty: 1,
          unitPrice: coke.defaultUnit.retailPrice,
        ),
      ],
      orderDiscount: 0,
      taxMode: TaxMode.none,
      taxRatePercent: 0,
      payments: [
        PaymentEntry(
          method: PaymentMethod.cash,
          amount: coke.defaultUnit.retailPrice,
        ),
      ],
    );
    expect(UuidGenerator.isValidUuid(newReceipt.id), isTrue);
    expect(newReceipt.id[14], '7');
  });

  testWidgets(
    'Receipt widget renders to PNG/bitmap and prints for both 58mm and 80mm',
    (WidgetTester tester) async {
      final sampleReceipt = SaleReceipt(
        id: UuidGenerator.v7(),
        invoiceNumber: 'INV-MAIN-20261215-1001',
        createdAt: DateTime(2026, 12, 15, 12, 30),
        shopName: 'Corner Shop နမူနာဆိုင်',
        counterName: 'ပင်မကောင်တာ',
        counterCode: 'MAIN',
        cashierName: 'ပင်မငွေကိုင်',
        priceTier: PriceTier.retail,
        items: const [
          ReceiptLine(
            productId: 'p-1',
            productName: 'Coca-Cola 330ml ဘူး',
            unitName: 'ဘူး',
            qty: 2,
            unitPrice: 1200,
            discountAmount: 0,
            lineTotal: 2400,
          ),
        ],
        subtotal: 2400,
        itemDiscountsTotal: 0,
        orderDiscount: 0,
        taxAmount: 0,
        totalAmount: 2400,
        payments: const [
          PaymentEntry(method: PaymentMethod.cash, amount: 5000),
        ],
        paidAmount: 5000,
        changeAmount: 2600,
      );

      const capture = ReceiptWidgetCapture();
      const builder = EscPosReceiptBuilder();

      // Note: runAsync needed in widget tests because ui.Image.toByteData and platform channels run on engine threads.
      final img58 = await tester.runAsync(
        () => capture.captureReceipt(
          receipt: sampleReceipt,
          paperSize: ReceiptPaperSize.mm58,
        ),
      );
      expect(img58, isNotNull);
      expect(img58!.widthPx, 384);
      expect(img58.heightPx, greaterThan(100));
      expect(img58.paperWidthMm, 58);
      expect(img58.pngBytes.take(4).toList(), [0x89, 0x50, 0x4E, 0x47]);
      expect(img58.rgbaBytes.length, img58.widthPx * img58.heightPx * 4);

      final raster58 = builder.buildRasterBitmap(img58);
      expect(raster58.take(6).toList(), [0x1B, 0x40, 0x1D, 0x76, 0x30, 0x00]);
      expect(raster58[6], 48); // 384 / 8 = 48 bytes per row

      final img80 = await tester.runAsync(
        () => capture.captureReceipt(
          receipt: sampleReceipt,
          paperSize: ReceiptPaperSize.mm80,
        ),
      );
      expect(img80, isNotNull);
      expect(img80!.widthPx, 576);
      expect(img80.heightPx, greaterThan(100));
      expect(img80.paperWidthMm, 80);
      expect(img80.pngBytes.take(4).toList(), [0x89, 0x50, 0x4E, 0x47]);

      final raster80 = builder.buildRasterBitmap(img80);
      expect(raster80.take(6).toList(), [0x1B, 0x40, 0x1D, 0x76, 0x30, 0x00]);
      expect(raster80[6], 72); // 576 / 8 = 72 bytes per row

      // End-to-end PrinterNotifier -> MethodChannelPrinterDriver image job
      final btDriver = MethodChannelPrinterDriver(
        connectionType: PrinterConnectionType.bluetooth,
      );
      final container = ProviderContainer(
        overrides: [
          enablePersistenceProvider.overrideWithValue(false),
          bluetoothPrinterDriverProvider.overrideWithValue(btDriver),
        ],
      );
      addTearDown(container.dispose);

      final printerNotifier = container.read(printerNotifierProvider.notifier);
      await tester.runAsync(() async {
        await printerNotifier.scanDevices();
        final btDevice = container
            .read(printerNotifierProvider)
            .devices
            .firstWhere(
              (d) => d.connectionType == PrinterConnectionType.bluetooth,
            );
        await printerNotifier.connect(btDevice);

        final err58 = await printerNotifier.printReceipt(sampleReceipt);
        expect(err58, isNull);
        expect(btDriver.sentImages.length, 1);
        expect(btDriver.sentImages.last.widthPx, 384);

        await printerNotifier.setPaperWidth(80);
        final err80 = await printerNotifier.printReceipt(sampleReceipt);
        expect(err80, isNull);
        expect(btDriver.sentImages.length, 2);
        expect(btDriver.sentImages.last.widthPx, 576);
        expect(btDriver.sentImages.last.paperWidthMm, 80);
      });
    },
  );

  testWidgets(
    'Hardware HID barcode scanner adds product even without TextField focus',
    (WidgetTester tester) async {
      // Verify BarcodeInputBuffer inter-key timeout behavior
      var fakeNow = DateTime(2026, 12, 15, 12, 0, 0);
      final buffer = BarcodeInputBuffer(
        maxInterKeyDelay: const Duration(milliseconds: 300),
        clock: () => fakeNow,
      );
      expect(
        buffer.handleKeyEvent(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.digit9,
            logicalKey: LogicalKeyboardKey.digit9,
            character: '9',
            timeStamp: Duration.zero,
          ),
        ),
        isNull,
      );
      fakeNow = fakeNow.add(const Duration(milliseconds: 500)); // exceeds delay
      for (final entry in [
        (PhysicalKeyboardKey.digit1, LogicalKeyboardKey.digit1, '1'),
        (PhysicalKeyboardKey.digit0, LogicalKeyboardKey.digit0, '0'),
        (PhysicalKeyboardKey.digit0, LogicalKeyboardKey.digit0, '0'),
        (PhysicalKeyboardKey.digit2, LogicalKeyboardKey.digit2, '2'),
      ]) {
        buffer.handleKeyEvent(
          KeyDownEvent(
            physicalKey: entry.$1,
            logicalKey: entry.$2,
            character: entry.$3,
            timeStamp: Duration.zero,
          ),
        );
      }
      final buffered = buffer.handleKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.enter,
          logicalKey: LogicalKeyboardKey.enter,
          timeStamp: Duration.zero,
        ),
      );
      expect(buffered, '1002');

      // Widget integration: no TextField focused on PosScreen
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverrides(),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await loginThroughUi(
        tester,
        email: 'cashier@cornershop.local',
        password: 'Cashier@12345',
      );

      expect(find.text('လက်ရှိအရောင်း (0)'), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.context?.widget,
        isNot(isA<EditableText>()),
      );

      // Simulate external HID scanner typing "1002" + Enter with no TextField focus
      for (final key in [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit0,
        LogicalKeyboardKey.digit0,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.enter,
      ]) {
        await tester.sendKeyEvent(key);
      }
      await tester.pumpAndSettle();

      expect(find.text('လက်ရှိအရောင်း (1)'), findsOneWidget);
      expect(find.text('Alpine သောက်ရေသန့် 1L'), findsWidgets);

      // Focus the search TextField and verify HID listener yields to active text input
      await tester.tap(find.byKey(const Key('product_search_field')));
      await tester.pump();
      for (final key in [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit0,
        LogicalKeyboardKey.digit0,
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.enter,
      ]) {
        await tester.sendKeyEvent(key);
      }
      await tester.pump();
      expect(find.text('လက်ရှိအရောင်း (1)'), findsOneWidget);
    },
  );

  testWidgets(
    'Staff PIN switch, Manager Void/Refund gating, and Audit Trail logging',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverridesFor(db),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Login via PIN button as Cashier (1111)
      await tester.tap(find.byKey(const Key('pin_login_button')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('staff_pin_field')), '1111');
      await tester.tap(find.byKey(const Key('confirm_staff_pin_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('pos_account_menu')), findsOneWidget);
      expect(find.byKey(const Key('tablet_cart_panel')), findsOneWidget);

      // Open shift before selling
      await tester.tap(find.byKey(const Key('shift_drawer_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_open_shift_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_tab_register')));
      await tester.pumpAndSettle();

      // Add product and complete sale
      await tester.tap(find.byKey(const Key('product_card_BEV-001')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('charge_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('confirm_payment_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_payment_button')));
      await tester.pumpAndSettle();

      // Cashier attempts Void -> must enter Manager PIN (2222)
      await tester.tap(find.byKey(const Key('void_receipt_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('void_refund_reason_field')),
        'Wrong item scanned',
      );
      await tester.enterText(
        find.byKey(const Key('void_refund_manager_pin_field')),
        '2222',
      );
      await tester.tap(find.byKey(const Key('confirm_void_refund_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('ပယ်ဖျက်ပြီး (Void)'), findsWidgets);
      await tester.tap(find.byKey(const Key('receipt_done_button')));
      await tester.pumpAndSettle();

      // Quick-switch staff via AppBar PIN button to Manager (2222)
      await tester.tap(find.byKey(const Key('switch_staff_pin_button')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('staff_pin_field')), '2222');
      await tester.tap(find.byKey(const Key('confirm_staff_pin_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('pos_account_menu')), findsOneWidget);

      // Reports tab separates Sales & EOD, Z-Reports, and Audit Trail without mixing Shift/Stock/Credit clutter
      await tester.tap(find.byKey(const Key('nav_tab_reports')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reports_section_sales')), findsOneWidget);
      expect(
        find.byKey(const Key('reports_section_z_reports')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('reports_section_audit')), findsOneWidget);
      expect(
        find.byKey(const Key('reports_credit_ledger_button')),
        findsNothing,
      );
      expect(find.byKey(const Key('reports_supplier_ap_button')), findsNothing);
      expect(find.textContaining('Stock နည်းနေသော ပစ္စည်းများ'), findsNothing);
      expect(find.textContaining('လုပ်ဆောင်ချက် မှတ်တမ်း'), findsNothing);

      await tester.tap(find.byKey(const Key('reports_section_audit')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('လုပ်ဆောင်ချက် မှတ်တမ်း'),
        findsOneWidget,
      );
      expect(
        find.textContaining('ဘောင်ချာပယ်ဖျက်ခြင်း (Void)'),
        findsOneWidget,
      );
      expect(
        find.textContaining('PIN ဖြင့် ဝန်ထမ်းပြောင်းဝင်ခြင်း'),
        findsWidgets,
      );

      await tester.tap(find.byKey(const Key('audit_filter_staff')));
      await tester.pumpAndSettle();
      expect(find.textContaining('ဘောင်ချာပယ်ဖျက်ခြင်း (Void)'), findsNothing);
      expect(
        find.textContaining('PIN ဖြင့် ဝန်ထမ်းပြောင်းဝင်ခြင်း'),
        findsWidgets,
      );
      await tester.tap(find.byKey(const Key('audit_filter_all')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('ဘောင်ချာပယ်ဖျက်ခြင်း (Void)'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Hold/Park bill, Item & Order %/Amount discounts, Split Payment, and Refund stock restore',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverridesFor(db),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await loginThroughUi(
        tester,
        email: 'owner@cornershop.local',
        password: 'Owner@12345',
      );

      // Open shift before selling
      await tester.tap(find.byKey(const Key('shift_drawer_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_open_shift_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_tab_register')));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byKey(const Key('tablet_cart_panel'))),
      );
      final initialCokeStock = container
          .read(catalogNotifierProvider)
          .products
          .firstWhere((p) => p.sku == 'BEV-001')
          .stockOnHand;

      // 1. Add 2x BEV-001 (2,400 Ks) & apply 10% item discount (-240 Ks -> 2,160 Ks)
      await tester.tap(find.byKey(const Key('product_card_BEV-001')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('cart_line_inc_BEV-001')));
      await tester.pump();

      await tester.tap(find.text('+ လျှော့ဈေး'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('discount_mode_percent')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('discount_pct_chip_10')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('confirm_discount_button')));
      await tester.pumpAndSettle();

      expect(find.text('-10% (-240 ကျပ်)'), findsOneWidget);

      // Apply 160 Ks bill discount -> 2,000 Ks total
      await tester.tap(find.byKey(const Key('order_discount_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('discount_value_field')),
        '160',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('confirm_discount_button')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('cart_grand_total')),
          matching: find.text('2,000 ကျပ်'),
        ),
        findsOneWidget,
      );

      // 2. Hold / Park the current bill so next customer can be served
      await tester.tap(find.byKey(const Key('hold_bill_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('hold_bill_label_field')),
        'ကိုမင်း (ပစ္စည်းကျန်)',
      );
      await tester.tap(find.byKey(const Key('confirm_hold_bill_button')));
      await tester.pumpAndSettle();

      expect(find.text('လက်ရှိအရောင်း (0)'), findsOneWidget);
      expect(find.byKey(const Key('held_bills_button')), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // Serve next customer in line
      await tester.tap(find.byKey(const Key('product_card_BEV-002')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('charge_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('confirm_payment_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_payment_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('receipt_done_button')));
      await tester.pumpAndSettle();

      // Resume held bill
      await tester.tap(find.byKey(const Key('held_bills_button')));
      await tester.pumpAndSettle();
      expect(find.text('ကိုမင်း (ပစ္စည်းကျန်)'), findsOneWidget);
      final heldId = container.read(cartNotifierProvider).heldBills.first.id;
      await tester.tap(find.byKey(Key('resume_held_bill_$heldId')));
      await tester.pumpAndSettle();

      expect(find.text('လက်ရှိအရောင်း (2)'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('cart_grand_total')),
          matching: find.text('2,000 ကျပ်'),
        ),
        findsOneWidget,
      );
      // Allow toast SnackBar to auto-dismiss before tapping the bottom charge button
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 3. Split Payment: 50% Cash (1,000) + KBZPay (1,000)
      await tester.tap(find.byKey(const Key('charge_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('split_half_chip')));
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const Key('add_split_payment_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add_split_payment_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pay_method_MOBILE_WALLET')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('digital_wallet_KBZPay')));
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const Key('confirm_payment_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_payment_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('KBZPay'), findsOneWidget);
      expect(find.text('1,000 ကျပ်'), findsWidgets);

      final afterSaleCokeStock = container
          .read(catalogNotifierProvider)
          .products
          .firstWhere((p) => p.sku == 'BEV-001')
          .stockOnHand;
      expect(afterSaleCokeStock, initialCokeStock - 2);

      // 4. Refund sale & verify automatic stock restoration
      await tester.tap(find.byKey(const Key('refund_receipt_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('void_refund_reason_field')),
        'Customer returned items',
      );
      await tester.tap(find.byKey(const Key('confirm_void_refund_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('ငွေပြန်အမ်းပြီး (Refund)'), findsWidgets);
      final restoredCokeStock = container
          .read(catalogNotifierProvider)
          .products
          .firstWhere((p) => p.sku == 'BEV-001')
          .stockOnHand;
      expect(restoredCokeStock, initialCokeStock);
    },
  );

  testWidgets(
    'Shift Open/Close (X-Report & Z-Report), Cash In/Out reconciliation, and Thermal Print',
    (WidgetTester tester) async {
      final btDriver = MethodChannelPrinterDriver(
        connectionType: PrinterConnectionType.bluetooth,
      );
      final container = ProviderContainer(
        overrides: [
          ...testOverrides(),
          bluetoothPrinterDriverProvider.overrideWithValue(btDriver),
        ],
      );
      addTearDown(container.dispose);

      final authNotifier = container.read(authNotifierProvider.notifier);
      final cartNotifier = container.read(cartNotifierProvider.notifier);
      final salesNotifier = container.read(salesNotifierProvider.notifier);
      final shiftNotifier = container.read(shiftNotifierProvider.notifier);
      final printerNotifier = container.read(printerNotifierProvider.notifier);

      final ok = await authNotifier.login(
        email: 'cashier@cornershop.local',
        password: 'Cashier@12345',
      );
      expect(ok, isTrue);

      // 1. Open shift with 50,000 Ks opening cash
      final openShift = await shiftNotifier.openShift(
        openingCash: 50000,
        note: 'Morning Float',
      );
      expect(openShift, isNotNull);
      expect(openShift!.openingCash, 50000);
      expect(container.read(shiftNotifierProvider).hasOpenShift, isTrue);

      // Duplicate open shift is rejected
      final dupShift = await shiftNotifier.openShift(openingCash: 10000);
      expect(dupShift, isNull);
      expect(container.read(shiftNotifierProvider).errorMessage, isNotNull);

      // 2. Complete Cash sale with overpaid cash + change (2,400 net cash)
      expect(cartNotifier.scanBarcodeOrSku('1001'), isNull);
      expect(cartNotifier.updateLineQty(0, 2), isNull);
      final cashReceipt = await cartNotifier.completeSale(
        payments: const [
          PaymentEntry(method: PaymentMethod.cash, amount: 5000),
        ],
      );
      expect(cashReceipt, isNotNull);
      expect(cashReceipt!.totalAmount, 2400);
      expect(cashReceipt.changeAmount, 2600);

      // 3. Complete Split sale: 1,000 Cash + 400 KBZPay (total 1,400 = 2x Water 700)
      expect(cartNotifier.scanBarcodeOrSku('1002'), isNull);
      expect(cartNotifier.updateLineQty(0, 2), isNull);
      final splitReceipt = await cartNotifier.completeSale(
        payments: const [
          PaymentEntry(method: PaymentMethod.cash, amount: 1000),
          PaymentEntry(
            method: PaymentMethod.mobileWallet,
            amount: 400,
            referenceNo: 'KBZPay',
          ),
        ],
      );
      expect(splitReceipt, isNotNull);

      // 4. Complete & Void a third sale -> must NOT inflate expected cash
      expect(cartNotifier.scanBarcodeOrSku('1002'), isNull);
      final voidedSale = await cartNotifier.completeSale(
        payments: const [PaymentEntry(method: PaymentMethod.cash, amount: 700)],
      );
      expect(voidedSale, isNotNull);
      final manager = await authNotifier.verifyManagerPin('2222');
      await salesNotifier.voidOrRefundSale(
        receiptId: voidedSale!.id,
        targetStatus: SaleStatus.voided,
        reason: 'Mistake',
        approvedBy: manager,
      );

      // 5. Record Cash Out (Water 1,500 + Transport 2,500 = 4,000) and Cash In (10,000)
      final out1 = await shiftNotifier.recordCashMovement(
        type: CashMovementType.cashOut,
        amount: 1500,
        reason: 'ရေသန့်ဖိုး',
      );
      expect(out1, isNotNull);
      final out2 = await shiftNotifier.recordCashMovement(
        type: CashMovementType.cashOut,
        amount: 2500,
        reason: 'ကားခ',
      );
      expect(out2, isNotNull);
      final in1 = await shiftNotifier.recordCashMovement(
        type: CashMovementType.cashIn,
        amount: 10000,
        reason: 'အကြွေထည့်ငွေ',
      );
      expect(in1, isNotNull);

      // 6. Verify live X-Report math:
      // Opening (50,000) + Cash Sales (2,400 + 1,000) + Cash In (10,000) - Cash Out (4,000) = 59,400
      final xReport = container.read(shiftNotifierProvider).activeReport!;
      expect(xReport.isZReport, isFalse);
      expect(xReport.saleCount, 2);
      expect(xReport.voidedCount, 1);
      expect(xReport.voidedAmount, 700);
      expect(xReport.cashSalesNet, 3400);
      expect(xReport.mobileWalletSales, 400);
      expect(xReport.cashInTotal, 10000);
      expect(xReport.cashOutTotal, 4000);
      expect(xReport.expectedCash, 59400);
      expect(xReport.variance, isNull);

      // 7. Print X-Report to connected thermal printer
      await tester.runAsync(() async {
        await printerNotifier.scanDevices();
        final btDevice = container
            .read(printerNotifierProvider)
            .devices
            .firstWhere(
              (d) => d.connectionType == PrinterConnectionType.bluetooth,
            );
        await printerNotifier.connect(btDevice);
        final printErr = await printerNotifier.printShiftReport(xReport);
        expect(printErr, isNull);
        expect(btDriver.sentImages.length, 1);
      });

      // 8. Close Shift (Z-Report) with 59,000 actual cash -> Short -400 Ks
      final zReport = await shiftNotifier.closeShift(
        actualCash: 59000,
        note: '400 Ks short in drawer',
      );
      expect(zReport, isNotNull);
      expect(zReport!.isZReport, isTrue);
      expect(zReport.expectedCash, 59400);
      expect(zReport.actualCash, 59000);
      expect(zReport.variance, -400);
      expect(container.read(shiftNotifierProvider).hasOpenShift, isFalse);
      expect(container.read(shiftNotifierProvider).shiftHistory.length, 1);

      // 9. Print Z-Report on 80mm thermal printer + check ESC/POS builder
      const escBuilder = EscPosReceiptBuilder();
      final rawEsc = escBuilder.buildShiftReport(zReport);
      expect(utf8.decode(rawEsc, allowMalformed: true), contains('Z-REPORT'));
      expect(utf8.decode(rawEsc, allowMalformed: true), contains('-400'));

      await tester.runAsync(() async {
        await printerNotifier.setPaperWidth(80);
        final printZErr = await printerNotifier.printShiftReport(zReport);
        expect(printZErr, isNull);
        expect(btDriver.sentImages.length, 2);
        expect(btDriver.sentImages.last.widthPx, 576);
      });
    },
  );

  testWidgets(
    'UI flow: Shift Open, Sale, Cash In/Out petty cash, X-Report, and Z-Report Over/Short',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverridesFor(db),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await loginThroughUi(
        tester,
        email: 'cashier@cornershop.local',
        password: 'Cashier@12345',
      );

      // 1. Open Shift with 50,000 Ks
      await tester.tap(find.byKey(const Key('shift_drawer_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('opening_cash_field')),
        '50000',
      );
      await tester.tap(find.byKey(const Key('confirm_open_shift_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_tab_register')));
      await tester.pumpAndSettle();

      // 2. Make a Cash Sale: 2x BEV-001 = 2,400 Ks
      await tester.tap(find.byKey(const Key('product_card_BEV-001')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('cart_line_inc_BEV-001')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('charge_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('confirm_payment_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_payment_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('receipt_done_button')));
      await tester.pumpAndSettle();

      // 3. Open Shift Hub & record Cash Out (ရေသန့်ဖိုး 1,500) + Cash In (5,000)
      await tester.tap(find.byKey(const Key('shift_drawer_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('hub_cash_out_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('cash_movement_amount_field')),
        '1500',
      );
      await tester.tap(find.text('ရေသန့်ဖိုး'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('confirm_cash_movement_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('hub_cash_in_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('cash_movement_amount_field')),
        '5000',
      );
      await tester.tap(find.text('အကြွေထည့်ငွေ'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('confirm_cash_movement_button')));
      await tester.pumpAndSettle();

      // Expected Cash = 50,000 + 2,400 + 5,000 - 1,500 = 55,900 ကျပ်
      expect(find.text('55,900 ကျပ်'), findsWidgets);

      // 4. Inspect X-Report
      await tester.tap(find.byKey(const Key('hub_x_report_button')));
      await tester.pumpAndSettle();
      expect(find.text('X-REPORT (ဆိုင်းဖွင့်ဆဲ)'), findsOneWidget);
      expect(find.text('55,900 ကျပ်'), findsWidgets);
      await tester.tap(find.byIcon(Icons.close).last);
      await tester.pumpAndSettle();

      // 5. Close Shift (Z-Report) with Actual Cash = 56,500 (+600 Over)
      await tester.tap(find.byKey(const Key('hub_close_shift_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('actual_cash_field')),
        '56500',
      );
      await tester.pump();
      expect(find.text('ပိုငွေ (Over)'), findsOneWidget);
      expect(find.text('+600 ကျပ်'), findsOneWidget);

      await tester.tap(find.byKey(const Key('confirm_close_shift_button')));
      await tester.pumpAndSettle();

      expect(find.text('Z-REPORT (ဆိုင်းပိတ်)'), findsOneWidget);
      expect(find.text('+600 ကျပ်'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close).last);
      await tester.pumpAndSettle();

      // 6. Verify Reports -> Z-Reports sub-tab shows closed Z-Report in history
      await tester.tap(find.byKey(const Key('nav_tab_reports')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reports_section_z_reports')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Over +600 ကျပ်'), findsOneWidget);
    },
  );

  test('Product Variants: Color/Size/Flavor creation, unique Barcode/SKU validation, and variant scan', () async {
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(),
      ],
    );
    addTearDown(container.dispose);

    final authNotifier = container.read(authNotifierProvider.notifier);
    final cartNotifier = container.read(cartNotifierProvider.notifier);
    final inventoryNotifier = container.read(
      inventoryNotifierProvider.notifier,
    );

    expect(
      await authNotifier.login(
        email: 'owner@cornershop.local',
        password: 'Owner@12345',
      ),
      isTrue,
    );
    expect(
      await container
          .read(shiftNotifierProvider.notifier)
          .openShift(openingCash: 50000),
      isNotNull,
    );

    // 1. Create a multi-variant Sneaker with separate Color/Size, SKU, and Barcode
    final createErr = await inventoryNotifier.createNewProduct(
      const CreateProductInput(
        name: 'Canvas Sneaker',
        baseUnitName: 'ရန်',
        retailPrice: 35000,
        variants: [
          ProductVariantDraft(
            color: 'အဖြူ',
            size: '40',
            sku: 'SNK-WHT-40',
            barcode: '7001',
            retailPrice: 35000,
            initialStock: 5,
          ),
          ProductVariantDraft(
            color: 'အနက်',
            size: '42',
            sku: 'SNK-BLK-42',
            barcode: '7002',
            retailPrice: 38000,
            initialStock: 3,
          ),
        ],
      ),
    );
    expect(createErr, isNull);

    // 2. Duplicate barcode across variants must be rejected
    final dupBarcodeErr = await inventoryNotifier.createNewProduct(
      const CreateProductInput(
        name: 'Duplicate Barcode Item',
        baseUnitName: 'ခု',
        retailPrice: 1000,
        barcode: '7001',
      ),
    );
    expect(dupBarcodeErr, contains('7001'));

    // 3. Scanning variant barcode '7002' directly adds the Black Size 42 variant
    expect(cartNotifier.scanBarcodeOrSku('7002'), isNull);
    final cartLines = container.read(cartNotifierProvider).cart;
    expect(cartLines.length, 1);
    expect(cartLines.first.product.sku, 'SNK-BLK-42');
    expect(cartLines.first.unitPrice, 38000);
    expect(cartLines.first.product.variant?.color, 'အနက်');
    expect(cartLines.first.product.variant?.size, '42');

    // 4. Add a new Flavor variant to existing Oishi Tea group
    final oishiLemon = container
        .read(catalogNotifierProvider)
        .products
        .firstWhere((p) => p.sku == 'BEV-005-LEM');
    final addVarErr = await inventoryNotifier.addVariantToProduct(
      baseProduct: oishiLemon,
      variant: const ProductVariantDraft(
        flavor: 'စတော်ဘယ်ရီ',
        sku: 'BEV-005-STR',
        barcode: '6005',
        retailPrice: 1400,
        initialStock: 18,
      ),
    );
    expect(addVarErr, isNull);

    // Scanning new flavor barcode '6005' adds Strawberry flavor to cart
    expect(cartNotifier.scanBarcodeOrSku('6005'), isNull);
    expect(
      container.read(cartNotifierProvider).cart.last.product.sku,
      'BEV-005-STR',
    );
    expect(container.read(cartNotifierProvider).cart.last.unitPrice, 1400);
  });

  testWidgets(
    'UI flow: POS variant picker, creating multi-variant product, and variant barcode scan',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverridesFor(db),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await loginThroughUi(
        tester,
        email: 'owner@cornershop.local',
        password: 'Owner@12345',
      );

      // Open shift before selling
      await tester.tap(find.byKey(const Key('shift_drawer_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_open_shift_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_tab_register')));
      await tester.pumpAndSettle();

      // 1. Tap grouped Polo Tee card -> opens VariantPickerDialog -> pick Black L (9,000 Ks)
      final poloCard = find.byKey(const Key('product_group_card_grp-polo-tee'));
      await tester.scrollUntilVisible(
        poloCard,
        200,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tester.ensureVisible(poloCard);
      await tester.pumpAndSettle();
      await tester.tap(poloCard);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('variant_option_CLO-001-RED-M')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('variant_option_CLO-001-BLK-L')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('variant_option_CLO-001-BLK-L')));
      await tester.pumpAndSettle();

      expect(find.text('Polo တီရှပ် (အနက် • L)'), findsOneWidget);
      expect(find.text('9,000 ကျပ်'), findsWidgets);

      // 2. Create a multi-variant product (Color + Size with dedicated Barcodes & SKUs) in Inventory
      await tester.tap(find.byKey(const Key('nav_tab_inventory')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_product_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('create_product_name_field')),
        'Zip Hoodie',
      );
      await tester.tap(find.byKey(const Key('toggle_variants_mode')));
      await tester.pumpAndSettle();

      // Variant #1
      await tester.enterText(
        find.byKey(const Key('variant_color_field_0')),
        'အနီ',
      );
      await tester.enterText(
        find.byKey(const Key('variant_size_field_0')),
        'M',
      );
      await tester.enterText(
        find.byKey(const Key('variant_barcode_field_0')),
        '8001',
      );
      await tester.enterText(
        find.byKey(const Key('variant_sku_field_0')),
        'HOD-RED-M',
      );
      await tester.enterText(
        find.byKey(const Key('variant_retail_field_0')),
        '18000',
      );
      await tester.enterText(
        find.byKey(const Key('variant_stock_field_0')),
        '10',
      );

      // Variant #2
      await tester.enterText(
        find.byKey(const Key('variant_color_field_1')),
        'အပြာ',
      );
      await tester.enterText(
        find.byKey(const Key('variant_size_field_1')),
        'L',
      );
      await tester.enterText(
        find.byKey(const Key('variant_barcode_field_1')),
        '8002',
      );
      await tester.enterText(
        find.byKey(const Key('variant_sku_field_1')),
        'HOD-BLU-L',
      );
      await tester.enterText(
        find.byKey(const Key('variant_retail_field_1')),
        '19500',
      );
      await tester.enterText(
        find.byKey(const Key('variant_stock_field_1')),
        '6',
      );

      final submitProductBtn = find.byKey(
        const Key('create_product_submit_button'),
      );
      await tester.ensureVisible(submitProductBtn);
      await tester.pumpAndSettle();
      await tester.tap(submitProductBtn);
      await tester.pumpAndSettle();

      // Verify new variants appear in Inventory with their SKU & Color/Size tags
      await tester.scrollUntilVisible(
        find.text('Zip Hoodie (အပြာ • L)'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Zip Hoodie (အပြာ • L)'), findsOneWidget);

      // 3. Back to POS Register and scan Barcode '8002' -> adds exact Blue L Hoodie
      await tester.tap(find.byKey(const Key('nav_tab_register')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('barcode_scan_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('barcode_input_field')),
        '8002',
      );
      await tester.tap(find.byKey(const Key('barcode_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Zip Hoodie (အပြာ • L)'), findsOneWidget);
    },
  );

  test('Stock Adjustment (Damage/Loss), custom Low Stock Threshold, and Audit Trail logging', () async {
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(),
      ],
    );
    addTearDown(container.dispose);

    final authNotifier = container.read(authNotifierProvider.notifier);
    final inventoryNotifier = container.read(
      inventoryNotifierProvider.notifier,
    );

    expect(
      await authNotifier.login(
        email: 'owner@cornershop.local',
        password: 'Owner@12345',
      ),
      isTrue,
    );
    expect(
      await container
          .read(shiftNotifierProvider.notifier)
          .openShift(openingCash: 50000),
      isNotNull,
    );

    // 1. Low stock alerts populated immediately on login
    final initialLow = container.read(inventoryNotifierProvider).lowStockItems;
    expect(initialLow.any((i) => i.sku == 'DRY-001'), isTrue);
    expect(initialLow.any((i) => i.sku == 'DRY-002'), isTrue);

    final royalD = container
        .read(catalogNotifierProvider)
        .products
        .firstWhere((p) => p.sku == 'BEV-004');
    expect(royalD.stockOnHand, 75);

    // 2. Customize low stock threshold to 70 & deduct Damage (5) + Loss (2) -> 68 <= 70
    expect(
      await inventoryNotifier.updateLowStockThreshold(
        productId: royalD.id,
        threshold: 70,
      ),
      isNull,
    );
    expect(
      await inventoryNotifier.adjustStock(
        productId: royalD.id,
        movementType: StockAdjustmentType.damage,
        qtyChange: 5, // normalized to -5 by AdjustInventoryUseCase
        note: 'ပုလင်းကွဲ',
      ),
      isNull,
    );
    expect(
      await inventoryNotifier.adjustStock(
        productId: royalD.id,
        movementType: StockAdjustmentType.loss,
        qtyChange: 2, // normalized to -2
        note: 'ပျောက်ဆုံး',
      ),
      isNull,
    );

    final afterRoyalD = container
        .read(catalogNotifierProvider)
        .products
        .firstWhere((p) => p.sku == 'BEV-004');
    expect(afterRoyalD.stockOnHand, 68);
    expect(afterRoyalD.lowStockThreshold, 70);
    expect(afterRoyalD.isLowStock, isTrue);

    // 3. Verify BEV-004 now triggers Low Stock Alert and Audit Trail entries
    final updatedLow = container.read(inventoryNotifierProvider).lowStockItems;
    expect(updatedLow.any((i) => i.sku == 'BEV-004'), isTrue);

    final movements = container
        .read(inventoryNotifierProvider)
        .inventorySnapshot!
        .recentMovements;
    expect(
      movements.any((m) => m.movementType == 'DAMAGE' && m.qtyChange == -5),
      isTrue,
    );
    expect(
      movements.any((m) => m.movementType == 'LOSS' && m.qtyChange == -2),
      isTrue,
    );

    await inventoryNotifier.refreshReports();
    final logs = container.read(inventoryNotifierProvider).auditLogs;
    expect(
      logs.where((l) => l.action == AuditActionType.stockAdjusted).length,
      2,
    );

    // 4. Cannot deduct below 0 when negative stock is disabled
    final overDeductErr = await inventoryNotifier.adjustStock(
      productId: royalD.id,
      movementType: StockAdjustmentType.damage,
      qtyChange: 500,
    );
    expect(overDeductErr, isNotNull);
  });

  testWidgets(
    'UI flow: Low Stock Alert bell & dialog, Damage deduction, and Movement history',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverridesFor(db),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await loginThroughUi(
        tester,
        email: 'owner@cornershop.local',
        password: 'Owner@12345',
      );

      // Open shift before selling
      await tester.tap(find.byKey(const Key('shift_drawer_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_open_shift_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_tab_register')));
      await tester.pumpAndSettle();

      // 1. AppBar shows Low Stock Alert bell with count -> tap to inspect alert dialog
      expect(find.byKey(const Key('low_stock_alert_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('low_stock_alert_button')));
      await tester.pumpAndSettle();

      expect(find.text('Stock နည်းနေသော သတိပေးချက်'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Dutch Mill နွားနို့ 1L'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('alert_open_inventory_button')));
      await tester.pumpAndSettle();

      // 2. Inventory shows Low Stock banner -> deduct Damage from SNK-004 (22 -> 7 <= 10)
      expect(
        find.byKey(const Key('inventory_low_stock_banner')),
        findsOneWidget,
      );
      final snk4ActionsBtn = find.byKey(const Key('stock_actions_SNK-004'));
      await tester.scrollUntilVisible(
        snk4ActionsBtn,
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(snk4ActionsBtn);
      await tester.pumpAndSettle();
      await tester.tap(snk4ActionsBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('adjust_stock_SNK-004')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('adjust_type_DAMAGE')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('adjust_qty_field')), '15');
      await tester.tap(find.text('ပျက်စီး/ကွဲအက်'));
      await tester.pump();
      final confirmAdjustBtn = find.byKey(const Key('confirm_adjust_button'));
      await tester.ensureVisible(confirmAdjustBtn);
      await tester.pumpAndSettle();
      await tester.tap(confirmAdjustBtn);
      await tester.pumpAndSettle();

      // 3. Filter to Low Stock items -> SNK-004 (7 remaining) now appears!
      await tester.tap(find.byKey(const Key('inv_filter_low')));
      await tester.pumpAndSettle();
      expect(find.text('နေကြာစေ့ 150g'), findsOneWidget);

      // 4. Switch to Damage / Movements history -> verify -15 ထုပ် entry
      await tester.tap(find.byKey(const Key('inv_filter_movements')));
      await tester.pumpAndSettle();
      expect(find.text('ပျက်စီး'), findsOneWidget);
      expect(find.text('-15 ထုပ်'), findsOneWidget);
    },
  );

  test('Credit / Debt Tracking: partial payment credit sale, repayment, shift cash reconciliation, and void reversal', () async {
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(),
      ],
    );
    addTearDown(container.dispose);

    final authNotifier = container.read(authNotifierProvider.notifier);
    final cartNotifier = container.read(cartNotifierProvider.notifier);
    final salesNotifier = container.read(salesNotifierProvider.notifier);
    final shiftNotifier = container.read(shiftNotifierProvider.notifier);
    final creditNotifier = container.read(creditNotifierProvider.notifier);

    expect(
      await authNotifier.login(
        email: 'owner@cornershop.local',
        password: 'Owner@12345',
      ),
      isTrue,
    );

    // 1. Open shift with 50,000 Ks and create a new regular wholesale customer
    expect(await shiftNotifier.openShift(openingCash: 50000), isNotNull);
    final dawMya = await creditNotifier.createCustomer(
      name: 'ဒေါ်မြ (လက်ကား)',
      phone: '+95977777777',
      creditLimit: 50000,
    );
    expect(dawMya, isNotNull);
    expect(dawMya!.creditBalance, 0);

    // 2. Partial Payment Sale: 2x Coca-Cola (2,400 Ks) = 1,000 Cash + 1,400 Credit
    expect(cartNotifier.scanBarcodeOrSku('1001'), isNull);
    expect(cartNotifier.updateLineQty(0, 2), isNull);
    final partialReceipt = await cartNotifier.completeSale(
      payments: const [
        PaymentEntry(method: PaymentMethod.cash, amount: 1000),
        PaymentEntry(method: PaymentMethod.credit, amount: 1400),
      ],
      overrideCustomer: dawMya,
    );
    expect(partialReceipt, isNotNull);

    var updatedDawMya = container
        .read(creditNotifierProvider)
        .customers
        .firstWhere((c) => c.id == dawMya.id);
    expect(updatedDawMya.creditBalance, 1400);

    // 3. Partial Cash Repayment (1,000 Ks) -> debt drops to 400 Ks, Cash Drawer increases by 1,000 Ks
    final repayEntry = await creditNotifier.recordRepayment(
      customerId: dawMya.id,
      amount: 1000,
      paymentMethod: PaymentMethod.cash,
      note: 'Partial debt repayment',
    );
    expect(repayEntry, isNotNull);
    expect(repayEntry!.balanceAfter, 400);

    updatedDawMya = container
        .read(creditNotifierProvider)
        .customers
        .firstWhere((c) => c.id == dawMya.id);
    expect(updatedDawMya.creditBalance, 400);

    // Expected Cash in Shift = 50,000 (Opening) + 1,000 (Partial Cash Sale) + 1,000 (Cash Repayment) = 52,000
    final xReport = container.read(shiftNotifierProvider).activeReport!;
    expect(xReport.expectedCash, 52000);

    // Overpayment beyond remaining 400 Ks is rejected
    final overpay = await creditNotifier.recordRepayment(
      customerId: dawMya.id,
      amount: 500,
      paymentMethod: PaymentMethod.cash,
    );
    expect(overpay, isNull);

    // 4. Full Credit Sale to Ko Min (5,000 + 1,200 = 6,200) -> Void reverses back to 5,000
    final koMin = container
        .read(creditNotifierProvider)
        .customers
        .firstWhere((c) => c.id == 'cust-komin');
    expect(koMin.creditBalance, 5000);

    expect(cartNotifier.scanBarcodeOrSku('1001'), isNull);
    final creditReceipt = await cartNotifier.completeSale(
      payments: const [
        PaymentEntry(method: PaymentMethod.credit, amount: 1200),
      ],
      overrideCustomer: koMin,
    );
    expect(creditReceipt, isNotNull);
    expect(
      container
          .read(creditNotifierProvider)
          .customers
          .firstWhere((c) => c.id == 'cust-komin')
          .creditBalance,
      6200,
    );

    final ownerApprover = await authNotifier.verifyManagerPin('9999');
    await salesNotifier.voidOrRefundSale(
      receiptId: creditReceipt!.id,
      targetStatus: SaleStatus.voided,
      reason: 'Customer cancelled credit order',
      approvedBy: ownerApprover,
    );
    expect(
      container
          .read(creditNotifierProvider)
          .customers
          .firstWhere((c) => c.id == 'cust-komin')
          .creditBalance,
      5000,
    );

    final ledger = container.read(creditNotifierProvider).ledger;
    expect(
      ledger.any((e) => e.type == CreditTransactionType.creditSale),
      isTrue,
    );
    expect(
      ledger.any((e) => e.type == CreditTransactionType.repayment),
      isTrue,
    );
    expect(
      ledger.any((e) => e.type == CreditTransactionType.voidReversal),
      isTrue,
    );
  });

  testWidgets(
    'UI flow: Partial payment + Credit checkout, Customer debt balance, and Repayment ledger',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverridesFor(db),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await loginThroughUi(
        tester,
        email: 'owner@cornershop.local',
        password: 'Owner@12345',
      );

      // Open shift before selling
      await tester.tap(find.byKey(const Key('shift_drawer_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_open_shift_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_tab_register')));
      await tester.pumpAndSettle();

      // 1. Add 2x BEV-001 (2,400 Ks) -> Partial Pay 1,000 Cash + 1,400 Credit to Ko Min
      await tester.tap(find.byKey(const Key('product_card_BEV-001')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('cart_line_inc_BEV-001')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('charge_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('payment_amount_field')),
        '1000',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('partial_credit_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('credit_customer_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('ကိုမင်း').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('confirm_payment_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_payment_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('receipt_done_button')));
      await tester.pumpAndSettle();

      // 2. Open Credit Ledger Dialog -> Ko Min balance is 6,400 Ks (5,000 + 1,400)
      await tester.tap(find.byKey(const Key('credit_ledger_button')));
      await tester.pumpAndSettle();

      expect(find.text('6,400 ကျပ်'), findsWidgets);

      // 3. Record 2,400 Ks Repayment -> balance drops to 4,000 Ks
      await tester.tap(find.byKey(const Key('repay_customer_cust-komin')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('repayment_amount_field')),
        '2400',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('confirm_repayment_button')));
      await tester.pumpAndSettle();

      expect(find.text('4,000 ကျပ်'), findsWidgets);

      // 4. Switch to Ledger tab -> verify both Credit Sale (+1,400) and Repayment (-2,400) entries
      await tester.tap(find.byKey(const Key('credit_tab_ledger')));
      await tester.pumpAndSettle();

      expect(find.text('+1,400 ကျပ်'), findsOneWidget);
      expect(find.text('-2,400 ကျပ်'), findsOneWidget);
    },
  );

  test('RBAC & End-of-Day Summary: Cash vs Digital Pay, Top Selling, Profit, and Manager PIN unlock', () async {
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(),
      ],
    );
    addTearDown(container.dispose);

    final authNotifier = container.read(authNotifierProvider.notifier);
    final cartNotifier = container.read(cartNotifierProvider.notifier);
    final inventoryNotifier = container.read(
      inventoryNotifierProvider.notifier,
    );

    expect(
      await authNotifier.login(
        email: 'owner@cornershop.local',
        password: 'Owner@12345',
      ),
      isTrue,
    );
    expect(
      await container
          .read(shiftNotifierProvider.notifier)
          .openShift(openingCash: 50000),
      isNotNull,
    );

    // Sale 1: 2x Coca-Cola (2,400 Cash, cost = 900 * 2 = 1,800)
    expect(cartNotifier.scanBarcodeOrSku('1001'), isNull);
    expect(cartNotifier.updateLineQty(0, 2), isNull);
    expect(
      await cartNotifier.completeSale(
        payments: const [
          PaymentEntry(method: PaymentMethod.cash, amount: 2400),
        ],
      ),
      isNotNull,
    );

    // Sale 2: 1x Lay's (1,500 KBZPay, cost = 1,150)
    expect(cartNotifier.scanBarcodeOrSku('2001'), isNull);
    expect(
      await cartNotifier.completeSale(
        payments: const [
          PaymentEntry(
            method: PaymentMethod.mobileWallet,
            amount: 1500,
            referenceNo: 'KBZPay',
          ),
        ],
      ),
      isNotNull,
    );

    await inventoryNotifier.refreshReports();
    final summary = container.read(inventoryNotifierProvider).dailySummary!;
    expect(summary.saleCount, 2);
    expect(summary.totalAmount, 3900);
    expect(summary.cashAmount, 2400);
    expect(summary.digitalPayAmount, 1500);
    expect(summary.mobileWalletAmount, 1500);
    expect(summary.totalCostAmount, 2950);
    expect(summary.grossProfitAmount, 950);
    expect(summary.topSellingProducts.length, 2);
    expect(summary.topSellingProducts.first.productId, 'prod-coke-can');
    expect(summary.topSellingProducts.first.revenueAmount, 2400);
    expect(summary.topSellingProducts.first.profitAmount, 600);

    // Switch to Cashier -> RBAC blocks cost editing and requires Manager PIN for profit
    expect(await authNotifier.switchStaffByPin('1111'), isTrue);
    final cashierSession = container.read(authNotifierProvider).session!;
    expect(cashierSession.role.canViewCostAndProfit, isFalse);
    expect(cashierSession.role.canEditCostPrice, isFalse);
    expect(cashierSession.role.canVoidSale, isFalse);
    expect(cashierSession.role.canApproveDiscount, isFalse);

    final costEditErr = await inventoryNotifier.updateCostPrice(
      productId: 'prod-coke-can',
      costPrice: 1000,
    );
    expect(costEditErr, isNotNull);

    // Cannot unlock with another Cashier role
    await expectLater(
      () => inventoryNotifier.unlockProfitWithManagerPin(
        const StaffMember(
          userId: 'u-c',
          email: 'c@local',
          fullName: 'Cashier',
          role: UserRole.cashier,
          pin: '1111',
        ),
      ),
      throwsA(isA<PosException>()),
    );

    // Manager PIN unlocks Cost/Profit and records Audit log
    final manager = await authNotifier.verifyManagerPin('2222');
    await inventoryNotifier.unlockProfitWithManagerPin(manager);
    expect(
      container.read(inventoryNotifierProvider).profitUnlockedByManagerName,
      manager.fullName,
    );
    expect(
      container
          .read(inventoryNotifierProvider)
          .auditLogs
          .any((l) => l.action == AuditActionType.costProfitUnlocked),
      isTrue,
    );
  });

  testWidgets(
    'UI flow: Cashier RBAC locks Cost/Profit until Manager PIN unlock & End-of-Day Summary cards',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverridesFor(db),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await loginThroughUi(
        tester,
        email: 'cashier@cornershop.local',
        password: 'Cashier@12345',
      );

      // Open shift before selling
      await tester.tap(find.byKey(const Key('shift_drawer_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_open_shift_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_tab_register')));
      await tester.pumpAndSettle();

      // 1. Sale 1: 2x BEV-001 (2,400 Cash)
      await tester.tap(find.byKey(const Key('product_card_BEV-001')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('cart_line_inc_BEV-001')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('charge_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('confirm_payment_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_payment_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('receipt_done_button')));
      await tester.pumpAndSettle();

      // 2. Sale 2: 1x SNK-001 (1,500 KBZPay)
      await tester.tap(find.byKey(const Key('product_card_SNK-001')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('charge_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pay_method_MOBILE_WALLET')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('digital_wallet_KBZPay')));
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const Key('confirm_payment_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_payment_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('receipt_done_button')));
      await tester.pumpAndSettle();

      // 3. Inventory hides Cost Price for Cashier
      await tester.tap(find.byKey(const Key('nav_tab_inventory')));
      await tester.pumpAndSettle();
      expect(find.textContaining('အရင်း:'), findsNothing);
      expect(
        find.byKey(const Key('inventory_unlock_cost_button')),
        findsOneWidget,
      );

      // 4. Reports tab shows End-of-Day Cash vs Digital Pay & Top Selling, while Profit is locked
      await tester.tap(find.byKey(const Key('nav_tab_reports')));
      await tester.pumpAndSettle();

      final eodScrollable = find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(
        find.byKey(const Key('eod_payment_breakdown_card')),
        300,
        scrollable: eodScrollable,
      );
      expect(
        find.byKey(const Key('eod_payment_breakdown_card')),
        findsOneWidget,
      );
      expect(find.text('2,400 ကျပ်'), findsWidgets);
      expect(find.text('1,500 ကျပ်'), findsWidgets);

      // 5. Cashier cannot see Profit card, unlock button, or Top Selling card
      expect(find.byKey(const Key('unlock_profit_pin_button')), findsNothing);
      expect(find.byKey(const Key('lock_profit_button')), findsNothing);
      expect(find.byKey(const Key('eod_top_selling_card')), findsNothing);
      expect(find.text('2,950 ကျပ်'), findsNothing);
      expect(find.text('950 ကျပ်'), findsNothing);
    },
  );

  test('Purchase Orders, Supplier AP, Cash Drawer reconciliation & Weighted Average COGS update', () async {
    const wac = CalculateWeightedAverageCostUseCase();
    // (120 * 900 + 24 * 1200) / 144 = (108,000 + 28,800) / 144 = 950
    expect(
      wac.execute(
        currentStockBase: 120,
        currentCostPrice: 900,
        receivedBaseQty: 24,
        totalIncomingCostMmk: 28800,
      ),
      950,
    );
    // Out-of-stock sets cost directly from new batch
    expect(
      wac.execute(
        currentStockBase: 0,
        currentCostPrice: 500,
        receivedBaseQty: 10,
        totalIncomingCostMmk: 12000,
      ),
      1200,
    );

    final container = ProviderContainer(
      overrides: [
        ...testOverrides(),
      ],
    );
    addTearDown(container.dispose);

    final authNotifier = container.read(authNotifierProvider.notifier);
    final purchaseNotifier = container.read(purchaseNotifierProvider.notifier);
    final shiftNotifier = container.read(shiftNotifierProvider.notifier);

    // Cashier cannot create supplier/PO
    expect(
      await authNotifier.login(
        email: 'cashier@cornershop.local',
        password: 'Cashier@12345',
      ),
      isTrue,
    );
    final cashierSupRes = await purchaseNotifier.saveSupplier(
      name: 'Blocked Supplier',
    );
    expect(cashierSupRes.error, isNotNull);

    // Switch to Owner
    expect(await authNotifier.switchStaffByPin('9999'), isTrue);
    expect(await shiftNotifier.openShift(openingCash: 50000), isNotNull);

    await purchaseNotifier.refreshPurchases();
    expect(container.read(purchaseNotifierProvider).suppliers.length, 3);

    final supRes = await purchaseNotifier.saveSupplier(
      name: 'Yangon Beverage Hub',
      phone: '+95988877766',
      address: 'Yangon',
    );
    expect(supRes.error, isNull);
    final supplier = supRes.supplier!;

    final coke = container
        .read(catalogNotifierProvider)
        .products
        .firstWhere((p) => p.sku == 'BEV-001');
    final caseUnit = coke.units.firstWhere((u) => u.conversionToBase == 24);

    // Create PO for 1 case (24 cans) @ 28,800 MMK/case (1,200/can)
    final poRes = await purchaseNotifier.createPurchaseOrder(
      supplierId: supplier.id,
      items: [
        CreatePurchaseOrderItemInput(
          productId: coke.id,
          unitId: caseUnit.id,
          qty: 1,
          unitCost: 28800,
        ),
      ],
      note: 'Restock Coke',
    );
    expect(poRes.error, isNull);
    final po = poRes.order!;
    expect(po.status, PurchaseOrderStatus.ordered);
    expect(po.orderedTotalAmount, 28800);

    // Receive PO paying 10,000 MMK cash now and 18,800 MMK on AP credit
    final recvRes = await purchaseNotifier.receivePurchaseOrder(
      purchaseOrderId: po.id,
      items: [
        ReceivePurchaseItemInput(
          purchaseOrderItemId: po.items.first.id,
          receiveQty: 1,
        ),
      ],
      paidNow: 10000,
      paymentMethod: PaymentMethod.cash,
      referenceNo: 'PV-001',
    );
    expect(recvRes.error, isNull);
    expect(recvRes.order!.status, PurchaseOrderStatus.received);
    expect(recvRes.order!.balanceDue, 18800);
    expect(recvRes.costUpdates.single.previousCostPrice, 900);
    expect(recvRes.costUpdates.single.newWeightedCostPrice, 950);

    // Product stock & COGS updated automatically
    final updatedCoke = container
        .read(catalogNotifierProvider)
        .products
        .firstWhere((p) => p.sku == 'BEV-001');
    expect(updatedCoke.stockOnHand, 144);
    expect(updatedCoke.costPrice, 950);

    // Supplier AP & Shift expected cash reconciled (50,000 - 10,000 = 40,000)
    final pState = container.read(purchaseNotifierProvider);
    expect(pState.totalPayable, 18800);
    expect(
      container.read(shiftNotifierProvider).activeReport?.expectedCash,
      40000,
    );

    // Pay remaining 8,800 MMK in Cash toward AP
    final payRes = await purchaseNotifier.recordSupplierPayment(
      supplierId: supplier.id,
      amount: 8800,
      paymentMethod: PaymentMethod.cash,
      purchaseOrderId: po.id,
      referenceNo: 'PV-002',
    );
    expect(payRes.error, isNull);
    expect(payRes.entry!.balanceAfter, 10000);
    expect(container.read(purchaseNotifierProvider).totalPayable, 10000);
    expect(
      container
          .read(purchaseNotifierProvider)
          .purchaseOrders
          .firstWhere((o) => o.id == po.id)
          .balanceDue,
      10000,
    );
    expect(
      container.read(shiftNotifierProvider).activeReport?.expectedCash,
      31200,
    );
  });

  test('Barcode generation (EAN-13/Code128), widget capture, TSPL & ESC/POS label printing', () async {
    final ean13 = BarcodeEncoder.generateInternalEan13(100001);
    expect(ean13.length, 13);
    expect(BarcodeEncoder.isValidEan13(ean13), isTrue);
    expect(BarcodeEncoder.encodeEan13(ean13).length, 95);
    expect(BarcodeEncoder.encodeCode128B('ITEM-001'), isNotEmpty);

    const capture = ReceiptWidgetCapture();
    const labelItem = BarcodeLabelItem(
      productId: 'p-1',
      productName: 'လက်ဖက်ခြောက်ထုပ်',
      sku: 'ITEM-001',
      barcodeValue: '2000001000017',
      unitName: 'ထုပ်',
      retailPrice: 1500,
      wholesalePrice: 1300,
      copies: 3,
    );
    const config = BarcodeLabelPrintConfig(
      shopName: 'Corner Shop',
      labelSize: LabelSize.mm40x30,
      symbology: BarcodeSymbology.ean13,
      printerLanguage: LabelPrinterLanguage.tspl,
      priceMode: BarcodeLabelPriceMode.retail,
    );

    final image = await capture.captureBarcodeLabel(
      item: labelItem,
      config: config,
    );
    expect(image.widthPx, 320);
    expect(image.heightPx, 240);
    expect(image.pngBytes, isNotEmpty);

    const tsplBuilder = TsplLabelBuilder();
    final tsplBytes = tsplBuilder.buildBatchCommands([
      (image: image, copies: 3),
    ], labelSize: LabelSize.mm40x30);
    final tsplHeader = utf8.decode(
      tsplBytes.take(80).toList(),
      allowMalformed: true,
    );
    expect(tsplHeader, contains('SIZE 40 mm, 30 mm'));
    expect(tsplHeader, contains('BITMAP 0,0,40,240,0,'));
    final tsplTail = utf8.decode(
      tsplBytes.skip(tsplBytes.length - 16).toList(),
      allowMalformed: true,
    );
    expect(tsplTail, contains('PRINT 3,1'));

    final btDriver = MethodChannelPrinterDriver(
      connectionType: PrinterConnectionType.bluetooth,
      channel: const MethodChannel('test/bt_label_printer'),
    );
    final usbDriver = MethodChannelPrinterDriver(
      connectionType: PrinterConnectionType.usb,
      channel: const MethodChannel('test/usb_label_printer'),
    );
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(),
        bluetoothPrinterDriverProvider.overrideWithValue(btDriver),
        usbPrinterDriverProvider.overrideWithValue(usbDriver),
      ],
    );
    addTearDown(container.dispose);

    await container
        .read(authNotifierProvider.notifier)
        .login(email: 'owner@cornershop.local', password: 'Owner@12345');

    final printerNotifier = container.read(printerNotifierProvider.notifier);
    await printerNotifier.scanDevices();
    await printerNotifier.connect(
      container.read(printerNotifierProvider).devices.first,
    );

    // Assign generated barcode to a product and verify POS scan matches it
    final updatedProd = await container
        .read(catalogNotifierProvider.notifier)
        .addProductBarcode(productId: 'prod-coke-can', barcode: ean13);
    expect(updatedProd.barcodes, contains(ean13));
    expect(
      container.read(cartNotifierProvider.notifier).scanBarcodeOrSku(ean13),
      isNull,
    );

    // Print via TSPL and ESC/POS
    final tsplErr = await printerNotifier.printBarcodeLabels(
      items: [labelItem],
      config: config,
    );
    expect(tsplErr, isNull);
    expect(btDriver.sentJobs.length, 1);

    final escErr = await printerNotifier.printBarcodeLabels(
      items: [labelItem.copyWith(copies: 2)],
      config: const BarcodeLabelPrintConfig(
        shopName: 'Corner Shop',
        labelSize: LabelSize.mm58Roll,
        symbology: BarcodeSymbology.code128,
        printerLanguage: LabelPrinterLanguage.escPosRaster,
        priceMode: BarcodeLabelPriceMode.retail,
      ),
    );
    expect(escErr, isNull);
    expect(btDriver.sentJobs.length, 2);
  });

  testWidgets(
    'UI flow: Create & Receive PO (auto COGS + AP), Pay Supplier AP, and Barcode Sticker Preview/Print',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final btDriver = MethodChannelPrinterDriver(
        connectionType: PrinterConnectionType.bluetooth,
        channel: const MethodChannel('test/ui_bt_label_printer'),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverrides(),
            bluetoothPrinterDriverProvider.overrideWithValue(btDriver),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await loginThroughUi(
        tester,
        email: 'owner@cornershop.local',
        password: 'Owner@12345',
      );

      // Open shift before selling
      await tester.tap(find.byKey(const Key('shift_drawer_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_open_shift_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_tab_register')));
      await tester.pumpAndSettle();

      // 1. Go to Inventory -> Purchase Orders
      await tester.tap(find.byKey(const Key('nav_tab_inventory')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_tab_purchaseOrders')));
      await tester.pumpAndSettle();

      // Create & immediately receive a PO for sup-shweman (10 cans @ 1,500 = 15,000, pay 5,000 -> AP = 10,000)
      await tester.tap(find.byKey(const Key('create_po_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('po_supplier_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('ရွှေမန်း ဖြန့်ချိရေး (Beverages & Snacks)').last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('po_add_product_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('po_pick_product_BEV-001')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('po_picker_confirm_button')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('po_line_qty_0')), '10');
      await tester.enterText(find.byKey(const Key('po_line_cost_0')), '1500');
      await tester.enterText(
        find.byKey(const Key('po_paid_now_field')),
        '5000',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('submit_po_button')));
      await tester.pumpAndSettle();
      // Cost changed from original -> confirm the cost-change alert dialog
      expect(
        find.byKey(const Key('po_cost_change_alert_dialog')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('po_cost_change_confirm_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('PO-MAIN-'), findsWidgets);
      expect(find.textContaining('10,000 ကျပ်'), findsWidgets);

      // 2. Switch to Suppliers & AP, pay remaining 10,000 MMK
      await tester.tap(find.byKey(const Key('nav_tab_suppliers')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pay_supplier_sup-shweman')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('confirm_supplier_payment_button')),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('0 ကျပ်'), findsWidgets);

      // 3. Switch back to Stock & open Barcode Sticker Printing for BEV-001
      await tester.tap(find.byKey(const Key('nav_tab_inventory')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('stock_actions_BEV-001')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('print_barcode_BEV-001')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('barcode_label_preview_box')),
        findsOneWidget,
      );
      final genBtn = find.byKey(const Key('generate_barcode_BEV-001'));
      await tester.ensureVisible(genBtn);
      await tester.pumpAndSettle();
      await tester.tap(genBtn);
      await tester.pumpAndSettle();

      // Connect demo printer and print barcode labels
      final printerSettingsLink = find.text('ချိတ်ဆက်မည်');
      await tester.ensureVisible(printerSettingsLink);
      await tester.pumpAndSettle();
      await tester.tap(printerSettingsLink);
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('connect_printer_bt-xprinter-58')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close).last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('print_barcode_labels_button')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();
      expect(btDriver.sentJobs.length, 1);
    },
  );

  testWidgets(
    'Sale requires open Shift: PosLocalDataSource, CartNotifier, and Checkout UI gate',
    (WidgetTester tester) async {
      // 1. Data layer & CartNotifier reject sale when no shift is open
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final ds = PosLocalDataSource(db);
      await seedTestCatalog(db);
      final products = await ds.getProducts();
      final coke = products.first;
      const session = UserSession(
        userId: 'u-1',
        email: 'cashier@cornershop.local',
        fullName: 'Test Cashier',
        role: UserRole.cashier,
        token: 'tok',
        shop: DemoSeedData.demoShop,
        counter: DemoSeedData.demoCounter,
      );

      await expectLater(
        () => ds.recordLocalSale(
          session: session,
          priceTier: PriceTier.retail,
          priceListId: 'pl-retail',
          items: [
            CartLine(
              product: coke,
              unit: coke.defaultUnit,
              qty: 1,
              unitPrice: coke.defaultUnit.retailPrice,
            ),
          ],
          orderDiscount: 0,
          taxAmount: 0,
          grandTotal: coke.defaultUnit.retailPrice,
          payments: [
            PaymentEntry(
              method: PaymentMethod.cash,
              amount: coke.defaultUnit.retailPrice,
            ),
          ],
          tenderedTotal: coke.defaultUnit.retailPrice,
          idempotencyKey: UuidGenerator.v7(),
        ),
        throwsA(
          predicate<Object>(
            (e) => e is PosException && e.code == 'SHIFT_NOT_OPEN',
          ),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          ...testOverrides(),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(authNotifierProvider.notifier)
          .login(email: 'cashier@cornershop.local', password: 'Cashier@12345');
      final cartNotifier = container.read(cartNotifierProvider.notifier);
      expect(cartNotifier.scanBarcodeOrSku('1001'), isNull);
      final blockedReceipt = await cartNotifier.completeSale(
        payments: const [
          PaymentEntry(method: PaymentMethod.cash, amount: 1200),
        ],
      );
      expect(blockedReceipt, isNull);
      expect(
        container.read(cartNotifierProvider).errorMessage,
        contains('Shift'),
      );

      // 2. UI Checkout gate blocks CheckoutDialog until Shift is opened, then proceeds seamlessly
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final uiDb = AppDatabase.inMemory();
      addTearDown(uiDb.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverridesFor(uiDb),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await loginThroughUi(
        tester,
        email: 'cashier@cornershop.local',
        password: 'Cashier@12345',
      );

      expect(find.byKey(const Key('cart_shift_closed_banner')), findsOneWidget);

      await tester.tap(find.byKey(const Key('product_card_BEV-001')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('charge_button')));
      await tester.pumpAndSettle();

      // Must show shift_required_dialog instead of CheckoutDialog
      expect(find.byKey(const Key('shift_required_dialog')), findsOneWidget);
      expect(find.byKey(const Key('confirm_payment_button')), findsNothing);

      // Open Shift from the prompt -> automatically continues to CheckoutDialog
      await tester.tap(
        find.byKey(const Key('open_shift_from_checkout_button')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('opening_cash_field')),
        '20000',
      );
      await tester.tap(find.byKey(const Key('confirm_open_shift_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('cart_shift_closed_banner')), findsNothing);
      expect(find.byKey(const Key('confirm_payment_button')), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('confirm_payment_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_payment_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('receipt_done_button')), findsOneWidget);
    },
  );

  testWidgets(
    'Change calculation is restricted to cash payments only (Domain, Data & Checkout UI)',
    (WidgetTester tester) async {
      final container = ProviderContainer(
        overrides: [
          ...testOverrides(),
        ],
      );
      addTearDown(container.dispose);

      final authNotifier = container.read(authNotifierProvider.notifier);
      final cartNotifier = container.read(cartNotifierProvider.notifier);
      expect(
        await authNotifier.login(
          email: 'cashier@cornershop.local',
          password: 'Cashier@12345',
        ),
        isTrue,
      );
      expect(
        await container
            .read(shiftNotifierProvider.notifier)
            .openShift(openingCash: 20000),
        isNotNull,
      );

      // 2x Coca-Cola = 2,400 MMK
      expect(cartNotifier.scanBarcodeOrSku('1001'), isNull);
      expect(cartNotifier.updateLineQty(0, 2), isNull);

      // 1. Overpaying with non-cash (KBZPay 5,000 on 2,400 due) is rejected
      final rejected = await cartNotifier.completeSale(
        payments: const [
          PaymentEntry(
            method: PaymentMethod.mobileWallet,
            amount: 5000,
            referenceNo: 'KBZPay',
          ),
        ],
      );
      expect(rejected, isNull);
      expect(
        container.read(cartNotifierProvider).errorMessage,
        contains('ငွေသားပေးချေမှုအတွက်သာ'),
      );

      // 2. Split payment: 1,000 KBZPay + 2,000 Cash on 2,400 due -> 600 Cash change
      final splitReceipt = await cartNotifier.completeSale(
        payments: const [
          PaymentEntry(
            method: PaymentMethod.mobileWallet,
            amount: 1000,
            referenceNo: 'KBZPay',
          ),
          PaymentEntry(method: PaymentMethod.cash, amount: 2000),
        ],
      );
      expect(splitReceipt, isNotNull);
      expect(splitReceipt!.changeAmount, 600);
      expect(
        splitReceipt.payments
            .firstWhere((p) => p.method == PaymentMethod.cash)
            .amount,
        1400,
      );

      // 3. Checkout UI: non-cash overpayment disables confirm & shows cash-only warning;
      //    split Wallet + Cash computes cash change only
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final uiDb = AppDatabase.inMemory();
      addTearDown(uiDb.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverridesFor(uiDb),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await loginThroughUi(
        tester,
        email: 'cashier@cornershop.local',
        password: 'Cashier@12345',
      );
      await tester.tap(find.byKey(const Key('shift_drawer_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_open_shift_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_tab_register')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('product_card_BEV-001')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('cart_line_inc_BEV-001')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('charge_button')));
      await tester.pumpAndSettle();

      // Select KBZPay and type 5,000 (> 2,400 due) -> confirm disabled & warning shown
      await tester.tap(find.byKey(const Key('pay_method_MOBILE_WALLET')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('payment_amount_field')),
        '5000',
      );
      await tester.pump();

      expect(
        find.text('ငွေသားပေးချေမှုအတွက်သာ အမ်းငွေတွက်ချက်နိုင်ပါသည်'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('confirm_payment_button')),
            )
            .onPressed,
        isNull,
      );

      // Pay 1,000 via KBZPay split, then 2,000 via Cash -> shows 600 Ks Cash change
      await tester.enterText(
        find.byKey(const Key('payment_amount_field')),
        '1000',
      );
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const Key('add_split_payment_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add_split_payment_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('pay_method_CASH')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('payment_amount_field')),
        '2000',
      );
      await tester.pump();

      expect(find.text('ပြန်အမ်းငွေ (ငွေသား)'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('checkout_balance_or_change_value')),
          matching: find.text('600 ကျပ်'),
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(
        find.byKey(const Key('confirm_payment_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_payment_button')));
      await tester.pumpAndSettle();

      expect(find.text('600 ကျပ်'), findsWidgets);
      expect(find.byKey(const Key('receipt_done_button')), findsOneWidget);
    },
  );

  testWidgets(
    'Offline sync visibility (waiting / synced / needs attention) & auto-sync when connectivity returns',
    (WidgetTester tester) async {
      var serverOnline = true;
      var rejectNextSaleStock = false;
      final submittedServerSales = <Map<String, dynamic>>[];

      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3000'));
      dio.httpClientAdapter = _FakeDioAdapter((options, stream) async {
        if (options.path == '/api/v1/auth/login') {
          return _jsonResponse({
            'ok': true,
            'data': {
              'token': 'jwt-live',
              'user': {
                'id': 'u-live',
                'email': 'cashier@cornershop.local',
                'fullName': 'Live Cashier',
              },
              'memberships': [
                {
                  'tenantId': 't-1',
                  'tenantName': 'Corner Shop Live',
                  'tenantSlug': 'corner-shop-live',
                  'currencyCode': 'MMK',
                  'role': 'CASHIER',
                  'branches': [
                    {
                      'id': 'b-1',
                      'code': 'MAIN',
                      'name': 'Main Counter',
                      'allowNegativeStock': false,
                    },
                  ],
                },
              ],
            },
          });
        }
        if (options.path == '/api/v1/auth/me') {
          if (!serverOnline) {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            );
          }
          return _jsonResponse({
            'ok': true,
            'data': {
              'actorType': 'USER',
              'user': {
                'id': 'u-live',
                'email': 'cashier@cornershop.local',
                'fullName': 'Live Cashier',
              },
              'memberships': [
                {'tenantId': 't-1', 'role': 'CASHIER'},
              ],
            },
          });
        }
        if (options.path == '/api/v1/auth/license') {
          return _jsonResponse({
            'ok': true,
            'data': {
              'tenant': {'id': 't-1', 'status': 'ACTIVE'},
              'role': 'CASHIER',
              'canUseApp': true,
              'status': 'ACTIVE',
              'subscription': {
                'id': 'lic-1',
                'endsAt': DateTime.utc(2099).toIso8601String(),
                'plan': {'name': 'Standard', 'maxBranches': 3, 'maxUsers': 10},
              },
            },
          });
        }
        if (options.path == '/api/v1/price-lists') {
          return _jsonResponse({
            'ok': true,
            'data': {
              'priceLists': [
                {
                  'id': 'pl-1',
                  'name': 'Default Retail',
                  'priceType': 'RETAIL',
                  'isDefault': true,
                },
              ],
            },
          });
        }
        if (options.path == '/api/v1/categories') {
          return _jsonResponse({
            'ok': true,
            'data': {'categories': []},
          });
        }
        if (options.path == '/api/v1/customers') {
          return _jsonResponse({
            'ok': true,
            'data': {'customers': []},
          });
        }
        if (options.path == '/api/v1/products') {
          return _jsonResponse({
            'ok': true,
            'data': {
              'products': [
                {
                  'id': 'p-live-1',
                  'sku': 'BEV-001',
                  'name': 'Coca-Cola 330ml',
                  'categoryId': null,
                  'categoryName': 'Beverages',
                  'baseUnitName': 'Can',
                  'trackInventory': true,
                  'stockOnHand': '50.0000',
                  'barcodes': [
                    {'id': 'bc-1', 'barcode': '1001', 'isPrimary': true},
                  ],
                  'units': [
                    {
                      'id': 'pu-1',
                      'unitName': 'Can',
                      'conversionToBase': '1.000000',
                      'isBase': true,
                      'prices': [
                        {
                          'id': 'pp-1',
                          'priceListId': 'pl-1',
                          'priceType': 'RETAIL',
                          'price': '1200.00',
                        },
                      ],
                    },
                  ],
                },
              ],
            },
          });
        }
        if (options.path == '/api/v1/reports/low-stock') {
          return _jsonResponse({
            'ok': true,
            'data': {'items': []},
          });
        }
        if (options.path == '/api/v1/sales' && options.method == 'GET') {
          return _jsonResponse({
            'ok': true,
            'data': {'sales': submittedServerSales},
          });
        }
        if (options.path == '/api/v1/sales' && options.method == 'POST') {
          if (!serverOnline) {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            );
          }
          if (rejectNextSaleStock) {
            rejectNextSaleStock = false;
            return _jsonResponse({
              'ok': false,
              'error': {
                'code': 'INSUFFICIENT_STOCK',
                'message': 'Insufficient stock on server',
              },
            }, statusCode: 409);
          }
          final body = options.data as Map<String, dynamic>;
          final saleJson = {
            'id': body['id'],
            'invoiceNumber': 'INV-SRV-${submittedServerSales.length + 1}',
            'subtotalAmount': '1200.00',
            'discountAmount': '0.00',
            'totalAmount': '1200.00',
            'paidAmount': '1200.00',
            'creditAmount': '0.00',
            'soldAt': DateTime.now().toIso8601String(),
            'branch': {'id': 'b-1', 'code': 'MAIN', 'name': 'Main Counter'},
            'cashierName': 'Live Cashier',
            'priceList': {
              'id': 'pl-1',
              'name': 'Default Retail',
              'priceType': 'RETAIL',
            },
            'items': [
              {
                'id': 'si-1',
                'productId': 'p-live-1',
                'productUnitId': 'pu-1',
                'productName': 'Coca-Cola 330ml',
                'unitName': 'Can',
                'qty': '1',
                'unitPrice': '1200.00',
                'discountAmount': '0.00',
                'lineTotal': '1200.00',
              },
            ],
            'payments': [
              {
                'id': 'pay-1',
                'method': 'CASH',
                'amount': '1200.00',
                'referenceNo': null,
              },
            ],
          };
          submittedServerSales.add(saleJson);
          return _jsonResponse({
            'ok': true,
            'data': {'sale': saleJson},
          }, statusCode: 201);
        }
        return _jsonResponse({
          'ok': false,
          'error': {'message': 'Not found'},
        }, statusCode: 404);
      });

      final api = DioPosApiClient(baseUrl: 'http://localhost:3000', dio: dio);
      final authApi = DioAuthApiClient(
        baseUrl: 'http://localhost:3000',
        dio: dio,
      );
      final platformApi = DioPlatformAccountApiClient(
        baseUrl: 'http://localhost:3000',
        dio: dio,
      );
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            enablePersistenceProvider.overrideWithValue(false),
            appDatabaseProvider.overrideWithValue(db),
            dioPosApiClientProvider.overrideWithValue(api),
            dioAuthApiClientProvider.overrideWithValue(authApi),
            dioPlatformAccountApiClientProvider.overrideWithValue(platformApi),
            autoSyncIntervalProvider.overrideWithValue(null),
            serverPosSyncEnabledProvider.overrideWithValue(true),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Dio creates Future(() => ...) timers internally, so advance FakeAsync while awaiting.
      Future<T> settleAsync<T>(Future<T> future) async {
        var done = false;
        late T result;
        Object? error;
        StackTrace? stackTrace;
        future.then(
          (value) {
            result = value;
            done = true;
          },
          onError: (Object err, StackTrace st) {
            error = err;
            stackTrace = st;
            done = true;
          },
        );
        while (!done) {
          await tester.pump(const Duration(milliseconds: 20));
        }
        if (error != null) {
          Error.throwWithStackTrace(error!, stackTrace!);
        }
        return result;
      }

      final container = ProviderScope.containerOf(
        tester.element(find.byKey(const Key('toggle_server_settings'))),
      );
      await container
          .read(authNotifierProvider.notifier)
          .configureConnection(
            useLiveServer: true,
            serverUrl: 'http://localhost:3000',
          );

      expect(
        await settleAsync(
          container
              .read(authNotifierProvider.notifier)
              .login(email: 'cashier@cornershop.local', password: 'pw'),
        ),
        isTrue,
      );
      await tester.pumpAndSettle();

      serverOnline = false;

      // Open shift before selling
      await settleAsync(
        container
            .read(shiftNotifierProvider.notifier)
            .openShift(openingCash: 10000),
      );
      await tester.pumpAndSettle();

      // 1. Offline sale -> waiting to sync
      expect(
        container.read(cartNotifierProvider.notifier).scanBarcodeOrSku('1001'),
        isNull,
      );
      final offlineReceipt = await settleAsync(
        container
            .read(cartNotifierProvider.notifier)
            .completeSale(
              payments: const [
                PaymentEntry(method: PaymentMethod.cash, amount: 1200),
              ],
            ),
      );
      expect(offlineReceipt, isNotNull);
      expect(offlineReceipt!.syncStatus, SyncStatus.pending);
      await tester.pumpAndSettle();

      var salesState = container.read(salesNotifierProvider);
      expect(salesState.overallStatus, SyncHealthStatus.waiting);
      expect(salesState.pendingSyncCount, 1);
      expect(salesState.isOnline, isFalse);
      expect(find.byKey(const Key('sync_status_pill')), findsNWidgets(2));
      expect(find.text('စောင့်ဆိုင်း (1)'), findsOneWidget);

      // 2. Connectivity returns -> App resume triggers automatic sync -> becomes Synced
      serverOnline = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      salesState = container.read(salesNotifierProvider);
      expect(salesState.overallStatus, SyncHealthStatus.synced);
      expect(salesState.pendingSyncCount, 0);
      expect(salesState.syncedCount, 1);
      expect(salesState.isOnline, isTrue);
      expect(salesState.lastSyncedAt, isNotNull);
      expect(find.text('Sync ပြီး'), findsOneWidget);

      // 3. Another offline sale that gets rejected on sync (INSUFFICIENT_STOCK) -> Needs Attention
      serverOnline = false;
      expect(
        container.read(cartNotifierProvider.notifier).scanBarcodeOrSku('1001'),
        isNull,
      );
      await settleAsync(
        container
            .read(cartNotifierProvider.notifier)
            .completeSale(
              payments: const [
                PaymentEntry(method: PaymentMethod.cash, amount: 1200),
              ],
            ),
      );
      await tester.pumpAndSettle();
      expect(find.text('စောင့်ဆိုင်း (1)'), findsOneWidget);

      serverOnline = true;
      rejectNextSaleStock = true;
      await settleAsync(
        container
            .read(salesNotifierProvider.notifier)
            .probeConnectivityAndAutoSync(),
      );
      await tester.pumpAndSettle();

      salesState = container.read(salesNotifierProvider);
      expect(salesState.overallStatus, SyncHealthStatus.needsAttention);
      expect(salesState.needsAttentionCount, 1);
      expect(find.text('သတိပြုရန် (1)'), findsOneWidget);

      // Open Sync Status Dialog and verify error reason + Retry -> Synced
      await tester.tap(find.byKey(const Key('sync_status_pill')).first);
      await tester.pumpAndSettle();
      expect(find.textContaining('လက်ကျန် Stock မလုံလောက်ပါ'), findsWidgets);

      await tester.tap(find.byKey(const Key('sync_now_button')));
      await tester.pumpAndSettle();
      expect(
        container.read(salesNotifierProvider).overallStatus,
        SyncHealthStatus.synced,
      );
      expect(container.read(salesNotifierProvider).needsAttentionCount, 0);
      await tester.tap(find.byIcon(Icons.close).last);
      await tester.pumpAndSettle();

      // Verify Sales History displays clear Sync summary banner & badges
      await tester.tap(find.byKey(const Key('nav_tab_history')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('history_sync_summary_banner')),
        findsOneWidget,
      );
      expect(find.textContaining('Sync ပြီး: 2'), findsOneWidget);
    },
  );
}
