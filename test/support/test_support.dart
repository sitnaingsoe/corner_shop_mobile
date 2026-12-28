// ignore_for_file: prefer_initializing_formals

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:corner_shop_mobile/data/local/app_database.dart';
import 'package:corner_shop_mobile/data/local/pos_local_datasource.dart';
import 'package:corner_shop_mobile/domain/entities/account_entities.dart';
import 'package:corner_shop_mobile/domain/entities/pos_enums.dart';
import 'package:corner_shop_mobile/domain/entities/product_entities.dart';
import 'package:corner_shop_mobile/domain/entities/purchase_entities.dart';
import 'package:corner_shop_mobile/domain/entities/shop_entities.dart';
import 'package:corner_shop_mobile/domain/errors/pos_failure.dart';
import 'package:corner_shop_mobile/domain/repositories/auth_repository.dart';
import 'package:corner_shop_mobile/domain/repositories/platform_account_repository.dart';
import 'package:corner_shop_mobile/presentation/providers/di_providers.dart';

/// Test-only fixtures. The app no longer bundles demo seed data or demo login
/// accounts; tests use these fixtures with a fake auth repository.

class DemoSeedData {
  static const demoShop = DemoAccountData.demoShop;

  static const demoCounter = DemoAccountData.demoCounter;

  static const demoPriceLists = <PriceListInfo>[
    PriceListInfo(
      id: 'pl-retail',
      name: 'Default Retail',
      priceType: PriceTier.retail,
      isDefault: true,
    ),
    PriceListInfo(
      id: 'pl-wholesale',
      name: 'Default Wholesale',
      priceType: PriceTier.wholesale,
      isDefault: false,
    ),
  ];

  static const demoCategories = <Category>[
    Category(id: 'cat-beverages', name: 'အချိုရည်များ'),
    Category(id: 'cat-snacks', name: 'မုန့်နှင့်စားစရာ'),
    Category(id: 'cat-dairy', name: 'နို့ထွက်နှင့်မုန့်ဖုတ်'),
    Category(id: 'cat-household', name: 'အိမ်သုံးပစ္စည်း'),
    Category(id: 'cat-personal', name: 'တစ်ကိုယ်ရေသုံး'),
  ];

  static const demoCustomers = <Customer>[
    Customer(
      id: 'cust-walkin',
      name: 'Walk-in Customer',
      phone: '+95911111111',
      creditLimit: 0,
    ),
    Customer(
      id: 'cust-komin',
      name: 'ကိုမင်း (အမြဲတမ်းဝယ်သူ)',
      phone: '+95944444444',
      creditBalance: 5000,
      creditLimit: 100000,
    ),
  ];

  static final demoSuppliers = <Supplier>[
    Supplier(
      id: 'sup-shweman',
      name: 'ရွှေမန်း ဖြန့်ချိရေး (Beverages & Snacks)',
      phone: '+95977711122',
      address: 'ဘုရင့်နောင်ပွဲရုံ၊ ရန်ကုန်',
      note: 'Coca-Cola, Royal-D, Lay’s ပင်မဖြန့်ချိသူ',
      payableBalance: 0,
      createdAt: DateTime(2026, 12, 1),
    ),
    Supplier(
      id: 'sup-myanmargoods',
      name: 'မြန်မာကုန်စုံ လက်ကား',
      phone: '+95977733344',
      address: 'သိမ်ကြီးဈေး၊ ရန်ကုန်',
      note: 'အိမ်သုံးနှင့် တစ်ကိုယ်ရေသုံးပစ္စည်းများ',
      payableBalance: 0,
      createdAt: DateTime(2026, 12, 1),
    ),
    Supplier(
      id: 'sup-dairyfresh',
      name: 'Fresh Dairy & Bakery Co.',
      phone: '+95977755566',
      address: 'လှိုင်သာယာစက်မှုဇုန်',
      note: 'နို့ထွက်ပစ္စည်းနှင့် ပေါင်မုန့်',
      payableBalance: 0,
      createdAt: DateTime(2026, 12, 1),
    ),
  ];

