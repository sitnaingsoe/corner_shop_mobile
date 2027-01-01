import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Drift SQLite database storing offline-first POS catalog, sales, and stock movements.
class AppDatabase extends GeneratedDatabase {
  AppDatabase(super.e);

  factory AppDatabase.inMemory() => AppDatabase(NativeDatabase.memory());

  factory AppDatabase.persistent({String fileName = 'corner_shop_pos.sqlite'}) {
    return AppDatabase(
      LazyDatabase(() async {
        final dir = await getApplicationDocumentsDirectory();
        final file = File(p.join(dir.path, fileName));
        return NativeDatabase.createInBackground(file);
      }),
    );
  }

  /// Opens a database file that belongs to one shop account (tenant).
  /// Each tenant gets its own file so one owner never sees another owner's
  /// products, sales, stock, or shifts on the same device.
  factory AppDatabase.forTenant(String tenantId) {
    if (tenantId.trim().isEmpty) return AppDatabase.persistent();
    return AppDatabase(
      LazyDatabase(() async {
        final dir = await getApplicationDocumentsDirectory();
        final tenantFile = File(
          p.join(dir.path, 'corner_shop_pos_${tenantFileKey(tenantId)}.sqlite'),
        );
        return NativeDatabase.createInBackground(tenantFile);
      }),
    );
  }

