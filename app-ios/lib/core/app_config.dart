import 'package:flutter/foundation.dart';

class AppConfig {
  /// Backend base URL, injected at build time with
  /// --dart-define=API_BASE_URL=https://your.domain.com
  static const String _rawApiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Debug builds default to the Android emulator host address; release builds
  /// must provide an explicit (HTTPS) API_BASE_URL.
  static String get apiBaseUrl {
    if (_rawApiBaseUrl.isNotEmpty) return _rawApiBaseUrl;
    if (kDebugMode) return 'http://10.0.2.2:3100';
    throw StateError(
        '构建 release 包时必须通过 --dart-define=API_BASE_URL=https://... 指定后端地址');
  }

  /// 备用接口域名（逗号分隔，构建时通过
  /// --dart-define=API_BACKUP_BASE_URLS=https://newtokenapi.cc 注入）。
  /// 主域名网络不通（如个别华为机型/运营商拦截）时，安全接口自动切换备用域名。
  static const String _rawApiBackupBaseUrls =
      String.fromEnvironment('API_BACKUP_BASE_URLS');

  static List<String> get apiBackupBaseUrls {
    final out = <String>[];
    for (final raw in _rawApiBackupBaseUrls.split(',')) {
      final value = raw.trim().replaceAll(RegExp(r'/+$'), '');
      if (value.startsWith('https://') || value.startsWith('http://')) {
        if (!out.contains(value) && value != apiBaseUrl) out.add(value);
      }
    }
    return out;
  }

  static const String versionName = '1.1.221';
  static const int versionCode = 322;
  static const String versionLabel = '当前版本 v$versionName ($versionCode)';
}