  static const demoProducts = <Product>[
    Product(
      id: 'prod-coke-can',
      sku: 'BEV-001',
      name: 'Coca-Cola 330ml ဘူး',
      categoryId: 'cat-beverages',
      baseUnitName: 'ဘူး',
      barcodes: ['1001', '8851959132012'],
      stockOnHand: 120,
      costPrice: 900,
      visualKey: 'beverages_red',
      units: [
        ProductUnit(
          id: 'u-coke-can',
          unitName: 'ဘူး',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 1200,
          wholesalePrice: 1100,
        ),
        ProductUnit(
          id: 'u-coke-pack',
          unitName: 'တွဲ (၆)',
          conversionToBase: 6,
          isBase: false,
          retailPrice: 6800,
          wholesalePrice: 6200,
        ),
        ProductUnit(
          id: 'u-coke-case',
          unitName: 'ဖာ (၂၄)',
          conversionToBase: 24,
          isBase: false,
          retailPrice: 26000,
          wholesalePrice: 24000,
        ),
      ],
    ),
    Product(
      id: 'prod-water-1l',
      sku: 'BEV-002',
      name: 'Alpine သောက်ရေသန့် 1L',
      categoryId: 'cat-beverages',
      baseUnitName: 'ပုလင်း',
      barcodes: ['1002', '8885001010012'],
      stockOnHand: 96,
      costPrice: 500,
      visualKey: 'beverages_blue',
      units: [
        ProductUnit(
          id: 'u-water-1l',
          unitName: 'ပုလင်း',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 700,
          wholesalePrice: 600,
        ),
        ProductUnit(
          id: 'u-water-case',
          unitName: 'ဖာ (၁၂)',
          conversionToBase: 12,
          isBase: false,
          retailPrice: 7800,
          wholesalePrice: 6800,
        ),
      ],
    ),
    Product(
      id: 'prod-coffee-mix',
      sku: 'BEV-003',
      name: 'Sunday 3-in-1 ကော်ဖီ (၃၀ ထုပ်)',
      categoryId: 'cat-beverages',
      baseUnitName: 'ထုပ်ကြီး',
      barcodes: ['1003', '8886002020031'],
      stockOnHand: 64,
      costPrice: 6200,
      visualKey: 'beverages_brown',
      units: [
        ProductUnit(
          id: 'u-coffee-pack',
          unitName: 'ထုပ်ကြီး',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 7500,
          wholesalePrice: 6900,
        ),
      ],
    ),
    Product(
      id: 'prod-royal-d',
      sku: 'BEV-004',
      name: 'Royal-D အားဖြည့်အချိုရည်',
      categoryId: 'cat-beverages',
      baseUnitName: 'ပုလင်း',
      barcodes: ['1004', '8851234567890'],
      stockOnHand: 75,
      costPrice: 750,
      visualKey: 'beverages_amber',
      units: [
        ProductUnit(
          id: 'u-royald-single',
          unitName: 'ပုလင်း',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 1000,
          wholesalePrice: 880,
        ),
        ProductUnit(
          id: 'u-royald-box',
          unitName: 'ဘူး (၁၀)',
          conversionToBase: 10,
          isBase: false,
          retailPrice: 9500,
          wholesalePrice: 8500,
        ),
      ],
    ),
    Product(
      id: 'prod-chips-lays',
      sku: 'SNK-001',
      name: 'Lay’s အာလူးကြော် 50g',
      categoryId: 'cat-snacks',
      baseUnitName: 'ထုပ်',
      barcodes: ['2001', '8850718801234'],
      stockOnHand: 48,
      costPrice: 1150,
      visualKey: 'snacks_gold',
      units: [
        ProductUnit(
          id: 'u-lays-bag',
          unitName: 'ထုပ်',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 1500,
          wholesalePrice: 1350,
        ),
      ],
    ),
    Product(
      id: 'prod-mama-noodle',
      sku: 'SNK-002',
      name: 'MAMA ကြက်သားခေါက်ဆွဲခြောက်',
      categoryId: 'cat-snacks',
      baseUnitName: 'ထုပ်',
      barcodes: ['2002', '8850987654321'],
      stockOnHand: 150,
      costPrice: 500,
      visualKey: 'snacks_orange',
      units: [
        ProductUnit(
          id: 'u-mama-pack',
          unitName: 'ထုပ်',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 650,
          wholesalePrice: 580,
        ),
        ProductUnit(
          id: 'u-mama-box',
          unitName: 'ဖာ (၃၀)',
          conversionToBase: 30,
          isBase: false,
          retailPrice: 18500,
          wholesalePrice: 17000,
        ),
      ],
    ),
    Product(
      id: 'prod-oreo',
      sku: 'SNK-003',
      name: 'Oreo ချောကလက်မုန့်',
      categoryId: 'cat-snacks',
      baseUnitName: 'ထုပ်',
      barcodes: ['2003'],
      stockOnHand: 38,
      costPrice: 1400,
      visualKey: 'snacks_indigo',
      units: [
        ProductUnit(
          id: 'u-oreo-pack',
          unitName: 'ထုပ်',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 1800,
          wholesalePrice: 1650,
        ),
      ],
    ),
    Product(
      id: 'prod-sunflower-seed',
      sku: 'SNK-004',
      name: 'နေကြာစေ့ 150g',
      categoryId: 'cat-snacks',
      baseUnitName: 'ထုပ်',
      barcodes: ['2004'],
      stockOnHand: 22,
      costPrice: 1700,
      visualKey: 'snacks_teal',
      units: [
        ProductUnit(
          id: 'u-seed-pack',
          unitName: 'ထုပ်',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 2200,
          wholesalePrice: 1950,
        ),
      ],
    ),
    Product(
      id: 'prod-milk-1l',
      sku: 'DRY-001',
      name: 'Dutch Mill နွားနို့ 1L',
      categoryId: 'cat-dairy',
      baseUnitName: 'ဘူး',
      barcodes: ['3001'],
      stockOnHand: 8,
      costPrice: 3800,
      visualKey: 'dairy_blue',
      units: [
        ProductUnit(
          id: 'u-milk-box',
          unitName: 'ဘူး',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 4500,
          wholesalePrice: 4200,
        ),
      ],
    ),
    Product(
      id: 'prod-white-bread',
      sku: 'DRY-002',
      name: 'ပေါင်မုန့်ဖြူ (အလုံးကြီး)',
      categoryId: 'cat-dairy',
      baseUnitName: 'ထုပ်',
      barcodes: ['3002'],
      stockOnHand: 6,
      costPrice: 1900,
      visualKey: 'dairy_brown',
      units: [
        ProductUnit(
          id: 'u-bread-loaf',
          unitName: 'ထုပ်',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 2500,
          wholesalePrice: 2250,
        ),
      ],
    ),
    Product(
      id: 'prod-dish-soap',
      sku: 'HSH-001',
      name: 'Sunlight ပန်းကန်ဆေးဆပ်ပြာ 400ml',
      categoryId: 'cat-household',
      baseUnitName: 'ပုလင်း',
      barcodes: ['4001'],
      stockOnHand: 30,
      costPrice: 2500,
      visualKey: 'household_lime',
      units: [
        ProductUnit(
          id: 'u-sunlight-btl',
          unitName: 'ပုလင်း',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 3200,
          wholesalePrice: 2950,
        ),
      ],
    ),
    Product(
      id: 'prod-tissue-box',
      sku: 'HSH-002',
      name: 'တစ်ရှူးဘူး (Facial Tissue)',
      categoryId: 'cat-household',
      baseUnitName: 'ဘူး',
      barcodes: ['4002'],
      stockOnHand: 42,
      costPrice: 1500,
      visualKey: 'household_cyan',
      units: [
        ProductUnit(
          id: 'u-tissue-box',
          unitName: 'ဘူး',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 2000,
          wholesalePrice: 1800,
        ),
      ],
    ),
    Product(
      id: 'prod-detergent',
      sku: 'HSH-003',
      name: 'Breeze အဝတ်လျှော်ဆပ်ပြာမှုန့် 700g',
      categoryId: 'cat-household',
      baseUnitName: 'ထုပ်',
      barcodes: ['4003'],
      stockOnHand: 26,
      costPrice: 3900,
      visualKey: 'household_purple',
      units: [
        ProductUnit(
          id: 'u-breeze-pack',
          unitName: 'ထုပ်',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 4800,
          wholesalePrice: 4400,
        ),
      ],
    ),
    Product(
      id: 'prod-toothpaste',
      sku: 'PER-001',
      name: 'Colgate သွားတိုက်ဆေး 150g',
      categoryId: 'cat-personal',
      baseUnitName: 'ဘူး',
      barcodes: ['5001'],
      stockOnHand: 35,
      costPrice: 2800,
      visualKey: 'personal_red',
      units: [
        ProductUnit(
          id: 'u-colgate-tube',
          unitName: 'ဘူး',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 3600,
          wholesalePrice: 3300,
        ),
      ],
    ),
    Product(
      id: 'prod-polo-red-m',
      sku: 'CLO-001-RED-M',
      name: 'Polo တီရှပ် (အနီ • M)',
      categoryId: 'cat-personal',
      baseUnitName: 'ထည်',
      barcodes: ['6001'],
      stockOnHand: 15,
      costPrice: 6200,
      visualKey: 'personal_red',
      variant: ProductVariantInfo(
        groupId: 'grp-polo-tee',
        groupName: 'Polo တီရှပ် (Cotton)',
        color: 'အနီ',
        size: 'M',
      ),
      units: [
        ProductUnit(
          id: 'u-polo-red-m',
          unitName: 'ထည်',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 8500,
          wholesalePrice: 7800,
        ),
      ],
    ),
    Product(
      id: 'prod-polo-blk-l',
      sku: 'CLO-001-BLK-L',
      name: 'Polo တီရှပ် (အနက် • L)',
      categoryId: 'cat-personal',
      baseUnitName: 'ထည်',
      barcodes: ['6002'],
      stockOnHand: 12,
      costPrice: 6500,
      visualKey: 'personal_red',
      variant: ProductVariantInfo(
        groupId: 'grp-polo-tee',
        groupName: 'Polo တီရှပ် (Cotton)',
        color: 'အနက်',
        size: 'L',
      ),
      units: [
        ProductUnit(
          id: 'u-polo-blk-l',
          unitName: 'ထည်',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 9000,
          wholesalePrice: 8200,
        ),
      ],
    ),
    Product(
      id: 'prod-oishi-lemon',
      sku: 'BEV-005-LEM',
      name: 'Oishi လက်ဖက်ရည် 350ml (သံပရာ)',
      categoryId: 'cat-beverages',
      baseUnitName: 'ပုလင်း',
      barcodes: ['6003'],
      stockOnHand: 24,
      costPrice: 950,
      visualKey: 'beverages_amber',
      variant: ProductVariantInfo(
        groupId: 'grp-oishi-tea',
        groupName: 'Oishi လက်ဖက်ရည် 350ml',
        flavor: 'သံပရာ',
      ),
      units: [
        ProductUnit(
          id: 'u-oishi-lem',
          unitName: 'ပုလင်း',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 1300,
          wholesalePrice: 1150,
        ),
      ],
    ),
    Product(
      id: 'prod-oishi-honey',
      sku: 'BEV-005-HON',
      name: 'Oishi လက်ဖက်ရည် 350ml (ပျားရည်)',
      categoryId: 'cat-beverages',
      baseUnitName: 'ပုလင်း',
      barcodes: ['6004'],
      stockOnHand: 20,
      costPrice: 950,
      visualKey: 'beverages_amber',
      variant: ProductVariantInfo(
        groupId: 'grp-oishi-tea',
        groupName: 'Oishi လက်ဖက်ရည် 350ml',
        flavor: 'ပျားရည်',
      ),
      units: [
        ProductUnit(
          id: 'u-oishi-hon',
          unitName: 'ပုလင်း',
          conversionToBase: 1,
          isBase: true,
          retailPrice: 1300,
          wholesalePrice: 1150,
        ),
      ],
    ),
  ];
}