  /// Safe, stable file-name part for a tenant id.
  static String tenantFileKey(String tenantId) {
    var hash = 0x811c9dc5;
    for (final unit in tenantId.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    final safe = tenantId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final clipped = safe.length > 32 ? safe.substring(0, 32) : safe;
    return '${clipped}_${hash.toRadixString(16).padLeft(8, '0')}';
  }

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo<Table, dynamic>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA busy_timeout = 5000');
      await customStatement('PRAGMA synchronous = FULL');
      try {
        await customStatement('PRAGMA journal_mode = WAL');
        await customStatement('PRAGMA temp_store = MEMORY');
      } catch (_) {
        // In-memory or restricted SQLite environments keep default journal mode.
      }
      try {
        await customStatement(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_sales_idempotency_key ON sales (idempotency_key)',
        );
      } catch (_) {
        // Existing legacy databases with historical non-unique rows keep operating.
      }
      await _ensureAuditAndStatusSchema();
      await _ensureSaleDeliverySchema();
      await _ensureShiftSchema();
      await _ensureProductVariantSchema();
      await _ensureProductPhotoSchema();
      await _ensureProductArchiveSchema();
      await _ensureProductBusinessMetadataSchema();
      await _ensureCreditSchema();
      await _ensurePurchaseSchema();
      await _ensureShopUnitsSchema();
      await _ensureStockBatchesSchema();
      await _ensurePerformanceIndexes();
    },
    onCreate: (m) async {
      await customStatement('''
            CREATE TABLE IF NOT EXISTS categories (
              id TEXT PRIMARY KEY,
              name TEXT NOT NULL
            );
          ''');
      await customStatement('''
            CREATE TABLE IF NOT EXISTS shop_units (
              name TEXT NOT NULL,
              business_type TEXT NOT NULL,
              is_deleted INTEGER NOT NULL DEFAULT 0,
              created_at TEXT NOT NULL,
              PRIMARY KEY (name, business_type)
            );
          ''');
      await customStatement('''
            CREATE TABLE IF NOT EXISTS price_lists (
              id TEXT PRIMARY KEY,
              name TEXT NOT NULL,
              price_type TEXT NOT NULL,
              is_default INTEGER NOT NULL
            );
          ''');
      await customStatement('''
            CREATE TABLE IF NOT EXISTS customers (
              id TEXT PRIMARY KEY,
              name TEXT NOT NULL,
              phone TEXT,
              credit_balance REAL NOT NULL DEFAULT 0,
              credit_limit REAL NOT NULL DEFAULT 0
            );
          ''');
      await customStatement('''
            CREATE TABLE IF NOT EXISTS products (
              id TEXT PRIMARY KEY,
              sku TEXT NOT NULL UNIQUE,
              name TEXT NOT NULL,
              category_id TEXT,
              base_unit_name TEXT NOT NULL,
              barcodes_json TEXT NOT NULL,
              units_json TEXT NOT NULL,
              stock_on_hand REAL NOT NULL DEFAULT 0,
              cost_price INTEGER NOT NULL DEFAULT 0,
              low_stock_threshold REAL NOT NULL DEFAULT 10,
              track_inventory INTEGER NOT NULL DEFAULT 1,
              visual_key TEXT NOT NULL DEFAULT 'default',
              photo_base64 TEXT,
              variant_group_id TEXT,
              variant_group_name TEXT,
              variant_color TEXT,
              variant_size TEXT,
              variant_flavor TEXT,
              archived_at TEXT,
              brand TEXT,
              warranty_months INTEGER NOT NULL DEFAULT 0,
              dimensions TEXT
            );
          ''');
      await customStatement('''
            CREATE TABLE IF NOT EXISTS sales (
              id TEXT PRIMARY KEY,
              invoice_number TEXT NOT NULL,
              idempotency_key TEXT NOT NULL,
              branch_id TEXT NOT NULL,
              branch_name TEXT NOT NULL,
              branch_code TEXT NOT NULL,
              shop_name TEXT NOT NULL,
              cashier_name TEXT NOT NULL,
              customer_id TEXT,
              customer_name TEXT,
              price_list_id TEXT NOT NULL,
              price_tier TEXT NOT NULL,
              subtotal REAL NOT NULL,
              item_discounts_total REAL NOT NULL,
              order_discount REAL NOT NULL,
              tax_amount REAL NOT NULL DEFAULT 0,
              total_amount REAL NOT NULL,
              paid_amount REAL NOT NULL,
              change_amount REAL NOT NULL,
              items_json TEXT NOT NULL,
              payments_json TEXT NOT NULL,
              sync_status TEXT NOT NULL,
              sync_error TEXT,
              status TEXT NOT NULL DEFAULT 'COMPLETED',
              status_reason TEXT,
              status_updated_at TEXT,
              approved_by_name TEXT,
              shift_id TEXT,
              created_at TEXT NOT NULL
            );
          ''');
      await customStatement('''
            CREATE UNIQUE INDEX IF NOT EXISTS idx_sales_idempotency_key
            ON sales (idempotency_key);
          ''');
      await customStatement('''
            CREATE TABLE IF NOT EXISTS audit_logs (
              id TEXT PRIMARY KEY,
              action TEXT NOT NULL,
              actor_user_id TEXT NOT NULL,
              actor_name TEXT NOT NULL,
              actor_role TEXT NOT NULL,
              approved_by_user_id TEXT,
              approved_by_name TEXT,
              approved_by_role TEXT,
              target_id TEXT,
              amount_mmk INTEGER,
              reason TEXT,
              details TEXT NOT NULL,
              created_at TEXT NOT NULL
            );
          ''');
      await customStatement('''
            CREATE TABLE IF NOT EXISTS stock_movements (
              id TEXT PRIMARY KEY,
              product_id TEXT NOT NULL,
              product_name TEXT NOT NULL,
              sku TEXT NOT NULL,
              base_unit_name TEXT NOT NULL,
              movement_type TEXT NOT NULL,
              qty_change REAL NOT NULL,
              balance_after REAL NOT NULL,
              note TEXT,
              created_by TEXT NOT NULL,
              sync_status TEXT NOT NULL,
              created_at TEXT NOT NULL
            );
          ''');
      await customStatement('''
            CREATE TABLE IF NOT EXISTS held_bills (
              id TEXT PRIMARY KEY,
              label TEXT NOT NULL,
              price_tier TEXT NOT NULL,
              order_discount_mode TEXT NOT NULL DEFAULT 'AMOUNT',
              order_discount_value INTEGER NOT NULL DEFAULT 0,
              order_discount INTEGER NOT NULL DEFAULT 0,
              customer_id TEXT,
              customer_name TEXT NOT NULL DEFAULT '',
              held_by_name TEXT NOT NULL,
              items_json TEXT NOT NULL,
              held_at TEXT NOT NULL
            );
          ''');
      await _ensurePurchaseSchema();
      await _ensureStockBatchesSchema();
    },
  );

  Future<void> _ensureAuditAndStatusSchema() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS audit_logs (
        id TEXT PRIMARY KEY,
        action TEXT NOT NULL,
        actor_user_id TEXT NOT NULL,
        actor_name TEXT NOT NULL,
        actor_role TEXT NOT NULL,
        approved_by_user_id TEXT,
        approved_by_name TEXT,
        approved_by_role TEXT,
        target_id TEXT,
        amount_mmk INTEGER,
        reason TEXT,
        details TEXT NOT NULL,
        created_at TEXT NOT NULL
      );
    ''');
    await customStatement('''
      CREATE TABLE IF NOT EXISTS held_bills (
        id TEXT PRIMARY KEY,
        label TEXT NOT NULL,
        price_tier TEXT NOT NULL,
        order_discount_mode TEXT NOT NULL DEFAULT 'AMOUNT',
        order_discount_value INTEGER NOT NULL DEFAULT 0,
        order_discount INTEGER NOT NULL DEFAULT 0,
        customer_id TEXT,
        customer_name TEXT NOT NULL DEFAULT '',
        held_by_name TEXT NOT NULL,
        items_json TEXT NOT NULL,
        held_at TEXT NOT NULL
      );
    ''');

    final cols = await customSelect('PRAGMA table_info(sales)').get();
    final existing = cols.map((c) => c.read<String>('name')).toSet();
    if (!existing.contains('status')) {
      await customStatement(
        "ALTER TABLE sales ADD COLUMN status TEXT NOT NULL DEFAULT 'COMPLETED'",
      );
    }
    if (!existing.contains('status_reason')) {
      await customStatement('ALTER TABLE sales ADD COLUMN status_reason TEXT');
    }
    if (!existing.contains('status_updated_at')) {
      await customStatement(
        'ALTER TABLE sales ADD COLUMN status_updated_at TEXT',
      );
    }
    if (!existing.contains('approved_by_name')) {
      await customStatement(
        'ALTER TABLE sales ADD COLUMN approved_by_name TEXT',
      );
    }
    if (!existing.contains('shift_id')) {
      await customStatement('ALTER TABLE sales ADD COLUMN shift_id TEXT');
    }
    if (!existing.contains('sync_error')) {
      await customStatement('ALTER TABLE sales ADD COLUMN sync_error TEXT');
    }
  }

  Future<void> _ensureSaleDeliverySchema() async {
    final cols = await customSelect('PRAGMA table_info(sales)').get();
    final existing = cols.map((c) => c.read<String>('name')).toSet();
    if (!existing.contains('delivery_status')) {
      await customStatement('ALTER TABLE sales ADD COLUMN delivery_status TEXT');
    }
    if (!existing.contains('delivery_address')) {
      await customStatement('ALTER TABLE sales ADD COLUMN delivery_address TEXT');
    }
    if (!existing.contains('delivery_date')) {
      await customStatement('ALTER TABLE sales ADD COLUMN delivery_date TEXT');
    }
    if (!existing.contains('delivery_fee')) {
      await customStatement(
        'ALTER TABLE sales ADD COLUMN delivery_fee INTEGER NOT NULL DEFAULT 0',
      );
    }
  }

  Future<void> _ensureShiftSchema() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS shifts (
        id TEXT PRIMARY KEY,
        counter_id TEXT NOT NULL,
        counter_name TEXT NOT NULL,
        shop_name TEXT NOT NULL,
        status TEXT NOT NULL,
        opening_cash INTEGER NOT NULL,
        opened_by_user_id TEXT NOT NULL,
        opened_by_name TEXT NOT NULL,
        opened_at TEXT NOT NULL,
        opening_note TEXT,
        closed_by_user_id TEXT,
        closed_by_name TEXT,
        closed_at TEXT,
        actual_cash INTEGER,
        expected_cash INTEGER,
        variance_amount INTEGER,
        closing_note TEXT,
        z_report_json TEXT
      );
    ''');
    await customStatement('''
      CREATE TABLE IF NOT EXISTS cash_drawer_movements (
        id TEXT PRIMARY KEY,
        shift_id TEXT NOT NULL,
        type TEXT NOT NULL,
        amount INTEGER NOT NULL,
        reason TEXT NOT NULL,
        note TEXT,
        actor_user_id TEXT NOT NULL,
        actor_name TEXT NOT NULL,
        actor_role TEXT NOT NULL,
        created_at TEXT NOT NULL
      );
    ''');
  }

  Future<void> _ensureProductVariantSchema() async {
    final cols = await customSelect('PRAGMA table_info(products)').get();
    final existing = cols.map((c) => c.read<String>('name')).toSet();
    for (final col in [
      'variant_group_id',
      'variant_group_name',
      'variant_color',
      'variant_size',
      'variant_flavor',
    ]) {
      if (!existing.contains(col)) {
        await customStatement('ALTER TABLE products ADD COLUMN $col TEXT');
      }
    }
    if (!existing.contains('cost_price')) {
      await customStatement(
        'ALTER TABLE products ADD COLUMN cost_price INTEGER NOT NULL DEFAULT 0',
      );
    }
  }

  Future<void> _ensureProductPhotoSchema() async {
    final cols = await customSelect('PRAGMA table_info(products)').get();
    if (!cols.any((c) => c.read<String>('name') == 'photo_base64')) {
      await customStatement('ALTER TABLE products ADD COLUMN photo_base64 TEXT');
    }
  }

  Future<void> _ensureProductArchiveSchema() async {
    final cols = await customSelect('PRAGMA table_info(products)').get();
    if (!cols.any((c) => c.read<String>('name') == 'archived_at')) {
      await customStatement('ALTER TABLE products ADD COLUMN archived_at TEXT');
    }
  }

  Future<void> _ensureProductBusinessMetadataSchema() async {
    final cols = await customSelect('PRAGMA table_info(products)').get();
    final existing = cols.map((c) => c.read<String>('name')).toSet();
    if (!existing.contains('brand')) {
      await customStatement('ALTER TABLE products ADD COLUMN brand TEXT');
    }
    if (!existing.contains('warranty_months')) {
      await customStatement(
        'ALTER TABLE products ADD COLUMN warranty_months INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (!existing.contains('dimensions')) {
      await customStatement('ALTER TABLE products ADD COLUMN dimensions TEXT');
    }
  }

  Future<void> _ensureCreditSchema() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS credit_ledger (
        id TEXT PRIMARY KEY,
        customer_id TEXT NOT NULL,
        customer_name TEXT NOT NULL,
        type TEXT NOT NULL,
        amount INTEGER NOT NULL,
        balance_after INTEGER NOT NULL,
        payment_method TEXT,
        reference_no TEXT,
        sale_id TEXT,
        invoice_number TEXT,
        note TEXT,
        actor_user_id TEXT NOT NULL,
        actor_name TEXT NOT NULL,
        created_at TEXT NOT NULL
      );
    ''');
  }

  Future<void> _ensurePurchaseSchema() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS suppliers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT,
        address TEXT,
        note TEXT,
        payable_balance INTEGER NOT NULL DEFAULT 0,
        payment_term_days INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      );
    ''');
    final supCols = await customSelect('PRAGMA table_info(suppliers)').get();
    if (!supCols.any((c) => c.read<String>('name') == 'payment_term_days')) {
      await customStatement(
        'ALTER TABLE suppliers ADD COLUMN payment_term_days INTEGER NOT NULL DEFAULT 0',
      );
    }
    await customStatement('''
      CREATE TABLE IF NOT EXISTS purchase_orders (
        id TEXT PRIMARY KEY,
        po_number TEXT NOT NULL UNIQUE,
        supplier_id TEXT NOT NULL,
        supplier_name TEXT NOT NULL,
        status TEXT NOT NULL,
        items_json TEXT NOT NULL,
        ordered_total_amount INTEGER NOT NULL DEFAULT 0,
        received_amount INTEGER NOT NULL DEFAULT 0,
        paid_amount INTEGER NOT NULL DEFAULT 0,
        note TEXT,
        created_by TEXT NOT NULL,
        created_at TEXT NOT NULL,
        received_at TEXT
      );
    ''');
    await customStatement('''
      CREATE TABLE IF NOT EXISTS supplier_ledger (
        id TEXT PRIMARY KEY,
        supplier_id TEXT NOT NULL,
        supplier_name TEXT NOT NULL,
        type TEXT NOT NULL,
        amount INTEGER NOT NULL,
        balance_after INTEGER NOT NULL,
        payment_method TEXT,
        reference_no TEXT,
        purchase_order_id TEXT,
        po_number TEXT,
        note TEXT,
        actor_user_id TEXT NOT NULL,
        actor_name TEXT NOT NULL,
        created_at TEXT NOT NULL
      );
    ''');
  }

  Future<void> _ensureShopUnitsSchema() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS shop_units (
        name TEXT NOT NULL,
        business_type TEXT NOT NULL,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        PRIMARY KEY (name, business_type)
      );
    ''');
  }

  Future<void> _ensureStockBatchesSchema() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS stock_batches (
        id TEXT PRIMARY KEY,
        product_id TEXT NOT NULL,
        sku TEXT NOT NULL,
        product_name TEXT NOT NULL,
        base_unit_name TEXT NOT NULL,
        batch_no TEXT,
        expiry_date TEXT NOT NULL,
        qty_received REAL NOT NULL,
        qty_remaining REAL NOT NULL,
        source_type TEXT NOT NULL,
        source_ref TEXT,
        created_by TEXT NOT NULL,
        created_at TEXT NOT NULL
      );
    ''');
  }

  /// Creates secondary indexes on frequently filtered and sorted columns so
  /// history, reporting, sync, shift, and ledger queries avoid full-table scans.
  Future<void> _ensurePerformanceIndexes() async {
    const statements = <String>[
      'CREATE INDEX IF NOT EXISTS idx_products_archived_at ON products (archived_at)',
      'CREATE INDEX IF NOT EXISTS idx_products_category_id ON products (category_id)',
      'CREATE INDEX IF NOT EXISTS idx_sales_created_at ON sales (created_at)',
      'CREATE INDEX IF NOT EXISTS idx_sales_sync_status ON sales (sync_status)',
      'CREATE INDEX IF NOT EXISTS idx_sales_branch_created_at ON sales (branch_id, created_at)',
      'CREATE INDEX IF NOT EXISTS idx_sales_shift_id ON sales (shift_id)',
      'CREATE INDEX IF NOT EXISTS idx_sales_customer_id ON sales (customer_id)',
      'CREATE INDEX IF NOT EXISTS idx_stock_movements_product_created ON stock_movements (product_id, created_at)',
      'CREATE INDEX IF NOT EXISTS idx_stock_movements_created_at ON stock_movements (created_at)',
      'CREATE INDEX IF NOT EXISTS idx_stock_batches_product_expiry ON stock_batches (product_id, expiry_date)',
      'CREATE INDEX IF NOT EXISTS idx_stock_batches_expiry_remaining ON stock_batches (expiry_date, qty_remaining)',
      'CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at ON audit_logs (created_at)',
      'CREATE INDEX IF NOT EXISTS idx_shifts_counter_status_opened ON shifts (counter_id, status, opened_at)',
      'CREATE INDEX IF NOT EXISTS idx_cash_drawer_shift_created ON cash_drawer_movements (shift_id, created_at)',
      'CREATE INDEX IF NOT EXISTS idx_cash_drawer_type_created ON cash_drawer_movements (type, created_at)',
      'CREATE INDEX IF NOT EXISTS idx_credit_ledger_customer_created ON credit_ledger (customer_id, created_at)',
      'CREATE INDEX IF NOT EXISTS idx_credit_ledger_created_at ON credit_ledger (created_at)',
      'CREATE INDEX IF NOT EXISTS idx_purchase_orders_supplier_created ON purchase_orders (supplier_id, created_at)',
      'CREATE INDEX IF NOT EXISTS idx_purchase_orders_status ON purchase_orders (status)',
      'CREATE INDEX IF NOT EXISTS idx_supplier_ledger_supplier_created ON supplier_ledger (supplier_id, created_at)',
      'CREATE INDEX IF NOT EXISTS idx_supplier_ledger_created_at ON supplier_ledger (created_at)',
    ];
    for (final sql in statements) {
      await customStatement(sql);
    }
  }
}

