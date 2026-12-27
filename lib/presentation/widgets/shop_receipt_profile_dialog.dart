import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/shop_entities.dart';
import '../../domain/utils/phone_validator.dart';
import '../l10n/app_language.dart';
import '../l10n/ui.dart';
import '../providers/receipt_profile_provider.dart';
import '../theme/pos_theme.dart';

Future<void> showShopReceiptProfileDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (_) => const ShopReceiptProfileDialog(),
  );
}

class ShopReceiptProfileDialog extends ConsumerStatefulWidget {
  const ShopReceiptProfileDialog({super.key});

  @override
  ConsumerState<ShopReceiptProfileDialog> createState() =>
      _ShopReceiptProfileDialogState();
}

class _ShopReceiptProfileDialogState
    extends ConsumerState<ShopReceiptProfileDialog> {
  late final TextEditingController _addressController;
  late final TextEditingController _phoneController;
  late final TextEditingController _footerController;
  bool _saving = false;
  String? _error;
  String? _phoneError;
  String? _saved;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(receiptProfileProvider);
    _addressController = TextEditingController(text: profile.address);
    _phoneController = TextEditingController(text: profile.phone);
    _footerController = TextEditingController(text: profile.footerText);
  }

  @override
  void dispose() {
    _addressController.dispose();
    _phoneController.dispose();
    _footerController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final phone = _phoneController.text.trim();
    final phoneValidation = PhoneValidator.validateOptional(phone);
    if (phoneValidation != null) {
      setState(() {
        _phoneError = phoneValidation;
        _error = null;
        _saved = null;
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _phoneError = null;
      _saved = null;
    });
    try {
      await ref
          .read(receiptProfileProvider.notifier)
          .save(
            ReceiptShopProfile(
              address: _addressController.text.trim(),
              phone: phone,
              footerText: _footerController.text.trim(),
            ),
          );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saved = 'သိမ်းဆည်းပြီးပါပြီ။ ပြေစာအသစ်များတွင် ပြသပါမည်။';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'သိမ်းဆည်း၍ မရပါ။ ထပ်ကြိုးစားပါ။';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'ဆိုင်အချက်အလက်နှင့် ပြေစာစာသား',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Text(
                'ဤအချက်အလက်များကို ပြေစာခေါင်းစီးနှင့် အောက်ခြေတွင် ပြပါမည်။ '
                'Print ထုတ်သော ပြေစာနှင့် Share လုပ်သော ပြေစာပုံနှစ်မျိုးလုံးတွင် အကျုံးဝင်ပါသည်။',
                style: TextStyle(fontSize: 12.5, color: PosColors.textSecondary),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('shop_address_field'),
                controller: _addressController,
                maxLines: 2,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: tr('ဆိုင်လိပ်စာ'),
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('shop_phone_field'),
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                onChanged: (_) {
                  if (_phoneError != null) {
                    setState(() => _phoneError = null);
                  }
                },
                decoration: InputDecoration(
                  labelText: tr('ဖုန်းနံပါတ်'),
                  hintText: '09123456789',
                  prefixIcon: const Icon(Icons.phone_outlined),
                  errorText: _phoneError,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'ပြေစာအောက်ခြေစာသား',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    key: const Key('reset_receipt_footer_button'),
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                            _footerController.text =
                                ReceiptShopProfile.defaultFooterText;
                          }),
                    child: const Text('မူလစာသားသုံးမည်'),
                  ),
                ],
              ),
              TextField(
                key: const Key('receipt_footer_field'),
                controller: _footerController,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: ReceiptShopProfile.defaultFooterText,
                  prefixIcon: Icon(Icons.notes_outlined),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: PosColors.danger,
                    fontSize: 12.5,
                  ),
                ),
              ],
              if (_saved != null) ...[
                const SizedBox(height: 10),
                Container(
                  key: const Key('shop_profile_saved_text'),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PosColors.success.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: PosColors.success.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    _saved!,
                    style: const TextStyle(
                      color: PosColors.success,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    child: const Text('ပိတ်မည်'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('save_shop_profile_button'),
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.primary,
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('သိမ်းဆည်းမည်'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
