import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/ui.dart';
import '../theme/pos_theme.dart';
import 'sales_report_excel_builder.dart';
import 'sales_report_export_data.dart';
import 'sales_report_pdf_builder.dart';

enum ExportFileFormat { pdf, excel }

enum ExportActionMode { share, save }

/// Exports [SalesReportExportData] as PDF or Excel (.xlsx) via Share or Save.
class SalesReportExporter {
  const SalesReportExporter({
    this.pdfBuilder = const SalesReportPdfBuilder(),
    this.excelBuilder = const SalesReportExcelBuilder(),
  });

  final SalesReportPdfBuilder pdfBuilder;
  final SalesReportExcelBuilder excelBuilder;

  static const _pdfMime = 'application/pdf';
  static const _xlsxMime =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  Future<String> export({
    required SalesReportExportData data,
    required ExportFileFormat format,
    required ExportActionMode mode,
  }) async {
    final Uint8List bytes;
    final String extension;
    final String mimeType;

    switch (format) {
      case ExportFileFormat.pdf:
        bytes = await pdfBuilder.build(data);
        extension = 'pdf';
        mimeType = _pdfMime;
      case ExportFileFormat.excel:
        bytes = excelBuilder.build(data);
        extension = 'xlsx';
        mimeType = _xlsxMime;
    }

    final fileName = '${data.fileBaseName}.$extension';

    if (mode == ExportActionMode.save) {
      final savedPath = await FilePicker.saveFile(
        fileName: fileName,
        bytes: bytes,
        mimeType: mimeType,
        dialogTitle: data.isEnglish
            ? 'Save Sales Report'
            : 'အရောင်းအစီရင်ခံစာ သိမ်းမည့်နေရာ ရွေးပါ',
      );
      if (savedPath == null) {
        return data.isEnglish ? 'Save cancelled.' : 'သိမ်းဆည်းခြင်းကို ပယ်ဖျက်လိုက်ပါသည်။';
      }
      return data.isEnglish
          ? 'Saved $fileName successfully.'
          : '$fileName ဖိုင်ကို သိမ်းဆည်းပြီးပါပြီ။';
    }

    final tempDir = await getTemporaryDirectory();
    final exportDir = Directory(p.join(tempDir.path, 'report_exports'));
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }
    final file = File(p.join(exportDir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType, name: fileName)],
        subject: data.isEnglish
            ? '${data.shopName} - Sales Report (${data.dateRangeLabel})'
            : '${data.shopName} - အရောင်းအစီရင်ခံစာ (${data.dateRangeLabel})',
        text: data.isEnglish
            ? 'Sales & EOD report for ${data.dateRangeLabel}'
            : '${data.dateRangeLabel} အတွက် အရောင်းအစီရင်ခံစာ',
      ),
    );
    return data.isEnglish
        ? 'Share sheet opened for $fileName.'
        : '$fileName ဖိုင်ကို မျှဝေရန် Share sheet ဖွင့်ပြီးပါပြီ။';
  }
}

Future<void> showSalesReportExportDialog(
  BuildContext context, {
  required SalesReportExportData data,
  SalesReportExporter exporter = const SalesReportExporter(),
}) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _SalesReportExportDialog(data: data, exporter: exporter),
  );
}

class _SalesReportExportDialog extends StatefulWidget {
  const _SalesReportExportDialog({required this.data, required this.exporter});

  final SalesReportExportData data;
  final SalesReportExporter exporter;

  @override
  State<_SalesReportExportDialog> createState() =>
      _SalesReportExportDialogState();
}

class _SalesReportExportDialogState extends State<_SalesReportExportDialog> {
  bool _busy = false;
  String? _statusMessage;
  String? _errorMessage;

