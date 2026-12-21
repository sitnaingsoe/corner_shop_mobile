import '../../domain/entities/cart_entities.dart';
import '../../domain/entities/inventory_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/product_entities.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/utils/uuid_generator.dart';
import 'dio_api_base.dart';

/// POS data API client (catalog, sales, inventory, reports).
/// Auth and Platform Admin account/license live in separate clients.
class DioPosApiClient extends DioApiBase {
  DioPosApiClient({required super.baseUrl, super.dio});

  Future<bool> checkServerReachable({String? token}) async {
    try {
      await request('GET', '/api/v1/auth/me', token: token);
      return true;
    } on PosException catch (e) {
      if (e.code == 'NETWORK_ERROR') {
        return false;
      }
      // Non-network HTTP responses (e.g., 401/404) confirm the server is reachable.
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<List<PriceListInfo>> fetchPriceLists({
    required String token,
    required String tenantId,
  }) async {
    final data = await request(
      'GET',
      '/api/v1/price-lists',
      token: token,
      tenantId: tenantId,
    );
    final rows = (data['priceLists'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    return rows
        .map(
          (row) => PriceListInfo(
            id: row['id'] as String,
            name: row['name'] as String,
            priceType: (row['priceType'] as String?) == 'WHOLESALE'
                ? PriceTier.wholesale
                : PriceTier.retail,
            isDefault: row['isDefault'] as bool? ?? false,
          ),
        )
        .toList();
  }

  Future<List<Category>> fetchCategories({
    required String token,
    required String tenantId,
  }) async {
    final data = await request(
      'GET',
      '/api/v1/categories',
      token: token,
      tenantId: tenantId,
    );
    final rows = (data['categories'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    return rows
        .map(
          (row) =>
              Category(id: row['id'] as String, name: row['name'] as String),
        )
        .toList();
  }

  Future<List<Product>> fetchProducts({
    required String token,
    required String tenantId,
    required String counterId,
  }) async {
    final data = await request(
      'GET',
      '/api/v1/products',
      token: token,
      tenantId: tenantId,
      counterId: counterId,
    );
    final rows = (data['products'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();

    return rows.map((row) {
      final rawUnits = (row['units'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      final rawBarcodes = (row['barcodes'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();

      final units = rawUnits.map((u) {
        final rawPrices = (u['prices'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
        int? retail;
        int? wholesale;
        for (final p in rawPrices) {
          final type = p['priceType'] as String?;
          final val = _parseMoney(p['price']);
          if (type == 'RETAIL' && retail == null) {
            retail = val;
          } else if (type == 'WHOLESALE' && wholesale == null) {
            wholesale = val;
          }
        }
        final resolvedRetail = retail ?? wholesale ?? 0;
        final resolvedWholesale = wholesale ?? resolvedRetail;

        return ProductUnit(
          id: u['id'] as String,
          unitName: u['unitName'] as String,
          conversionToBase: _toDouble(u['conversionToBase'], fallback: 1),
          isBase: u['isBase'] as bool? ?? false,
          retailPrice: resolvedRetail,
          wholesalePrice: resolvedWholesale,
        );
      }).toList();

      final categoryName = (row['categoryName'] as String? ?? '').toLowerCase();

      return Product(
        id: row['id'] as String,
        sku: row['sku'] as String,
        name: row['name'] as String,
        categoryId: row['categoryId'] as String?,
        baseUnitName: row['baseUnitName'] as String,
        barcodes: rawBarcodes.map((b) => b['barcode'] as String).toList(),
        stockOnHand: _toDouble(row['stockOnHand']),
        trackInventory: row['trackInventory'] as bool? ?? true,
        visualKey: _visualKeyForCategory(categoryName),
        units: units.isNotEmpty
            ? units
            : [
                ProductUnit(
                  id: 'fallback-${row['id']}',
                  unitName: row['baseUnitName'] as String,
                  conversionToBase: 1,
                  isBase: true,
                  retailPrice: 0,
                  wholesalePrice: 0,
                ),
              ],
      );
    }).toList();
  }

  Future<List<Customer>> fetchCustomers({
    required String token,
    required String tenantId,
  }) async {
    final data = await request(
      'GET',
      '/api/v1/customers',
      token: token,
      tenantId: tenantId,
    );
    final rows = (data['customers'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    return rows
        .map(
          (row) => Customer(
            id: row['id'] as String,
            name: row['name'] as String,
            phone: row['phone'] as String?,
            creditBalance: _parseMoney(row['creditBalance']),
            creditLimit: _parseMoney(row['creditLimit']),
          ),
        )
        .toList();
  }

  Future<Customer> createCustomer({
    required String token,
    required String tenantId,
    required String name,
    String? phone,
  }) async {
    final data = await request(
      'POST',
      '/api/v1/customers',
      token: token,
      tenantId: tenantId,
      body: {
        'name': name.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        'creditLimit': 100000,
      },
    );
    final c = data['customer'] as Map<String, dynamic>;
    return Customer(
      id: c['id'] as String,
      name: c['name'] as String,
      phone: c['phone'] as String?,
      creditBalance: _parseMoney(c['creditBalance']),
      creditLimit: _parseMoney(c['creditLimit']),
    );
  }

  Future<SaleReceipt> submitSale({
    required UserSession session,
    required PriceTier priceTier,
    required String priceListId,
    required List<CartLine> items,
    required int orderDiscount,
    required int taxAmount,
    required List<PaymentEntry> payments,
    required int tenderedTotal,
    String? receiptId,
    required String idempotencyKey,
    String? customerId,
    String? customerName,
  }) async {
    final effectiveReceiptId =
        receiptId ??
        (UuidGenerator.isValidUuid(idempotencyKey)
            ? idempotencyKey
            : UuidGenerator.v7());

    final data = await request(
      'POST',
      '/api/v1/sales',
      token: session.token,
      tenantId: session.shop.id,
      counterId: session.counter.id,
      idempotencyKey: idempotencyKey,
      body: {
        'id': effectiveReceiptId,
        'idempotencyKey': idempotencyKey,
        'priceListId': priceListId,
        if (customerId != null && customerId.isNotEmpty)
          'customerId': customerId,
        'discountAmount': '$orderDiscount.00',
        if (taxAmount > 0) 'taxAmount': '$taxAmount.00',
        'items': items
            .map(
              (line) => {
                'productId': line.product.id,
                'productUnitId': line.unit.id,
                'qty': line.qty.toString(),
                'discountAmount': '${line.discountAmount}.00',
              },
            )
            .toList(),
        'payments': payments
            .map(
              (p) => {
                'method': p.method.apiValue,
                'amount': '${p.amount}.00',
                if (p.referenceNo != null && p.referenceNo!.isNotEmpty)
                  'referenceNo': p.referenceNo,
              },
            )
            .toList(),
      },
    );

    final sale = data['sale'] as Map<String, dynamic>;
    return _parseSaleReceipt(
      sale,
      shopName: session.shop.name,
      fallbackCounter: session.counter,
      fallbackCashier: session.fullName,
      fallbackTier: priceTier,
      tenderedTotal: tenderedTotal,
      fallbackCustomerName: customerName,
      fallbackTaxAmount: taxAmount,
    );
  }

  Future<List<SaleReceipt>> fetchSalesHistory({
    required UserSession session,
  }) async {
    final data = await request(
      'GET',
      '/api/v1/sales',
      token: session.token,
      tenantId: session.shop.id,
      counterId: session.counter.id,
      query: {'limit': '50'},
    );
    final rows = (data['sales'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    return rows
        .map(
          (sale) => _parseSaleReceipt(
            sale,
            shopName: session.shop.name,
            fallbackCounter: session.counter,
            fallbackCashier: session.fullName,
            fallbackTier: PriceTier.retail,
          ),
        )
        .toList();
  }

  Future<InventorySnapshot> fetchInventory({
    required String token,
    required String tenantId,
    required String counterId,
  }) async {
    final data = await request(
      'GET',
      '/api/v1/inventory',
      token: token,
      tenantId: tenantId,
      counterId: counterId,
    );

    final rawItems = (data['inventory'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    final rawMoves = (data['recentMovements'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();

    return InventorySnapshot(
      items: rawItems
          .map(
            (row) => InventoryItem(
              productId: row['productId'] as String,
              sku: row['sku'] as String,
              name: row['name'] as String,
              baseUnitName: row['baseUnitName'] as String,
              qtyOnHand: _toDouble(row['qtyOnHand']),
              lowStockThreshold: _toDouble(row['lowStockThreshold']),
            ),
          )
          .toList(),
      recentMovements: rawMoves
          .map(
            (m) => StockMovement(
              id: m['id'] as String,
              productName: m['productName'] as String,
              sku: m['sku'] as String,
              baseUnitName: m['baseUnitName'] as String,
              movementType: m['movementType'] as String,
              qtyChange: _toDouble(m['qtyChange']),
              balanceAfter: _toDouble(m['balanceAfter']),
              note: m['note'] as String?,
              createdBy: m['createdBy'] as String,
              createdAt:
                  DateTime.tryParse(m['createdAt'] as String? ?? '')
                      ?.toLocal() ??
                  DateTime.now(),
            ),
          )
          .toList(),
    );
  }

  Future<void> adjustInventory({
    required String token,
    required String tenantId,
    required String counterId,
    required String productId,
    required StockAdjustmentType movementType,
    required double qtyChange,
    String? note,
  }) async {
    await request(
      'POST',
      '/api/v1/inventory/adjustments',
      token: token,
      tenantId: tenantId,
      counterId: counterId,
      body: {
        'productId': productId,
        'movementType': movementType.apiValue,
        'qtyChange': qtyChange,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
  }

  Future<void> createProduct({
    required String token,
    required String tenantId,
    required String counterId,
    required CreateProductInput input,
  }) async {
    await request(
      'POST',
      '/api/v1/products',
      token: token,
      tenantId: tenantId,
      counterId: counterId,
      body: {
        'sku': input.sku.trim(),
        'name': input.name.trim(),
        'baseUnitName': input.baseUnitName.trim(),
        'costPrice': input.costPrice,
        'retailPrice': input.retailPrice,
        if (input.wholesalePrice != null)
          'wholesalePrice': input.wholesalePrice,
        if (input.categoryId != null) 'categoryId': input.categoryId,
        if (input.barcode != null && input.barcode!.trim().isNotEmpty)
          'barcode': input.barcode!.trim(),
        'initialStock': input.initialStock,
        'lowStockThreshold': input.lowStockThreshold,
      },
    );
  }

  Future<DailySalesSummary> fetchDailySummary({
    required String token,
    required String tenantId,
    required String counterId,
  }) async {
    final data = await request(
      'GET',
      '/api/v1/reports/summary',
      token: token,
      tenantId: tenantId,
      counterId: counterId,
    );
    final s = data['summary'] as Map<String, dynamic>;
    return DailySalesSummary(
      saleCount: (s['saleCount'] as num?)?.toInt() ?? 0,
      subtotalAmount: _parseMoney(s['subtotalAmount']),
      discountAmount: _parseMoney(s['discountAmount']),
      totalAmount: _parseMoney(s['totalAmount']),
      paidAmount: _parseMoney(s['paidAmount']),
      creditAmount: _parseMoney(s['creditAmount']),
    );
  }

  Future<List<LowStockItem>> fetchLowStockItems({
    required String token,
    required String tenantId,
    required String counterId,
  }) async {
    final data = await request(
      'GET',
      '/api/v1/reports/low-stock',
      token: token,
      tenantId: tenantId,
      counterId: counterId,
    );
    final rows = (data['items'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    return rows
        .map(
          (row) => LowStockItem(
            counterId: row['branchId'] as String,
            productId: row['productId'] as String,
            sku: row['sku'] as String,
            name: row['name'] as String,
            qtyOnHand: _toDouble(row['qtyOnHand']),
            lowStockThreshold: _toDouble(row['lowStockThreshold']),
          ),
        )
        .toList();
  }

  SaleReceipt _parseSaleReceipt(
    Map<String, dynamic> sale, {
    required String shopName,
    required CounterInfo fallbackCounter,
    required String fallbackCashier,
    required PriceTier fallbackTier,
    int? tenderedTotal,
    String? fallbackCustomerName,
    int fallbackTaxAmount = 0,
  }) {
    final branchMap = sale['branch'] as Map<String, dynamic>?;
    final priceListMap = sale['priceList'] as Map<String, dynamic>?;
    final rawItems = (sale['items'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    final rawPayments = (sale['payments'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();

    final totalAmount = _parseMoney(sale['totalAmount']);
    final paid =
        tenderedTotal ??
        (_parseMoney(sale['paidAmount']) + _parseMoney(sale['creditAmount']));
    final lines = rawItems
        .map(
          (i) => ReceiptLine(
            productId: i['productId'] as String,
            productName:
                (i['productName'] ?? i['productNameSnapshot']) as String,
            unitName: (i['unitName'] ?? i['unitNameSnapshot']) as String,
            qty: _toDouble(i['qty']),
            unitPrice: _parseMoney(i['unitPrice'] ?? i['unitPriceSnapshot']),
            discountAmount: _parseMoney(i['discountAmount']),
            lineTotal: _parseMoney(i['lineTotal']),
          ),
        )
        .toList();
    final itemDiscountsTotal = lines.fold<int>(
      0,
      (sum, l) => sum + l.discountAmount,
    );
    final parsedPayments = rawPayments
        .map(
          (p) => PaymentEntry(
            method: PaymentMethod.fromApi(p['method'] as String? ?? 'CASH'),
            amount: _parseMoney(p['amount']),
            referenceNo: p['referenceNo'] as String?,
          ),
        )
        .toList();
    final hasCashPayment = parsedPayments.any(
      (p) => p.method == PaymentMethod.cash,
    );
    final nonCashPaid = parsedPayments
        .where((p) => p.method != PaymentMethod.cash)
        .fold<int>(0, (sum, p) => sum + p.amount);
    final cashTendered = (paid - nonCashPaid).clamp(0, paid);
    final changeAmount = hasCashPayment && cashTendered > 0
        ? (paid - totalAmount).clamp(0, cashTendered)
        : 0;

    return SaleReceipt(
      id: sale['id'] as String,
      invoiceNumber: sale['invoiceNumber'] as String,
      shopName: shopName,
      counterName: branchMap?['name'] as String? ?? fallbackCounter.name,
      counterCode: branchMap?['code'] as String? ?? fallbackCounter.code,
      cashierName: sale['cashierName'] as String? ?? fallbackCashier,
      customerName:
          sale['customerName'] as String? ??
          (fallbackCustomerName?.trim().isEmpty == true
              ? null
              : fallbackCustomerName?.trim()),
      priceTier: (priceListMap?['priceType'] as String?) == 'WHOLESALE'
          ? PriceTier.wholesale
          : fallbackTier,
      subtotal: _parseMoney(sale['subtotalAmount']),
      itemDiscountsTotal: itemDiscountsTotal,
      orderDiscount: _parseMoney(sale['discountAmount']),
      taxAmount: _parseMoney(sale['taxAmount'], fallback: fallbackTaxAmount),
      totalAmount: totalAmount,
      paidAmount: paid,
      changeAmount: changeAmount,
      createdAt:
          DateTime.tryParse(sale['soldAt'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      items: lines,
      payments: parsedPayments,
      syncStatus: SyncStatus.synced,
    );
  }

  static int _parseMoney(dynamic value, {int fallback = 0}) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is num) return value.round();
    final raw = value.toString().trim();
    if (raw.isEmpty) return fallback;
    final direct = int.tryParse(raw);
    if (direct != null) return direct;
    final parts = raw.split('.');
    final whole = int.tryParse(parts.first);
    if (whole == null) return fallback;
    if (parts.length > 1 && parts[1].isNotEmpty) {
      final firstFracDigit = parts[1].codeUnitAt(0) - 48;
      if (firstFracDigit >= 5 && firstFracDigit <= 9) {
        return whole >= 0 ? whole + 1 : whole - 1;
      }
    }
    return whole;
  }

  static double _toDouble(dynamic value, {double fallback = 0}) {
    if (value == null) return fallback;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? fallback;
  }

  static String _visualKeyForCategory(String categoryName) {
    if (categoryName.contains('bev') || categoryName.contains('drink')) {
      return 'beverages_blue';
    }
    if (categoryName.contains('snack')) return 'snacks_orange';
    if (categoryName.contains('dairy') || categoryName.contains('bakery')) {
      return 'dairy_blue';
    }
    if (categoryName.contains('house')) return 'household_lime';
    if (categoryName.contains('personal')) return 'personal_red';
    return 'default';
  }
}