class DemoAccountData {
  static const demoShop = ShopInfo(
    id: 'tenant-demo-001',
    name: 'Corner Shop နမူနာဆိုင်',
    slug: 'demo-corner-shop',
    currencyCode: 'MMK',
    phone: '+95900000000',
    address: 'ရန်ကုန်မြို့',
  );

  static const demoCounter = CounterInfo(
    id: 'branch-main-001',
    code: 'MAIN',
    name: 'ပင်မကောင်တာ',
    phone: '+95900000001',
    address: 'ပင်မလမ်း၊ ရန်ကုန်',
    allowNegativeStock: false,
  );

  static const demoStaff = <StaffMember>[
    StaffMember(
      userId: 'user-cashier-001',
      email: 'cashier@cornershop.local',
      fullName: 'ပင်မငွေကိုင်',
      role: UserRole.cashier,
      pin: '1111',
      token: 'mock-token-cashier',
    ),
    StaffMember(
      userId: 'user-manager-001',
      email: 'manager@cornershop.local',
      fullName: 'ဆိုင်မန်နေဂျာ',
      role: UserRole.branchManager,
      pin: '2222',
      token: 'mock-token-manager',
    ),
    StaffMember(
      userId: 'user-owner-001',
      email: 'owner@cornershop.local',
      fullName: 'ဆိုင်ပိုင်ရှင်',
      role: UserRole.owner,
      pin: '9999',
      token: 'mock-token-owner',
    ),
    StaffMember(
      userId: 'user-inventory-001',
      email: 'stock@cornershop.local',
      fullName: 'ကုန်ပစ္စည်းဝန်ထမ်း',
      role: UserRole.inventoryStaff,
      pin: '3333',
      token: 'mock-token-inventory',
    ),
  ];