/// Summary of the old single-account database left by versions before
/// per-account database files existed.
class LegacyDatabaseReport {
  const LegacyDatabaseReport({
    required this.productCount,
    required this.saleCount,
    required this.shopNames,
    this.userIds = const {},
  });

  final int productCount;
  final int saleCount;

  /// Shop names saved in old sales and shifts rows. A shop name can be the
  /// same for two owners, so it is not proof of ownership by itself.
  final Set<String> shopNames;

  /// User ids saved in old rows (shifts, audit logs, ledgers). Used with the
  /// shop name to verify ownership.
  final Set<String> userIds;

  /// True only when old rows exist and every saved shop name matches [shopName].
  bool belongsToShop(String shopName) {
    final target = _normalize(shopName);
    if (target.isEmpty || shopNames.isEmpty) return false;
    return shopNames.every((name) => _normalize(name) == target);
  }

  /// True when at least one saved user id is a known user of this shop.
  bool hasKnownUser(Set<String> allowedUserIds) {
    final allowed = allowedUserIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    if (allowed.isEmpty || userIds.isEmpty) return false;
    return userIds.any(allowed.contains);
  }

  static String _normalize(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}

/// Result of trying to copy the old single-account database.
enum LegacyMigrationOutcome {
  /// Old data was copied to this account's database file.
  migrated,

