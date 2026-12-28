part of '../purchase_management_view.dart';

class SupplierFormDialog extends ConsumerStatefulWidget {
  const SupplierFormDialog({super.key, this.existing});

  final Supplier? existing;

  @override
  ConsumerState<SupplierFormDialog> createState() => _SupplierFormDialogState();
}

class _SupplierFormDialogState extends ConsumerState<SupplierFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressController;
  late final TextEditingController _noteController;
  late int _paymentTermDays;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existing?.name ?? '');
    _phoneController = TextEditingController(
      text: widget.existing?.phone ?? '',
    );
    _addressController = TextEditingController(
      text: widget.existing?.address ?? '',
    );
    _noteController = TextEditingController(text: widget.existing?.note ?? '');
    _paymentTermDays = widget.existing?.paymentTermDays ?? 0;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final phoneError = PhoneValidator.validateOptional(_phoneController.text);
    if (phoneError != null) {
      setState(() {
        _saving = false;
        _error = phoneError;
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final res = await ref
        .read(purchaseNotifierProvider.notifier)
        .saveSupplier(
          id: widget.existing?.id,
          name: _nameController.text,
          phone: _phoneController.text,
          address: _addressController.text,
          note: _noteController.text,
          paymentTermDays: _paymentTermDays,
        );
    if (!mounted) return;
    if (res.error != null || res.supplier == null) {
      setState(() {
        _saving = false;
        _error = res.error ?? 'သိမ်းဆည်းမှု မအောင်မြင်ပါ။';
      });
      return;
    }
    Navigator.of(context).pop(res.supplier);
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final isEdit = widget.existing != null;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      backgroundColor: PosColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PoModalHeader(
              icon: isEdit
                  ? Icons.edit_outlined
                  : Icons.add_business_outlined,
              title: isEdit
                  ? 'Supplier အချက်အလက် ပြင်ဆင်ရန်'
                  : 'Supplier အသစ်ထည့်ရန်',
              subtitle: english
                  ? 'Enter supplier details for purchase orders & payables'
                  : 'အဝယ်အော်ဒါနှင့် ပေးရန်ကျန်စာရင်းအတွက် အချက်အလက်ဖြည့်ပါ',
              onClose: () => Navigator.of(context).pop(),
            ),
            const Divider(height: 1, color: PosColors.border),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            key: const Key('supplier_name_field'),
                            controller: _nameController,
                            onChanged: (_) => setState(() => _error = null),
                            decoration: InputDecoration(
                              labelText: tr('Supplier အမည် *'),
                              prefixIcon: const Icon(
                                Icons.storefront_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('supplier_phone_field'),
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            onChanged: (_) => setState(() => _error = null),
                            decoration: InputDecoration(
                              labelText: tr('ဖုန်းနံပါတ်'),
                              hintText: english
                                  ? 'e.g. 09-123456789'
                                  : 'ဥပမာ - 09-123456789',
                              prefixIcon: const Icon(
                                Icons.phone_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('supplier_address_field'),
                            controller: _addressController,
                            decoration: InputDecoration(
                              labelText: tr('လိပ်စာ'),
                              prefixIcon: const Icon(
                                Icons.location_on_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _noteController,
                            decoration: InputDecoration(
                              labelText: tr('မှတ်ချက်'),
                              prefixIcon: const Icon(
                                Icons.notes_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            english
                                ? 'Payment Term (Due Days)'
                                : 'ငွေချေရက်သတ်မှတ်ချက် (Credit Term)',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: PosColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              for (final days in const [0, 7, 14, 30])
                                ChoiceChip(
                                  key: Key('supplier_term_$days'),
                                  label: Text(
                                    days == 0
                                        ? (english ? 'Cash (0d)' : 'လက်ငင်း (0 ရက်)')
                                        : (english ? '$days days' : '$days ရက်'),
                                  ),
                                  selected: _paymentTermDays == days,
                                  onSelected: (_) =>
                                      setState(() => _paymentTermDays = days),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      _PoErrorBanner(message: _error!),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(20),
                ),
              ),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('မလုပ်တော့ပါ'),
                  ),
                  FilledButton.icon(
                    key: const Key('save_supplier_button'),
                    onPressed: _saving ? null : _submit,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_outlined, size: 18),
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.primary,
                    ),
                    label: Text(_saving ? 'သိမ်းနေသည်...' : 'သိမ်းဆည်းမည်'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
