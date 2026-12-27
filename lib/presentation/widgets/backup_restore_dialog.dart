import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_language.dart';
import '../l10n/ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/entities/backup_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/backup_repository.dart';
import '../providers/auth_provider.dart';
import '../providers/catalog_provider.dart';
import '../providers/credit_provider.dart';
import '../providers/di_providers.dart';
import '../providers/inventory_provider.dart';
import '../providers/purchase_provider.dart';
import '../providers/sales_provider.dart';
import '../providers/shift_provider.dart';
import '../theme/pos_theme.dart';
import 'pin_dialogs.dart';

Future<void> showBackupRestoreDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const BackupRestoreDialog(),
  );
}

class BackupRestoreDialog extends ConsumerStatefulWidget {
  const BackupRestoreDialog({super.key});

  @override
  ConsumerState<BackupRestoreDialog> createState() =>
      _BackupRestoreDialogState();
}

class _BackupRestoreDialogState extends ConsumerState<BackupRestoreDialog> {
  final _passwordController = TextEditingController();
  final _restoreController = TextEditingController();
  bool _obscurePassword = true;
  bool _creating = false;
  bool _restoring = false;
  bool _sharing = false;
  bool _picking = false;
  bool _loadingFiles = false;
  String? _error;
  String? _status;
  String? _newBackupPath;
  String? _newBackupText;
  List<BackupFileInfo> _files = const [];

  @override
  void initState() {
    super.initState();
    _loadFiles();
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _restoreController.dispose();
    super.dispose();
  }

  BackupRepository get _repo => ref.read(backupRepositoryProvider);

  Future<void> _loadFiles() async {
    setState(() => _loadingFiles = true);
    final files = await _repo.listBackupFiles();
    if (!mounted) return;
    setState(() {
      _files = files;
      _loadingFiles = false;
    });
  }

  String? _validatePassword() {
    final password = _passwordController.text;
    if (password.length < 6) {
      return 'စကားဝှက် အနည်းဆုံး ၆ လုံး ထည့်ပါ။';
    }
    return null;
  }