  static const demoLicense = ShopLicense(
    id: 'lic-demo-001',
    tenantId: 'tenant-demo-001',
    planName: 'Test Plan',
    status: LicenseStatus.active,
    maxCounters: 1,
    maxStaff: 10,
  );

  static const demoAccount = PlatformAccount(
    userId: 'user-owner-001',
    email: 'owner@cornershop.local',
    fullName: 'ဆိုင်ပိုင်ရှင်',
    role: UserRole.owner,
  );

  static const _demoPasswords = <String, String>{
    'cashier@cornershop.local': 'Cashier@12345',
    'manager@cornershop.local': 'Manager@12345',
    'owner@cornershop.local': 'Owner@12345',
  };

  static UserSession? authenticate({
    required String email,
    required String password,
  }) {
    final normalizedEmail = email.trim().toLowerCase();
    for (final staff in demoStaff) {
      if (staff.email.toLowerCase() != normalizedEmail) continue;
      if (_demoPasswords[staff.email.toLowerCase()] != password) continue;
      return sessionFor(staff);
    }
    return null;
  }

  static UserSession sessionFor(StaffMember staff) {
    return UserSession(
      userId: staff.userId,
      email: staff.email,
      fullName: staff.fullName,
      role: staff.role,
      token: staff.token,
      shop: demoShop,
      counter: demoCounter,
    );
  }
}

