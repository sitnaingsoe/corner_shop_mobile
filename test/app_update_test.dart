import 'package:corner_shop_mobile/data/remote/app_update_service.dart';
import 'package:corner_shop_mobile/domain/entities/app_update_entities.dart';
import 'package:corner_shop_mobile/presentation/l10n/ui.dart';
import 'package:corner_shop_mobile/presentation/providers/app_update_provider.dart';
import 'package:corner_shop_mobile/presentation/widgets/app_update_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAppUpdateService extends AppUpdateService {
  _FakeAppUpdateService({required this.installed, this.latest});

  final AppVersionInfo installed;
  final AppUpdateInfo? latest;
  String? openedUrl;

  @override
  Future<AppVersionInfo> getInstalledVersion() async => installed;

  @override
  Future<AppUpdateInfo?> fetchLatestRelease({required String baseUrl}) async =>
      latest;

  @override
  Future<bool> openDownloadUrl(String url) async {
    openedUrl = url;
    return true;
  }
}

void main() {
  test('AppUpdateInfo compares build numbers and semver correctly', () {
    const current = AppVersionInfo(versionName: '1.0.2', buildNumber: 2);
    const newerBuild = AppUpdateInfo(
      latestVersion: '1.0.2',
      latestBuildNumber: 3,
      downloadUrl: 'https://corner-shop-beta.vercel.app/app-release.apk',
    );
    const newerSemver = AppUpdateInfo(
      latestVersion: '1.0.10',
      latestBuildNumber: 0,
      downloadUrl: 'https://corner-shop-beta.vercel.app/app-release.apk',
    );
    const olderBuild = AppUpdateInfo(
      latestVersion: '1.0.1',
      latestBuildNumber: 1,
      downloadUrl: 'https://corner-shop-beta.vercel.app/app-release.apk',
    );
    const forcedMin = AppUpdateInfo(
      latestVersion: '1.2.0',
      latestBuildNumber: 5,
      minSupportedBuildNumber: 4,
      downloadUrl: 'https://corner-shop-beta.vercel.app/app-release.apk',
    );

    expect(newerBuild.isNewerThan(current), isTrue);
    expect(newerSemver.isNewerThan(current), isTrue);
    expect(olderBuild.isNewerThan(current), isFalse);
    expect(newerBuild.isForceRequiredFor(current), isFalse);
    expect(forcedMin.isForceRequiredFor(current), isTrue);
  });

  testWidgets('AppUpdateBanner opens update dialog, downloads, and can be dismissed when optional', (tester) async {
    final fakeService = _FakeAppUpdateService(
      installed: const AppVersionInfo(versionName: '1.0.0', buildNumber: 1),
      latest: const AppUpdateInfo(
        latestVersion: '1.0.1',
        latestBuildNumber: 2,
        downloadUrl: 'https://corner-shop-beta.vercel.app/downloads/app-release.apk',
        releaseNotes: 'Added MMQR dynamic QR and bug fixes.',
      ),
    );

    final container = ProviderContainer(
      overrides: [appUpdateServiceProvider.overrideWithValue(fakeService)],
    );
    addTearDown(container.dispose);

    await container.read(appUpdateNotifierProvider.notifier).checkForUpdate();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: Column(children: [AppUpdateBanner()])),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('app_update_banner')), findsOneWidget);
    expect(find.text('Version အသစ် 1.0.1 ထွက်ရှိပါပြီ'), findsOneWidget);

    await tester.tap(find.byKey(const Key('open_app_update_dialog_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_update_dialog')), findsOneWidget);
    expect(find.text('Added MMQR dynamic QR and bug fixes.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app_update_now_button')));
    await tester.pumpAndSettle();
    expect(
      fakeService.openedUrl,
      'https://corner-shop-beta.vercel.app/downloads/app-release.apk',
    );

    await tester.tap(find.byKey(const Key('app_update_later_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_update_dialog')), findsNothing);
    expect(find.byKey(const Key('app_update_banner')), findsNothing);
  });
}
