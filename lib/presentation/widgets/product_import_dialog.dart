// ignore_for_file: unused_element

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/utils/myanmar_product_template.dart';
import '../../domain/utils/product_import_parser.dart';
import '../../domain/utils/xlsx_reader.dart';
import '../l10n/ui.dart';
import '../providers/inventory_provider.dart';
import '../theme/pos_theme.dart';

Future<void> showProductImportDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const ProductImportDialog(),
  );
}

class ProductImportDialog extends ConsumerStatefulWidget {
  const ProductImportDialog({super.key});

  @override
  ConsumerState<ProductImportDialog> createState() =>
      _ProductImportDialogState();
}

class _ProductImportDialogState extends ConsumerState<ProductImportDialog> {
  bool _busy = false;
  bool _importing = false;
  String? _error;
  String? _status;
  String? _fileName;
  ProductImportParseResult? _parsed;
  ProductImportOutcome? _result;

  void _showError(String message) {
    setState(() {
      _error = message;
      _status = null;
    });
  }

  Future<void> _saveTemplate() async {
    setState(() {
      _busy = true;
      _error = null;
      _status = null;
    });
    try {
      final bytes = Uint8List.fromList(MyanmarProductTemplate.toCsvBytes());
      final uri = await FilePicker.saveFile(
        fileName: MyanmarProductTemplate.fileName,
        bytes: bytes,
        mimeType: 'text/csv',
        dialogTitle: 'Template ဖိုင် သိမ်းမည့်နေရာ ရွေးပါ',
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = uri == null
            ? 'မသိမ်းလိုက်ပါ။'
            : 'Template ဖိုင်ကို သိမ်းပြီးပါပြီ။ Excel ဖြင့် ဖွင့်၍ ဈေးနှုန်း/လက်ကျန် ပြင်နိုင်ပါသည်။';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Template ဖိုင် သိမ်း၍ မရပါ။ Share ခလုတ်ကို သုံးပါ။';
      });
    }
  }

  Future<void> _shareTemplate() async {
    setState(() {
      _busy = true;
      _error = null;
      _status = null;
    });
    try {
      final bytes = Uint8List.fromList(MyanmarProductTemplate.toCsvBytes());
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: MyanmarProductTemplate.fileName,
              mimeType: 'text/csv',
            ),
          ],
          text: 'မြန်မာကုန်စုံဆိုင် ပစ္စည်း Template',
          subject: 'မြန်မာကုန်စုံဆိုင် ပစ္စည်း Template',
        ),
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'Template ကို Share လုပ်ပြီးပါပြီ။';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Template Share လုပ်၍ မရပါ။ ဖိုင်သိမ်းခြင်းကို သုံးပါ။';
      });
    }
  }

  Future<void> _pickFile() async {
    setState(() {
      _busy = true;
      _error = null;
      _status = null;
      _result = null;
    });
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'CSV / Excel ဖိုင် ရွေးပါ',
        type: FileType.custom,
        allowedExtensions: const ['csv', 'xlsx', 'txt'],
      );
      if (files.isEmpty) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      final picked = files.first;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      if (bytes.length > XlsxReader.maxFileBytes) {
        setState(() {
          _busy = false;
          _parsed = null;
          _fileName = picked.name;
          _error =
              'ဖိုင်အရွယ်အစား 5 MB ထက်ကြီးနေပါသည်။ ဖိုင်ကို ခွဲ၍ ထည့်ပါ။';
        });
        return;
      }
      if (XlsxReader.looksLikeLegacyXls(bytes)) {
        setState(() {
          _busy = false;
          _parsed = null;
          _fileName = picked.name;
          _error =
              'Excel အဟောင်း (.xls) ကို မပံ့ပိုးပါ။ Excel တွင် .xlsx သို့မဟုတ် "CSV UTF-8" အဖြစ် သိမ်းပြီး ပြန်ရွေးပါ။';
        });
        return;
      }

      ProductImportParseResult parsed;
      if (XlsxReader.looksLikeXlsx(bytes)) {
        final table = XlsxReader.readFirstSheet(Uint8List.fromList(bytes));
        parsed = ProductImportParser.parseTable(table);
      } else {
        parsed = ProductImportParser.parseBytes(bytes);
      }

      if (!mounted) return;
      setState(() {
        _busy = false;
        _fileName = picked.name;
        _parsed = parsed;
        _error = parsed.rows.isEmpty && parsed.issues.isEmpty
            ? 'ဖိုင်ထဲတွင် ပစ္စည်းအချက်အလက် မတွေ့ပါ။'
            : null;
      });
    } on FormatException catch (e) {
      if (!mounted) return;
      final message = e.message.toString().trim();
      setState(() {
        _busy = false;
        _parsed = null;
        _fileName = null;
        _error = message.isNotEmpty
            ? message
            : 'ဖိုင်ဖတ်၍ မရပါ။ CSV သို့မဟုတ် Excel (.xlsx) ဖိုင်ဖြစ်ကြောင်း စစ်ပါ။';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _parsed = null;
        _error = 'ဖိုင်ဖတ်၍ မရပါ။ CSV သို့မဟုတ် Excel (.xlsx) ဖိုင်ဖြစ်ကြောင်း စစ်ပါ။';
      });
    }
  }

  Future<void> _runImport() async {
    final parsed = _parsed;
    if (parsed == null || parsed.rows.isEmpty) return;
    setState(() {
      _importing = true;
      _error = null;
    });
    final outcome = await ref
        .read(inventoryNotifierProvider.notifier)
        .importProductsFromRows(parsed.rows);
    if (!mounted) return;
    setState(() {
      _importing = false;
      _result = outcome;
      if (outcome.hasError) {
        _error = outcome.error;
      } else {
        _parsed = null;
      }
    });
  }

  String _formatNumber(int value) {
    final s = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final remaining = s.length - i;
      if (i > 0 && remaining % 3 == 0) buffer.write(',');
      buffer.write(s[i]);
    }
    return buffer.toString();
  }

  Widget _messageBox(String message, {required bool isError, Key? key}) {
    final color = isError ? PosColors.danger : PosColors.success;
    return Container(
      key: key,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        message,
        style: TextStyle(color: color, fontSize: 12.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final parsed = _parsed;
    final result = _result;
    final busy = _busy || _importing;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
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
                      'CSV / Excel ဖြင့် ပစ္စည်းထည့်ခြင်း',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: busy ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Text(
                'ပစ္စည်းစာရင်းကို CSV သို့မဟုတ် Excel (.xlsx) ဖိုင်ဖြင့် တစ်ချိန်တည်း ထည့်နိုင်ပါသည်။ '
                'ကော်လံများ — name (ပစ္စည်းအမည်) မဖြစ်မနေ လိုသည်။ '
                'category၊ unit၊ retailPrice၊ wholesalePrice၊ costPrice၊ stock၊ lowStockThreshold၊ barcode၊ sku တို့ကို ထည့်နိုင်သည်။ '
                'အမည်မထည့်သော SKU ကို ITEM-001 ကဲ့သို့ အလိုအလျောက် ပေးပါမည်။',
                style: TextStyle(fontSize: 12.5, color: PosColors.textSecondary),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PosColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: PosColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'မြန်မာကုန်စုံဆိုင် အခြေခံပစ္စည်း Template (${MyanmarProductTemplate.items.length} မျိုး)',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Template ကို သိမ်း → Excel ဖြင့် ဖွင့် → ဈေးနှုန်းနှင့် လက်ကျန်ပြင် → ပြန်တင်ပါ။',
                      style: TextStyle(
                        fontSize: 12,
                        color: PosColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      key: const Key('save_product_template_button'),
                      onPressed: busy ? null : _saveTemplate,
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: const Text('Template ဖိုင် သိမ်းမည် (CSV)'),
                      style: FilledButton.styleFrom(
                        backgroundColor: PosColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      key: const Key('share_product_template_button'),
                      onPressed: busy ? null : _shareTemplate,
                      icon: const Icon(Icons.ios_share_outlined, size: 18),
                      label: const Text('Template Share / ပို့မည်'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('pick_product_import_file_button'),
                onPressed: busy ? null : _pickFile,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file_outlined, size: 18),
                label: const Text('CSV / Excel ဖိုင်ရွေးမည်'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
              if (_status != null) ...[
                const SizedBox(height: 10),
                _messageBox(_status!, isError: false),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                _messageBox(_error!, isError: true),
              ],
              if (parsed != null && parsed.rows.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  '${_fileName ?? 'ဖိုင်'} — ထည့်နိုင်သော ပစ္စည်း ${parsed.rows.length} မျိုး'
                  '${parsed.issues.isNotEmpty ? ' • ကျော်လွှားမှု ${parsed.issues.length} ခု' : ''}',
                  key: const Key('product_import_preview_summary'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  constraints: const BoxConstraints(maxHeight: 180),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PosColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ...parsed.rows.take(6).map(
                          (row) => Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '${row.name} • ${row.categoryName ?? 'မအမျိုးအစား'} • '
                              '${_formatNumber(row.retailPrice)} ကျပ် / ${row.baseUnitName}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                        if (parsed.rows.length > 6)
                          Text(
                            '… အခြား ${parsed.rows.length - 6} မျိုး',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: PosColors.textSecondary,
                            ),
                          ),
                        if (parsed.issues.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          const Divider(height: 1),
                          const SizedBox(height: 6),
                          ...parsed.issues.take(8).map(
                            (issue) => Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text(
                                'စာကြောင်း ${issue.rowNumber}: ${issue.message}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: PosColors.danger,
                                ),
                              ),
                            ),
                          ),
                          if (parsed.issues.length > 8)
                            Text(
                              '… အခြား ${parsed.issues.length - 8} ခု',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: PosColors.danger,
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  key: const Key('confirm_product_import_button'),
                  onPressed: busy ? null : _runImport,
                  icon: _importing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline, size: 18),
                  label: Text(
                    _importing
                        ? 'ထည့်သွင်းနေသည်...'
                        : 'ပစ္စည်း ${parsed.rows.length} မျိုး ထည့်မည်',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: PosColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ],
              if (result != null && !result.hasError) ...[
                const SizedBox(height: 12),
                _messageBox(
                  'ပစ္စည်း ${result.importedCount} မျိုး ထည့်သွင်းပြီးပါပြီ။'
                  '${result.failures.isNotEmpty ? ' မအောင်မြင်သော စာကြောင်း ${result.failures.length} ခု ရှိပါသည်။' : ''}',
                  isError: false,
                  key: const Key('product_import_result_text'),
                ),
                if (result.failures.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 140),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: PosColors.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: PosColors.border),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ...result.failures.take(10).map(
                            (f) => Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text(
                                'စာကြောင်း ${f.rowNumber} (${f.name}): ${f.message}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: PosColors.danger,
                                ),
                              ),
                            ),
                          ),
                          if (result.failures.length > 10)
                            Text(
                              '… အခြား ${result.failures.length - 10} ခု',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: PosColors.danger,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextButton(
                  key: const Key('close_product_import_button'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('ပိတ်မည်'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