  Future<void> _createBackup() async {
    final passwordError = _validatePassword();
    if (passwordError != null) {
      setState(() {
        _error = passwordError;
        _status = null;
      });
      return;
    }
    setState(() {
      _creating = true;
      _error = null;
      _status = null;
    });
    try {
      final result = await _repo.createEncryptedBackup(
        password: _passwordController.text,
      );
      if (!mounted) return;
      setState(() {
        _creating = false;
        _newBackupText = result.backupText;
        _newBackupPath = result.filePath;
        _status =
            'Backup ပြီးပါပြီ — အရောင်း ${result.saleCount} ခု၊ ပစ္စည်း ${result.productCount} မျိုး၊ Stock မှတ်တမ်း ${result.stockMovementCount} ခု။';
      });
      await _loadFiles();
    } on PosException catch (e) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = 'Backup လုပ်၍ မရပါ။';
      });
    }
  }

  Future<void> _copyBackupText() async {
    final text = _newBackupText;
    if (text == null) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _status = 'Backup စာသားကို ကူးယူပြီးပါပြီ။');
  }

  Future<void> _shareBackupFile() async {
    final path = _newBackupPath;
    if (path == null) return;
    setState(() {
      _sharing = true;
      _error = null;
      _status = null;
    });
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path, mimeType: 'application/octet-stream')],
          text: 'Corner Shop POS encrypted backup',
          subject: 'Corner Shop POS Backup',
        ),
      );
      if (!mounted) return;
      setState(() {
        _sharing = false;
        _status = 'Share sheet ဖွင့်ပြီးပါပြီ။ Backup ဖိုင်ကို ဖုန်းအပြင်ထုတ် သိမ်းနိုင်ပါသည်။';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sharing = false;
        _error = 'Backup ဖိုင်ကို share လုပ်၍ မရပါ။ စာသားကူးယူခြင်းကို သုံးပါ။';
      });
    }
  }

  Future<void> _saveBackupFile() async {
    final path = _newBackupPath;
    final text = _newBackupText;
    if (path == null || text == null) return;
    final fileName = path.split(RegExp(r'[\\/]')).last;
    setState(() {
      _sharing = true;
      _error = null;
      _status = null;
    });
    try {
      final uri = await FilePicker.saveFile(
        fileName: fileName,
        bytes: utf8.encode(text),
        mimeType: 'application/octet-stream',
        dialogTitle: 'Backup ဖိုင် သိမ်းမည့်နေရာ ရွေးပါ',
      );
      if (!mounted) return;
      setState(() {
        _sharing = false;
        _status = uri == null
            ? 'မသိမ်းလိုက်ပါ။'
            : 'Backup ဖိုင်ကို app အပြင် ရွေးထားသောနေရာတွင် သိမ်းပြီးပါပြီ။';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sharing = false;
        _error = 'Backup ဖိုင် သိမ်း၍ မရပါ။ Share / Save ကို သုံးပါ။';
      });
    }
  }

  Future<void> _pickBackupFile() async {
    setState(() {
      _picking = true;
      _error = null;
      _status = null;
    });
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Backup ဖိုင်ရွေးပါ',
        type: FileType.any,
      );
      if (files.isEmpty) {
        if (mounted) setState(() => _picking = false);
        return;
      }
      final picked = files.first;
      final path = picked.path;
      final String text;
      if (path != null) {
        text = await _repo.readBackupText(path);
      } else {
        text = utf8.decode(await picked.readAsBytes());
      }
      if (!mounted) return;
      setState(() {
        _picking = false;
        _restoreController.text = text;
        _error = null;
        _status =
            '${picked.name} ကို ရွေးထားပါသည်။ စကားဝှက်ထည့်ပြီး Restore လုပ်ပါ။';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _picking = false;
        _error = 'Backup ဖိုင် ရွေး၍ မရပါ။ ဖိုင်တွင် စာသားအဖြစ် သိမ်းထားလျှင် အောက်တွင် paste လုပ်ပါ။';
      });
    }
  }

  Future<void> _pickFile(BackupFileInfo file) async {
    try {
      final text = await _repo.readBackupText(file.path);
      if (!mounted) return;
      setState(() {
        _restoreController.text = text;
        _error = null;
        _status = '${file.fileName} ကို ရွေးထားပါသည်။';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Backup ဖိုင် ဖတ်၍ မရပါ။');
    }
  }

  Future<void> _restoreBackup() async {
    final passwordError = _validatePassword();
    if (passwordError != null) {
      setState(() {
        _error = passwordError;
        _status = null;
      });
      return;
    }
    if (_restoreController.text.trim().isEmpty) {
      setState(() {
        _error = 'Restore လုပ်ရန် Backup စာသား ထည့်ပါ သို့မဟုတ် ဖိုင် ရွေးပါ။';
        _status = null;
      });
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore လုပ်မလား?'),
        content: const Text(
          'လက်ရှိ အရောင်းနှင့် Stock ဒေတာများကို Backup ထဲက ဒေတာများဖြင့် အစားထိုးပါမည်။ '
          'အကောင့်နှင့် License မပြောင်းလဲပါ။',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('မလုပ်တော့ပါ'),
          ),
          FilledButton(
            key: const Key('confirm_restore_button'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Restore လုပ်မည်'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    // Restore replaces all POS data, so a Manager or Owner must approve it.
    final approver = await requestManagerApproval(
      context,
      ref,
      actionTitle: 'Backup Restore',
    );
    if (approver == null || !mounted) return;

    setState(() {
      _restoring = true;
      _error = null;
      _status = null;
    });
    await _executeRestore(approver: approver);
  }

  Future<void> _executeRestore({
    required StaffMember approver,
    bool confirmLegacyOwner = false,
  }) async {
    try {
      final result = await _repo.restoreFromText(
        password: _passwordController.text,
        backupText: _restoreController.text,
        approver: approver,
        confirmLegacyOwner: confirmLegacyOwner,
      );
      await _reloadData();
      if (!mounted) return;
      setState(() {
        _restoring = false;
        _status =
            'Restore ပြီးပါပြီ — အရောင်း ${result.saleCount} ခု၊ ပစ္စည်း ${result.productCount} မျိုး၊ Stock မှတ်တမ်း ${result.stockMovementCount} ခု။';
      });
    } on PosException catch (e) {
      if (!mounted) return;
      if (e.code == 'LEGACY_BACKUP_CONFIRM_REQUIRED' && !confirmLegacyOwner) {
        setState(() => _restoring = false);
        await _confirmLegacyRestore(approver);
        return;
      }
      setState(() {
        _restoring = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _restoring = false;
        _error = 'Restore လုပ်၍ မရပါ။ Backup ဖိုင်နှင့် စကားဝှက် ကို စစ်ဆေးပါ။';
      });
    }
  }

  Future<void> _confirmLegacyRestore(StaffMember approver) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('legacy_backup_confirm_dialog'),
        title: const Text('အဟောင်း Backup ကို Restore လုပ်မလား?'),
        content: const Text(
          'ဤ Backup တွင် အကောင့်အမှတ်အသား မပါပါ။ Backup ထဲက ဆိုင်အမည်သည် '
          'လက်ရှိအကောင့်၏ ဆိုင်အမည်နှင့် ကိုက်ညီကြောင်း စစ်ဆေးပြီးပါပြီ။ '
          'ဤအကောင့်ပိုင်ဒေတာဖြစ်ကြောင်း အတည်ပြုပါ။',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('မလုပ်တော့ပါ'),
          ),
          FilledButton(
            key: const Key('confirm_legacy_restore_button'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('အတည်ပြု Restore လုပ်မည်'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _restoring = true;
      _error = null;
      _status = null;
    });
    await _executeRestore(approver: approver, confirmLegacyOwner: true);
  }

  Future<void> _reloadData() async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return;
    try {
      await Future.wait([
        ref
            .read(catalogNotifierProvider.notifier)
            .refreshCatalog(session: session),
        ref
            .read(salesNotifierProvider.notifier)
            .refreshSalesHistory(session: session),
        ref.read(inventoryNotifierProvider.notifier).refreshInventory(),
        ref
            .read(shiftNotifierProvider.notifier)
            .refreshShiftState(session: session),
        ref
            .read(creditNotifierProvider.notifier)
            .refreshCreditState(session: session),
        ref
            .read(purchaseNotifierProvider.notifier)
            .refreshPurchases(session: session),
      ]);
    } catch (_) {
      // Restore already succeeded; UI can be refreshed again later.
    }
  }

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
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
                      'Backup / Restore',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: (_creating || _restoring)
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Text(
                'အရောင်းနှင့် Stock ဒေတာကို စကားဝှက်ဖြင့် encrypt လုပ်ပြီး သိမ်းပါသည်။ '
                'စက်ပျောက်/ပျက်လျှင် ဤ Backup ဖြင့် ပြန်ရနိုင်ပါသည်။',
                style: TextStyle(
                  fontSize: 12.5,
                  color: PosColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('backup_password_field'),
                controller: _passwordController,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  labelText: tr('Backup စကားဝှက် (အနည်းဆုံး ၆ လုံး)'),
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PosColors.danger.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: PosColors.danger.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: PosColors.danger,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (_status != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PosColors.success.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: PosColors.success.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    _status!,
                    key: const Key('backup_status_text'),
                    style: const TextStyle(
                      color: PosColors.success,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              FilledButton.icon(
                key: const Key('create_backup_button'),
                onPressed: _creating ? null : _createBackup,
                icon: _creating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.backup_outlined, size: 18),
                label: const Text('Encrypted Backup လုပ်မည်'),
                style: FilledButton.styleFrom(
                  backgroundColor: PosColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
              if (_newBackupText != null) ...[
                const SizedBox(height: 10),
                if (_newBackupPath != null)
                  SelectableText(
                    'ဖိုင်တည်နေရာ: $_newBackupPath',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: PosColors.textSecondary,
                    ),
                  ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'ဖုန်းအပြင်ထုတ်ရန် အောက်စာသားကို ကူးယူပါ',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('copy_backup_button'),
                      onPressed: _copyBackupText,
                      icon: const Icon(Icons.copy_outlined, size: 16),
                      label: const Text('ကူးယူမည်'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  key: const Key('save_backup_file_button'),
                  onPressed: (_sharing || _creating) ? null : _saveBackupFile,
                  icon: const Icon(Icons.save_alt_outlined, size: 18),
                  label: const Text(
                    'ဖုန်းထဲ သီးသန့်နေရာတွင် သိမ်းမည် (Save File)',
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  key: const Key('share_backup_button'),
                  onPressed: (_sharing || _creating) ? null : _shareBackupFile,
                  icon: _sharing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.ios_share_outlined, size: 18),
                  label: const Text('ဖုန်းအပြင်ထုတ်ရန် Share / Save လုပ်မည်'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
                Container(
                  constraints: const BoxConstraints(maxHeight: 90),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: PosColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      _newBackupText!,
                      key: const Key('backup_output_text'),
                      style: const TextStyle(fontSize: 10.5),
                    ),
                  ),
                ),
              ],
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(),
              ),
              const Text(
                'Restore',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('pick_backup_file_button'),
                onPressed: (_picking || _restoring) ? null : _pickBackupFile,
                icon: _picking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.folder_open_outlined, size: 18),
                label: const Text(' Backup ဖိုင်ရွေးမည် (File Picker)'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('restore_text_field'),
                controller: _restoreController,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: tr('Backup စာသား ထည့်ပါ'),
                  hintText: 'CSBAK1....',
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('restore_backup_button'),
                onPressed: _restoring ? null : _restoreBackup,
                icon: _restoring
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.restore_outlined, size: 18),
                label: const Text('Restore လုပ်မည်'),
                style: FilledButton.styleFrom(
                  backgroundColor: PosColors.warning,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'ဤစက်ရှိ Backup ဖိုင်များ',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: PosColors.textSecondary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _loadingFiles ? null : _loadFiles,
                    icon: const Icon(Icons.refresh, size: 18),
                  ),
                ],
              ),
              if (_files.isEmpty)
                const Text(
                  'Backup ဖိုင် မရှိသေးပါ။',
                  style: TextStyle(
                    fontSize: 12,
                    color: PosColors.textSecondary,
                  ),
                )
              else
                ..._files.map(
                  (f) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.description_outlined, size: 20),
                    title: Text(
                      f.fileName,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    subtitle: Text(
                      '${_formatDate(f.createdAt)} • ${(f.sizeBytes / 1024).toStringAsFixed(1)} KB',
                      style: const TextStyle(fontSize: 11),
                    ),
                    onTap: (_creating || _restoring)
                        ? null
                        : () => _pickFile(f),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