/// Fake live auth repository for tests. It accepts the test account fixtures
/// and seeds the catalog into the test database before a session is activated.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({required AppDatabase Function() database})
    : _database = database;

  final AppDatabase Function() _database;

  @override
  Future<bool> hasSavedSession() async => false;

  @override
  Future<UserSession> login({
    required String email,
    required String password,
  }) async {
    final session = DemoAccountData.authenticate(
      email: email,
      password: password,
    );
    if (session == null) {
      throw const PosException('အီးမေးလ် သို့မဟုတ် စကားဝှက် မှားယွင်းနေပါသည်။');
    }
    await seedTestCatalog(_database());
    return session;
  }

  @override
  Future<UserSession> loginWithPin({
    required String pin,
    UserSession? currentSession,
  }) async {
    final matched = DemoAccountData.demoStaff.where((s) => s.pin == pin.trim());
    if (matched.isEmpty) {
      throw const PosException('PIN နံပါတ် မှားယွင်းနေပါသည်။');
    }
    await seedTestCatalog(_database());
    final staff = matched.first;
    final base = DemoAccountData.sessionFor(staff);
    return UserSession(
      userId: base.userId,
      email: base.email,
      fullName: base.fullName,
      role: base.role,
      token: base.token,
      shop: currentSession?.shop ?? base.shop,
      counter: currentSession?.counter ?? base.counter,
    );
  }

  @override
  Future<StaffMember> verifyManagerPin({required String pin}) async {
    final matched = DemoAccountData.demoStaff.where((s) => s.pin == pin.trim());
    if (matched.isEmpty) {
      throw const PosException('Manager PIN မှားယွင်းနေပါသည်။');
    }
    final staff = matched.first;
    if (!staff.role.isManagerOrOwner) {
      throw const PosException(
        'ဤလုပ်ဆောင်ချက်အတွက် Manager သို့မဟုတ် Owner PIN လိုအပ်ပါသည်။',
      );
    }
    return staff;
  }

  @override
  Future<List<StaffMember>> getStaffDirectory() async =>
      DemoAccountData.demoStaff;

  @override
  Future<UserSession> restoreSession() async {
    throw const PosException('No saved session.');
  }

  @override
  Future<void> logout() async {}
}

