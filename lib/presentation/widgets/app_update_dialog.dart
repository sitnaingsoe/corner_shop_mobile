import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/app_update_entities.dart';
import '../l10n/ui.dart';
import '../providers/app_update_provider.dart';
import '../theme/pos_theme.dart';
import 'backup_restore_dialog.dart';

Future<void> showAppUpdateDialog(
  BuildContext context, {
  required AppVersionInfo currentVersion,
  required AppUpdateInfo updateInfo,
  required bool isForceUpdate,
}) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: !isForceUpdate,
    builder: (_) => _AppUpdateDialog(
      currentVersion: currentVersion,
      updateInfo: updateInfo,
      isForceUpdate: isForceUpdate,
    ),
  );
}

/// Compact banner shown at the top of POS when a newer version is available.
class AppUpdateBanner extends ConsumerWidget {
  const AppUpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appUpdateNotifierProvider);
    if (!state.shouldShowBanner) return const SizedBox.shrink();
    final update = state.availableUpdate!;

    return Container(
      key: const Key('app_update_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: const BoxDecoration(
        color: Color(0xFFE0F2FE),
        border: Border(bottom: BorderSide(color: Color(0xFFBAE6FD))),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.system_update_outlined,
            size: 18,
            color: Color(0xFF0369A1),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Version အသစ် ${update.latestVersion} ထွက်ရှိပါပြီ',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0C4A6E),
              ),
            ),
          ),
          FilledButton(
            key: const Key('open_app_update_dialog_button'),
            onPressed: () => showAppUpdateDialog(
              context,
              currentVersion: state.currentVersion,
              updateInfo: update,
              isForceUpdate: state.isForceUpdate,
            ),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF0284C7),
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            ),
            child: const Text('Update လုပ်မည်'),
          ),
          if (!state.isForceUpdate)
            IconButton(
              key: const Key('dismiss_app_update_banner_button'),
              visualDensity: VisualDensity.compact,
              onPressed: () =>
                  ref.read(appUpdateNotifierProvider.notifier).dismissBanner(),
              icon: const Icon(Icons.close, size: 17, color: Color(0xFF0C4A6E)),
            ),
        ],
      ),
    );
  }
}

class _AppUpdateDialog extends ConsumerWidget {
  const _AppUpdateDialog({
    required this.currentVersion,
    required this.updateInfo,
    required this.isForceUpdate,
  });

  final AppVersionInfo currentVersion;
  final AppUpdateInfo updateInfo;
  final bool isForceUpdate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopScope(
      canPop: !isForceUpdate,
      child: AlertDialog(
        key: const Key('app_update_dialog'),
        icon: const Icon(
          Icons.system_update_rounded,
          size: 40,
          color: PosColors.primary,
        ),
        title: const Text('App Update အသစ် ရှိပါသည်'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${currentVersion.displayLabel}  →  ${updateInfo.displayLabel}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: PosColors.primaryDark,
                ),
              ),
              if (updateInfo.releaseNotes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: PosColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: Text(
                    updateInfo.releaseNotes,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: PosColors.textPrimary,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: PosColors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.backup_outlined,
                      size: 16,
                      color: PosColors.warning,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'App အဟောင်းကို Uninstall မလုပ်ပါနှင့်။ Update မတင်မီ ဒေတာ Backup ထုတ်သိမ်းထားရန် အကြံပြုပါသည်။',
                        style: TextStyle(
                          fontSize: 12,
                          color: PosColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => showBackupRestoreDialog(context),
            icon: const Icon(Icons.backup_outlined, size: 17),
            label: const Text('Backup'),
          ),
          if (!isForceUpdate)
            TextButton(
              key: const Key('app_update_later_button'),
              onPressed: () {
                ref.read(appUpdateNotifierProvider.notifier).dismissBanner();
                Navigator.of(context).pop();
              },
              child: const Text('နောက်မှ'),
            ),
          FilledButton.icon(
            key: const Key('app_update_now_button'),
            onPressed: () async {
              final opened = await ref
                  .read(appUpdateNotifierProvider.notifier)
                  .openDownload();
              if (!context.mounted) return;
              if (!opened) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Download link ကို ဖွင့်၍ မရပါ။'),
                    backgroundColor: PosColors.danger,
                  ),
                );
              }
            },
            icon: const Icon(Icons.download_rounded, size: 18),
            style: FilledButton.styleFrom(backgroundColor: PosColors.primary),
            label: const Text('Update ဒေါင်းလုဒ်လုပ်မည်'),
          ),
        ],
      ),
    );
  }
}