  /// Nothing to copy (no old data, already copied, or account file exists).
  notNeeded,

  /// Shop name does not match, or old data belongs to other users.
  unverified,

  /// Shop name matches but user ids cannot prove ownership. The owner must
  /// confirm before the data is copied.
  needsOwnerConfirmation,
}

/// Moves POS data from the old single-account database file to the right
/// account file only after ownership is verified. The old file is kept.
class LegacyDatabaseMigrator {
  static const legacyFileName = 'corner_shop_pos.sqlite';
  static const markerFileName = 'tenant_migration_done.txt';

  /// Reads the old database. Returns null when there is no legacy data,
  /// it was already migrated, or it cannot be read.
  static Future<LegacyDatabaseReport?> inspect() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final legacyFile = File(p.join(dir.path, legacyFileName));
      final marker = File(p.join(dir.path, markerFileName));
      if (!await legacyFile.exists() || await marker.exists()) return null;
      final db = AppDatabase(NativeDatabase(legacyFile, logStatements: false));
      try {
        Future<bool> tableExists(String name) async {
          final rows = await db
              .customSelect(
                "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
                variables: [Variable.withString(name)],
              )
              .get();
          return rows.isNotEmpty;
        }

        Future<int> rowCount(String name) async {
          if (!await tableExists(name)) return 0;
          final rows = await db
              .customSelect('SELECT COUNT(*) AS cnt FROM "$name"')
              .get();
          return rows.first.read<int>('cnt');
        }

        final shopNames = <String>{};
        for (final table in const ['sales', 'shifts']) {
          if (!await tableExists(table)) continue;
          final rows = await db
              .customSelect(
                'SELECT DISTINCT shop_name FROM "$table" '
                "WHERE shop_name IS NOT NULL",
              )
              .get();
          for (final row in rows) {
            final name = row.read<String>('shop_name').trim();
            if (name.isNotEmpty) shopNames.add(name);
          }
        }

        final userIds = <String>{};
        const userColumns = <String, List<String>>{
          'shifts': ['opened_by_user_id', 'closed_by_user_id'],
          'audit_logs': ['actor_user_id', 'approved_by_user_id'],
          'cash_drawer_movements': ['actor_user_id'],
          'credit_ledger': ['actor_user_id'],
          'supplier_ledger': ['actor_user_id'],
        };
        for (final entry in userColumns.entries) {
          if (!await tableExists(entry.key)) continue;
          for (final column in entry.value) {
            final rows = await db
                .customSelect(
                  'SELECT DISTINCT "$column" AS val FROM "${entry.key}" '
                  'WHERE "$column" IS NOT NULL',
                )
                .get();
            for (final row in rows) {
              final id = row.read<String>('val').trim();
              if (id.isNotEmpty) userIds.add(id);
            }
          }
        }

        return LegacyDatabaseReport(
          productCount: await rowCount('products'),
          saleCount: await rowCount('sales'),
          shopNames: shopNames,
          userIds: userIds,
        );
      } finally {
        await db.close();
      }
    } catch (_) {
      return null;
    }
  }

  /// Copies legacy data to this account's file only when ownership is proven.
  ///
  /// A shop name match is not enough because two owners can have the same
  /// shop name. Copy happens automatically only when the shop name matches
  /// and at least one saved user id belongs to a user of this shop. If the
  /// shop name matches but user ids cannot prove ownership, the copy waits
  /// for the owner's explicit confirmation ([confirmOwner] = true).
  static Future<LegacyMigrationOutcome> migrateForSession({
    required String tenantId,
    required String shopName,
    required Set<String> allowedUserIds,
    bool confirmOwner = false,
  }) async {
    try {
      final trimmedTenant = tenantId.trim();
      if (trimmedTenant.isEmpty) return LegacyMigrationOutcome.notNeeded;
      final dir = await getApplicationDocumentsDirectory();
      final legacyFile = File(p.join(dir.path, legacyFileName));
      final marker = File(p.join(dir.path, markerFileName));
      if (!await legacyFile.exists() || await marker.exists()) {
        return LegacyMigrationOutcome.notNeeded;
      }
      final tenantFile = File(
        p.join(
          dir.path,
          'corner_shop_pos_${AppDatabase.tenantFileKey(trimmedTenant)}.sqlite',
        ),
      );
      if (await tenantFile.exists()) return LegacyMigrationOutcome.notNeeded;
      final report = await inspect();
      if (report == null || !report.belongsToShop(shopName)) {
        return LegacyMigrationOutcome.unverified;
      }
      if (!report.hasKnownUser(allowedUserIds) && !confirmOwner) {
        return LegacyMigrationOutcome.needsOwnerConfirmation;
      }
      await legacyFile.copy(tenantFile.path);
      await marker.writeAsString(trimmedTenant, flush: true);
      return LegacyMigrationOutcome.migrated;
    } catch (_) {
      return LegacyMigrationOutcome.unverified;
    }
  }
}