/// Fake account/license repository that always reports an active account.
class FakePlatformAccountRepository implements PlatformAccountRepository {
  PlatformAccount account = DemoAccountData.demoAccount;
  ShopLicense license = DemoAccountData.demoLicense;
  DateTime? _lastVerifiedAt;

  @override
  Future<PlatformAccount> fetchAccount({
    required String token,
    required String tenantId,
  }) async => account;

  @override
  Future<ShopLicense> fetchLicense({
    required String token,
    required String tenantId,
  }) async => license;

  @override
  Future<PlatformAccount?> getCachedAccount() async => account;

  @override
  Future<ShopLicense?> getCachedLicense() async => license;

  @override
  Future<DateTime?> getLastVerifiedAt() async => _lastVerifiedAt;

  @override
  Future<void> saveLastVerifiedAt(DateTime? verifiedAt) async {
    _lastVerifiedAt = verifiedAt;
  }

  @override
  Future<void> clearCache() async {}
}

/// Seeds the test catalog (products, customers, suppliers) into [db] if empty.
Future<void> seedTestCatalog(AppDatabase db) async {
  final ds = PosLocalDataSource(db);
  final existingProducts = await ds.getProducts();
  if (existingProducts.isEmpty) {
    await ds.replaceCatalog(
      priceLists: DemoSeedData.demoPriceLists,
      categories: DemoSeedData.demoCategories,
      products: DemoSeedData.demoProducts.reversed.toList(),
      customers: DemoSeedData.demoCustomers,
    );
  }
  final supplierRows = await db
      .customSelect('SELECT COUNT(*) AS cnt FROM suppliers')
      .get();
  if (supplierRows.first.read<int>('cnt') == 0) {
    for (final s in DemoSeedData.demoSuppliers) {
      await db.customStatement(
        '''
        INSERT INTO suppliers (
          id, name, phone, address, note, payable_balance, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          s.id,
          s.name,
          s.phone,
          s.address,
          s.note,
          s.payableBalance,
          s.createdAt.toIso8601String(),
        ],
      );
    }
  }
}

/// Overrides for tests that let the app create its own in-memory database.
List<Override> testOverrides() => [
  enablePersistenceProvider.overrideWithValue(false),
  cameraScannerAvailableProvider.overrideWithValue(false),
  appDatabaseProvider.overrideWith((ref) {
    final db = AppDatabase.inMemory();
    ref.onDispose(db.close);
    return db;
  }),
  authRepositoryProvider.overrideWith(
    (ref) => FakeAuthRepository(database: () => ref.read(appDatabaseProvider)),
  ),
  platformAccountRepositoryProvider.overrideWithValue(
    FakePlatformAccountRepository(),
  ),
];

/// Overrides for tests that pass their own [db]. The fake auth repository
/// seeds the catalog into [db] on login when it is still empty.
List<Override> testOverridesFor(AppDatabase db) => [
  enablePersistenceProvider.overrideWithValue(false),
  cameraScannerAvailableProvider.overrideWithValue(false),
  appDatabaseProvider.overrideWithValue(db),
  authRepositoryProvider.overrideWith(
    (ref) => FakeAuthRepository(database: () => ref.read(appDatabaseProvider)),
  ),
  platformAccountRepositoryProvider.overrideWithValue(
    FakePlatformAccountRepository(),
  ),
];

/// Logs in through the live-server login form using the fake auth repository.
Future<void> loginThroughUi(
  WidgetTester tester, {
  required String email,
  required String password,
}) async {
  await tester.enterText(find.byKey(const Key('login_email_field')), email);
  await tester.enterText(find.byKey(const Key('login_password_field')), password);
  await tester.tap(find.byKey(const Key('login_submit_button')));
  await tester.pumpAndSettle();
}
