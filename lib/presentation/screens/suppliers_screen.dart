import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/ui.dart';
import '../providers/purchase_provider.dart';
import '../widgets/purchase_management_view.dart';

class SuppliersScreen extends ConsumerStatefulWidget {
  const SuppliersScreen({super.key});

  @override
  ConsumerState<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends ConsumerState<SuppliersScreen> {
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
    return const SuppliersSection(mode: SuppliersSectionMode.suppliersOnly);
  }
}

typedef SuppliersView = SuppliersScreen;
