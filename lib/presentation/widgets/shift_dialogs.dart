import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_language.dart';
import '../l10n/ui.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shift_entities.dart';
import '../providers/auth_provider.dart';
import '../providers/printer_provider.dart';
import '../providers/shift_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import 'backup_restore_dialog.dart';

part 'shift/shift_hub_view.dart';
part 'shift/open_and_cash_dialogs.dart';
part 'shift/close_shift_dialog.dart';
part 'shift/shift_report_dialog.dart';

Future<ShiftRecord?> showOpenShiftDialog(BuildContext context) {
  return showDialog<ShiftRecord>(
    context: context,
    builder: (_) => const OpenShiftDialog(),
  );
}

Future<CashDrawerMovement?> showCashMovementDialog(
  BuildContext context, {
  CashMovementType initialType = CashMovementType.cashOut,
}) {
  return showDialog<CashDrawerMovement>(
    context: context,
    builder: (_) => CashMovementDialog(initialType: initialType),
  );
}

Future<ShiftReportSummary?> showCloseShiftDialog(BuildContext context) async {
  final zReport = await showDialog<ShiftReportSummary>(
    context: context,
    builder: (_) => const CloseShiftDialog(),
  );
  if (zReport != null && context.mounted) {
    await showShiftReportDialog(context, report: zReport);
  }
  return zReport;
}

Future<void> showShiftReportDialog(
  BuildContext context, {
  required ShiftReportSummary report,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => ShiftReportDialog(report: report),
  );
}
