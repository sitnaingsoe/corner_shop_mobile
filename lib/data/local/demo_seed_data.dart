import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/product_entities.dart';
import '../../domain/entities/shop_entities.dart';
import 'pos_local_datasource.dart';

/// Local sample data for the "Demo စမ်းသုံးကြည့်မည်" mode.
/// Data is stored in the demo shop's own local database, so live accounts are
/// never touched.
class DemoSeedData {
  const DemoSeedData._();

  static Future<void> seedIfEmpty(PosLocalDataSource local) async {
    final existing = await local.getProducts();
    if (existing.isNotEmpty) return;

    const categories = <Category>[
      Category(id: 'cat-demo-rice', name: 'ဆန်နှင့်ဆီ'),
      Category(id: 'cat-demo-dry', name: 'ကုန်ခြောက်'),
      Category(id: 'cat-demo-noodle', name: 'ခေါက်ဆွဲ'),
      Category(id: 'cat-demo-snack', name: 'မုန့်နှင့်သွားရည်စာ'),
      Category(id: 'cat-demo-drink', name: 'အချိုရည်'),
      Category(id: 'cat-demo-care', name: 'အသန့်ရှင်းရေးနှင့်အလှကုန်'),
      Category(id: 'cat-demo-med', name: 'ဆေးဝါးအခြေခံ'),
    ];

    const priceLists = <PriceListInfo>[
      PriceListInfo(
        id: 'pl-demo-retail',
        name: 'လက်လီဈေး',
        priceType: PriceTier.retail,
        isDefault: true,
      ),
      PriceListInfo(
        id: 'pl-demo-wholesale',
        name: 'လက်ကားဈေး',
        priceType: PriceTier.wholesale,
        isDefault: false,
      ),
    ];

    const customers = <Customer>[
      Customer(
        id: 'cust-demo-1',
        name: 'ဦးဘအေး',
        phone: '09-450001122',
        creditLimit: 100000,
      ),
      Customer(
        id: 'cust-demo-2',
        name: 'ဒေါ်မြင့်မြင့်',
        phone: '09-770003344',
        creditLimit: 50000,
      ),
    ];

    final products = <Product>[
      _product(
        id: 'prod-demo-rice',
        sku: 'RICE-001',
        name: 'ဆန် ပင်းတယ (၁ ဆတ်)',
        categoryId: 'cat-demo-rice',
        unit: 'အိတ်',
        retail: 68000,
        wholesale: 66000,
        cost: 64000,
        stock: 12,
        threshold: 3,
      ),
      _product(
        id: 'prod-demo-oil',
        sku: 'OIL-001',
        name: 'ဆီ စားအုန်းဆီ (၁ လီတာ)',
        categoryId: 'cat-demo-rice',
        unit: 'ပုလင်း',
        retail: 16000,
        wholesale: 15500,
        cost: 14500,
        stock: 24,
        threshold: 5,
      ),
      _product(
        id: 'prod-demo-salt',
        sku: 'SALT-001',
        name: 'ဆား (၁ ကီလို)',
        categoryId: 'cat-demo-dry',
        unit: 'ကီလို',
        retail: 1200,
        wholesale: 1100,
        cost: 900,
        stock: 20,
        threshold: 5,
      ),
      _product(
        id: 'prod-demo-sugar',
        sku: 'SUGAR-001',
        name: 'သကြား ဖြူ (၁ ကီလို)',
        categoryId: 'cat-demo-dry',
        unit: 'ကီလို',
        retail: 3200,
        wholesale: 3000,
        cost: 2800,
        stock: 15,
        threshold: 4,
      ),
      _product(
        id: 'prod-demo-noodle',
        sku: 'NOODLE-001',
        name: 'ခေါက်ဆွဲခြောက် ရှယ်ရှယ် (ထုပ်)',
        categoryId: 'cat-demo-noodle',
        unit: 'ထုပ်',
        retail: 1200,
        wholesale: 1150,
        cost: 1000,
        stock: 60,
        threshold: 10,
        extraUnits: const [
          PackagingUnitInput(
            id: 'unit-demo-noodle-pack',
            unitName: 'ဖာ (၃၀ ထုပ်)',
            conversionToBase: 30,
            retailPrice: 34000,
            wholesalePrice: 33000,
          ),
        ],
      ),
      _product(
        id: 'prod-demo-coffee',
        sku: 'COFFEE-001',
        name: 'ကော်ဖီမစ် (ထုပ်)',
        categoryId: 'cat-demo-snack',
        unit: 'ထုပ်',
        retail: 700,
        wholesale: 650,
        cost: 550,
        stock: 80,
        threshold: 15,
      ),
      _product(
        id: 'prod-demo-biscuit',
        sku: 'BISCUIT-001',
        name: 'ဘီစကွတ် မာရီ (ထုပ်)',
        categoryId: 'cat-demo-snack',
        unit: 'ထုပ်',
        retail: 1500,
        wholesale: 1400,
        cost: 1250,
        stock: 36,
        threshold: 8,
      ),
      _product(
        id: 'prod-demo-cola',
        sku: 'COLA-001',
        name: 'ကော်လာ (၄၀၀ မီလီ)',
        categoryId: 'cat-demo-drink',
        unit: 'ပုလင်း',
        retail: 1000,
        wholesale: 950,
        cost: 850,
        stock: 48,
        threshold: 12,
      ),
      _product(
        id: 'prod-demo-water',
        sku: 'WATER-001',
        name: 'ရေသန့် (၁ လီတာ)',
        categoryId: 'cat-demo-drink',
        unit: 'ပုလင်း',
        retail: 500,
        wholesale: 450,
        cost: 400,
        stock: 96,
        threshold: 24,
      ),
      _product(
        id: 'prod-demo-milk',
        sku: 'MILK-001',
        name: 'နို့စိမ်း (၂၅၀ မီလီ)',
        categoryId: 'cat-demo-drink',
        unit: 'ထုပ်',
        retail: 900,
        wholesale: 850,
        cost: 750,
        stock: 30,
        threshold: 8,
      ),
      _product(
        id: 'prod-demo-soap',
        sku: 'SOAP-001',
        name: 'ဆပ်ပြာခဲ (အလုံး)',
        categoryId: 'cat-demo-care',
        unit: 'လုံး',
        retail: 1200,
        wholesale: 1100,
        cost: 1000,
        stock: 40,
        threshold: 8,
      ),
      _product(
        id: 'prod-demo-toothpaste',
        sku: 'TOOTH-001',
        name: 'သွားတိုက်ဆေး (၁၀၀ ဂရမ်)',
        categoryId: 'cat-demo-care',
        unit: 'ဗူး',
        retail: 2500,
        wholesale: 2300,
        cost: 2100,
        stock: 18,
        threshold: 5,
      ),
      _product(
        id: 'prod-demo-para',
        sku: 'PARA-001',
        name: 'ပါရာစီတမော (၅၀၀ မီလီဂရမ်)',
        categoryId: 'cat-demo-med',
        unit: 'ကတ်',
        retail: 500,
        wholesale: 450,
        cost: 350,
        stock: 50,
        threshold: 10,
      ),
    ];

    await local.replaceCatalog(
      priceLists: priceLists,
      categories: categories,
      products: products,
      customers: customers,
    );
  }

  static Product _product({
    required String id,
    required String sku,
    required String name,
    required String categoryId,
    required String unit,
    required int retail,
    required int wholesale,
    required int cost,
    required double stock,
    required double threshold,
    List<PackagingUnitInput> extraUnits = const [],
  }) {
    return Product(
      id: id,
      sku: sku,
      name: name,
      categoryId: categoryId,
      baseUnitName: unit,
      barcodes: [sku],
      stockOnHand: stock,
      costPrice: cost,
      lowStockThreshold: threshold,
      units: [
        ProductUnit(
          id: 'unit-$id-base',
          unitName: unit,
          conversionToBase: 1,
          isBase: true,
          retailPrice: retail,
          wholesalePrice: wholesale,
        ),
        for (final extra in extraUnits)
          ProductUnit(
            id: extra.id ?? 'unit-$id-${extra.unitName}',
            unitName: extra.unitName,
            conversionToBase: extra.conversionToBase,
            isBase: false,
            retailPrice: extra.retailPrice ?? retail,
            wholesalePrice: extra.wholesalePrice ?? wholesale,
          ),
      ],
    );
  }
}
