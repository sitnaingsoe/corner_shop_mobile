import 'package:corner_shop_mobile/presentation/l10n/ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/purchase_provider.dart';
import '../widgets/purchase_management_view.dart';

class PurchaseOrdersScreen extends ConsumerStatefulWidget {
  const PurchaseOrdersScreen({super.key});

  @override
  ConsumerState<PurchaseOrdersScreen> createState() =>
      _PurchaseOrdersScreenState();
}

class _PurchaseOrdersScreenState extends ConsumerState<PurchaseOrdersScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    await ref.read(purchaseNotifierProvider.notifier).refreshPurchases();
  }

  @override
  Widget build(BuildContext context) {
    return const PurchaseOrdersSection();
  }
} 

typedef PurchaseOrdersView = PurchaseOrdersScreen;
