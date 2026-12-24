import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/remote/app_update_service.dart';
import '../../domain/entities/app_update_entities.dart';
import 'auth_provider.dart';

final appUpdateServiceProvider = Provider<AppUpdateService>(
  (_) => AppUpdateService(),
);

class AppUpdateState {
  const AppUpdateState({
    this.currentVersion = const AppVersionInfo(
      versionName: '1.0.0',
      buildNumber: 1,
    ),
    this.availableUpdate,
    this.isChecking = false,
    this.dismissedBuildNumber,
  });

  final AppVersionInfo currentVersion;
  final AppUpdateInfo? availableUpdate;
  final bool isChecking;
  final int? dismissedBuildNumber;

  bool get hasUpdate {
    final update = availableUpdate;
    return update != null && update.isNewerThan(currentVersion);
  }

  bool get isForceUpdate {
    final update = availableUpdate;
    return update != null && update.isForceRequiredFor(currentVersion);
  }

  bool get shouldShowBanner {
    if (!hasUpdate) return false;
    if (isForceUpdate) return true;
    return dismissedBuildNumber != availableUpdate!.latestBuildNumber;
  }

  AppUpdateState copyWith({
    AppVersionInfo? currentVersion,
    Object? availableUpdate = _sentinel,
    bool? isChecking,
    Object? dismissedBuildNumber = _sentinel,
  }) {
    return AppUpdateState(
      currentVersion: currentVersion ?? this.currentVersion,
      availableUpdate: identical(availableUpdate, _sentinel)
          ? this.availableUpdate
          : availableUpdate as AppUpdateInfo?,
      isChecking: isChecking ?? this.isChecking,
      dismissedBuildNumber: identical(dismissedBuildNumber, _sentinel)
          ? this.dismissedBuildNumber
          : dismissedBuildNumber as int?,
    );
  }
}

const Object _sentinel = Object();

final appUpdateNotifierProvider =
    NotifierProvider<AppUpdateNotifier, AppUpdateState>(AppUpdateNotifier.new);

class AppUpdateNotifier extends Notifier<AppUpdateState> {
  @override
  AppUpdateState build() => const AppUpdateState();

  /// Checks `<serverUrl>/api/v1/app/version`. When [manual] is false, offline
  /// or missing-endpoint errors are silently ignored.
  Future<String?> checkForUpdate({bool manual = false}) async {
    if (state.isChecking) return null;
    state = state.copyWith(isChecking: true);
    try {
      final service = ref.read(appUpdateServiceProvider);
      final installed = await service.getInstalledVersion();
      final baseUrl = ref.read(authNotifierProvider).serverUrl;
      final latest = await service.fetchLatestRelease(baseUrl: baseUrl);

      if (latest != null && latest.isNewerThan(installed)) {
        state = state.copyWith(
          currentVersion: installed,
          availableUpdate: latest,
          isChecking: false,
          dismissedBuildNumber: manual ? null : state.dismissedBuildNumber,
        );
        return null;
      }

      state = state.copyWith(
        currentVersion: installed,
        availableUpdate: null,
        isChecking: false,
      );
      return manual ? 'လက်ရှိ Version သည် နောက်ဆုံး Version ဖြစ်ပါသည်။' : null;
    } catch (_) {
      state = state.copyWith(isChecking: false);
      return manual
          ? 'Update စစ်ဆေး၍ မရပါ (အင်တာနက်ချိတ်ဆက်မှု စစ်ဆေးပါ)။'
          : null;
    }
  }

  void dismissBanner() {
    final update = state.availableUpdate;
    if (update == null || state.isForceUpdate) return;
    state = state.copyWith(dismissedBuildNumber: update.latestBuildNumber);
  }

  Future<bool> openDownload() async {
    final update = state.availableUpdate;
    if (update == null) return false;
    return ref.read(appUpdateServiceProvider).openDownloadUrl(update.downloadUrl);
  }
}