  Future<void> _runExport(
    ExportFileFormat format,
    ExportActionMode mode,
  ) async {
    setState(() {
      _busy = true;
      _statusMessage = null;
      _errorMessage = null;
    });
    try {
      final message = await widget.exporter.export(
        data: widget.data,
        format: format,
        mode: mode,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusMessage = message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorMessage = widget.data.isEnglish
            ? 'Export failed: $e'
            : 'ဖိုင်ထုတ်ယူရာတွင် အမှားဖြစ်ပေါ်နေပါသည်: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final en = widget.data.isEnglish;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: PosColors.primaryLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.ios_share_rounded,
              color: PosColors.primaryDark,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  en ? 'Export Sales Report' : 'အရောင်းအစီရင်ခံစာ ထုတ်ယူမည်',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: PosColors.textPrimary,
                  ),
                ),
                Text(
                  widget.data.dateRangeLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: PosColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.data.includeProfit)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.lock_outline_rounded,
                      size: 16,
                      color: PosColors.warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        en
                            ? 'Cost & profit figures are hidden in this export.'
                            : 'အရင်းဈေးနှင့် အမြတ်စာရင်းများကို ဤဖိုင်တွင် မထည့်သွင်းပါ။',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            _ExportFormatTile(
              icon: Icons.picture_as_pdf_outlined,
              iconColor: const Color(0xFFDC2626),
              iconBg: const Color(0xFFFEE2E2),
              title: en ? 'PDF Report (.pdf)' : 'PDF အစီရင်ခံစာ (.pdf)',
              subtitle: en
                  ? 'Printable A4 summary for Viber, Telegram, or printing'
                  : 'Viber / Telegram မျှဝေရန်နှင့် A4 ပရင့်ထုတ်ရန် သင့်တော်သည်',
              busy: _busy,
              shareKey: const Key('export_pdf_share_button'),
              saveKey: const Key('export_pdf_save_button'),
              isEnglish: en,
              onShare: () =>
                  _runExport(ExportFileFormat.pdf, ExportActionMode.share),
              onSave: () =>
                  _runExport(ExportFileFormat.pdf, ExportActionMode.save),
            ),
            const SizedBox(height: 10),
            _ExportFormatTile(
              icon: Icons.table_chart_outlined,
              iconColor: const Color(0xFF15803D),
              iconBg: const Color(0xFFDCFCE7),
              title: en ? 'Excel Workbook (.xlsx)' : 'Excel စာရင်းဖိုင် (.xlsx)',
              subtitle: en
                  ? 'Multi-sheet spreadsheet with Summary & Top Selling'
                  : 'Summary နှင့် Top Selling sheet များပါဝင်သော Excel ဖိုင်',
              busy: _busy,
              shareKey: const Key('export_excel_share_button'),
              saveKey: const Key('export_excel_save_button'),
              isEnglish: en,
              onShare: () =>
                  _runExport(ExportFileFormat.excel, ExportActionMode.share),
              onSave: () =>
                  _runExport(ExportFileFormat.excel, ExportActionMode.save),
            ),
            if (_busy) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    en ? 'Preparing file...' : 'ဖိုင်ပြင်ဆင်နေပါသည်...',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: PosColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
            if (_statusMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: Text(
                  _statusMessage!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF166534),
                  ),
                ),
              ),
            ],
            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF991B1B),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(en ? 'Close' : 'ပိတ်မည်'),
        ),
      ],
    );
  }
}

class _ExportFormatTile extends StatelessWidget {
  const _ExportFormatTile({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    required this.busy,
    required this.shareKey,
    required this.saveKey,
    required this.isEnglish,
    required this.onShare,
    required this.onSave,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final bool busy;
  final Key shareKey;
  final Key saveKey;
  final bool isEnglish;
  final VoidCallback onShare;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: PosColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: PosColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: shareKey,
                  onPressed: busy ? null : onShare,
                  icon: const Icon(Icons.share_outlined, size: 16),
                  label: Text(isEnglish ? 'Share' : 'မျှဝေမည်'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: saveKey,
                  onPressed: busy ? null : onSave,
                  icon: const Icon(Icons.save_alt_outlined, size: 16),
                  label: Text(isEnglish ? 'Save' : 'သိမ်းမည်'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
