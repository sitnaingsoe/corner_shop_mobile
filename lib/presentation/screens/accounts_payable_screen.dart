import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/ui.dart';
import '../providers/purchase_provider.dart';
import '../widgets/purchase_management_view.dart';

class AccountsPayableScreen extends ConsumerStatefulWidget {
  const AccountsPayableScreen({super.key});

  @override
  ConsumerState<AccountsPayableScreen> createState() =>
      _AccountsPayableScreenState();
}

class _AccountsPayableScreenState extends ConsumerState<AccountsPayableScreen> {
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
    return const SuppliersSection(
      mode: SuppliersSectionMode.accountsPayableOnly,
    );
  }
}

typedef AccountsPayableView = AccountsPayableScreen;
