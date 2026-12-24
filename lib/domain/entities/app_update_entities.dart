/// Installed app version metadata read from the host platform.
class AppVersionInfo {
  const AppVersionInfo({required this.versionName, required this.buildNumber});

  final String versionName;
  final int buildNumber;

  String get displayLabel => '$versionName ($buildNumber)';
}

/// Latest release information returned by `GET /api/v1/app/version`.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.latestVersion,
    required this.latestBuildNumber,
    required this.downloadUrl,
    this.releaseNotes = '',
    this.forceUpdate = false,
    this.minSupportedBuildNumber = 0,
  });

  final String latestVersion;
  final int latestBuildNumber;
  final String downloadUrl;
  final String releaseNotes;
  final bool forceUpdate;
  final int minSupportedBuildNumber;

  String get displayLabel => latestBuildNumber > 0
      ? '$latestVersion ($latestBuildNumber)'
      : latestVersion;

  bool isNewerThan(AppVersionInfo current) {
    if (latestBuildNumber > 0 && current.buildNumber > 0) {
      if (latestBuildNumber != current.buildNumber) {
        return latestBuildNumber > current.buildNumber;
      }
    }
    return compareSemver(latestVersion, current.versionName) > 0;
  }

  bool isForceRequiredFor(AppVersionInfo current) {
    if (!isNewerThan(current)) return false;
    if (forceUpdate) return true;
    return minSupportedBuildNumber > 0 &&
        current.buildNumber < minSupportedBuildNumber;
  }

  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) {
    return AppUpdateInfo(
      latestVersion:
          (json['latestVersion'] ?? json['version'] ?? '').toString().trim(),
      latestBuildNumber: _toInt(json['latestBuildNumber'] ?? json['buildNumber']),
      downloadUrl:
          (json['downloadUrl'] ?? json['url'] ?? '').toString().trim(),
      releaseNotes:
          (json['releaseNotes'] ?? json['notes'] ?? '').toString().trim(),
      forceUpdate: json['forceUpdate'] == true,
      minSupportedBuildNumber: _toInt(json['minSupportedBuildNumber']),
    );
  }

  static int _toInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw?.toString() ?? '') ?? 0;
  }

  /// Compares dotted numeric version strings (e.g. `1.0.2` vs `1.0.10`).
  static int compareSemver(String a, String b) {
    List<int> parse(String s) {
      final core = s.trim().split('+').first.split('-').first;
      return core
          .split('.')
          .map((part) => int.tryParse(part.trim()) ?? 0)
          .toList();
    }

    final pa = parse(a);
    final pb = parse(b);
    final maxLen = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < maxLen; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }
}
