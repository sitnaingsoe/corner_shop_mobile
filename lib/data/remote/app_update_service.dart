import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import '../../domain/entities/app_update_entities.dart';

/// Platform + HTTP service for checking and opening in-app updates.
class AppUpdateService {
  AppUpdateService({MethodChannel? channel, Dio? dio})
    : _channel = channel ?? _defaultChannel,
      _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 6),
              receiveTimeout: const Duration(seconds: 6),
            ),
          );

  static const MethodChannel _defaultChannel = MethodChannel(
    'corner_shop_pos/app_info',
  );

  final MethodChannel _channel;
  final Dio _dio;

  /// Reads the installed app's `versionName` and `buildNumber`.
  /// Falls back to `1.0.0+1` on platforms where the channel is unavailable.
  Future<AppVersionInfo> getInstalledVersion() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getVersionInfo',
      );
      if (raw != null) {
        final name = (raw['versionName'] as String?)?.trim();
        final build = raw['buildNumber'];
        final buildNumber = build is int
            ? build
            : (build is num ? build.toInt() : 1);
        return AppVersionInfo(
          versionName: (name == null || name.isEmpty) ? '1.0.0' : name,
          buildNumber: buildNumber > 0 ? buildNumber : 1,
        );
      }
    } on MissingPluginException {
      // Desktop/web/test fallback below.
    } on PlatformException {
      // Safe fallback below.
    }
    return const AppVersionInfo(versionName: '1.0.0', buildNumber: 1);
  }

  /// Queries `GET <baseUrl>/api/v1/app/version`. Returns `null` when offline,
  /// the endpoint is missing (404), or the response is incomplete.
  Future<AppUpdateInfo?> fetchLatestRelease({required String baseUrl}) async {
    final normalizedBase = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (!normalizedBase.startsWith('https://')) return null;

    final response = await _dio.get<dynamic>(
      '$normalizedBase/api/v1/app/version',
      options: Options(validateStatus: (status) => status != null),
    );
    if (response.statusCode != 200) return null;
    final data = response.data;
    if (data is! Map<String, dynamic>) return null;

    final info = AppUpdateInfo.fromJson(data);
    if (info.latestVersion.isEmpty ||
        !info.downloadUrl.startsWith('https://')) {
      return null;
    }
    return info;
  }

  /// Opens an HTTPS download / Play Store URL using the host OS.
  Future<bool> openDownloadUrl(String url) async {
    final trimmed = url.trim();
    if (!trimmed.startsWith('https://')) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('openUrl', {'url': trimmed});
      return ok == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
