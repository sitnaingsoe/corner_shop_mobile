import 'package:flutter/foundation.dart';

/// Returns an error message when [rawUrl] is not allowed as a server URL,
/// or `null` when it is allowed.
///
/// Policy:
/// - `https://` URLs are always allowed.
/// - `http://` is allowed only in debug/profile builds and only for local
///   development hosts (localhost, 127.0.0.1, 10.0.2.2).
/// - Release builds require HTTPS for every host.
String? validateServerUrl(String rawUrl) {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    return 'Server URL ပုံစံ မမှန်ပါ။ ဥပမာ - https://pos.example.com';
  }
  if (uri.scheme == 'https') return null;
  if (uri.scheme == 'http') {
    if (!kReleaseMode && _isLocalDevHost(uri.host)) return null;
    return 'လုံခြုံရေးအတွက် HTTPS Server URL ကိုသာ သုံးပါ။ ဥပမာ - https://pos.example.com';
  }
  return 'Server URL သည် https:// ဖြင့် စရပါမည်။';
}

bool _isLocalDevHost(String host) {
  final h = host.toLowerCase();
  return h == 'localhost' || h == '127.0.0.1' || h == '10.0.2.2' || h == '::1';
}
