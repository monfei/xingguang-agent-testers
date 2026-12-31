import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../core/app_config.dart';
import 'web_open_stub.dart'
    if (dart.library.js_interop) 'web_open_web.dart';

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.title,
    required this.content,
    required this.downloadUrl,
    required this.forceUpdate,
    required this.version,
    required this.build,
  });

  final String title;
  final String content;
  final String downloadUrl;
  final bool forceUpdate;
  final String version;
  final int build;
}

/// 检查服务端 `/api/app/version` 配置并打开浏览器下载更新（对齐原版 1.1.55：
/// 应用内不下载/不直接安装 APK，不在清单声明安装未知应用等敏感权限）。
class AppUpdateService {
  const AppUpdateService();

  static const MethodChannel _channel = MethodChannel(
    'com.liveroom.app_update',
  );

  Future<AppUpdateInfo?> checkForUpdate() async {
    PackageInfo info;
    try {
      info = await PackageInfo.fromPlatform();
    } catch (_) {
      // Platform info unavailable (tests/unsupported platforms).
      return null;
    }
    String body;
    try {
      // `/api/app/version` uses the original flat response shape (no
      // `{success, data}` envelope), so read it with a raw HTTP GET.
      final response = await http
          .get(Uri.parse('${AppConfig.apiBaseUrl}/api/app/version'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      body = utf8.decode(response.bodyBytes);
    } catch (_) {
      return null;
    }
    // iOS 不能安装安卓 APK：只认 update_prompt_ios_url（App Store / TestFlight），
    // 未配置时不弹更新提示（可改用外部更新渠道）。
    final isIOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    return parseResponseBody(
      body,
      packageName: info.packageName,
      currentVersion: info.version,
      currentBuild: int.tryParse(info.buildNumber) ?? 0,
      isIOS: isIOS,
    );
  }

  /// Decodes the raw `/api/app/version` body (flat JSON object).
  static AppUpdateInfo? parseResponseBody(
    String body, {
    required String packageName,
    required String currentVersion,
    required int currentBuild,
    bool isIOS = false,
  }) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      return parseConfig(
        decoded.cast<String, dynamic>(),
        packageName: packageName,
        currentVersion: currentVersion,
        currentBuild: currentBuild,
        isIOS: isIOS,
      );
    } catch (_) {
      return null;
    }
  }

  /// Pure parser for `/api/app/version` (kept separate for unit tests).
  static AppUpdateInfo? parseConfig(
    Map<String, dynamic> data, {
    required String packageName,
    required String currentVersion,
    required int currentBuild,
    bool isIOS = false,
  }) {
    Map<String, dynamic>? cfg;
    final byApp = data['app_config_by_app'];
    if (byApp is Map) {
      var raw = byApp[packageName];
      if (raw == null) {
        // 兼容仅配置了单个包名的旧响应（不再硬编码旧包名）。
        final entries = byApp.values.whereType<Map>().toList();
        if (entries.length == 1) raw = entries.first;
      }
      if (raw is Map) cfg = raw.cast<String, dynamic>();
    }
    if (cfg == null && data['app_config'] is Map) {
      cfg = (data['app_config'] as Map).cast<String, dynamic>();
    }
    if (cfg == null) return null;

    final url = isIOS
        ? ((cfg['update_prompt_ios_url'] as String?)?.trim() ?? '')
        : ((cfg['update_prompt_url'] ?? cfg['download_url']) as String?)?.trim() ??
            '';
    // iOS 只认 iOS 专用更新地址；没有配置就不提示（避免把安卓 APK 当更新包）。
    if (url.isEmpty) return null;
    final forceUpdate = cfg['force_update'] == true;
    if (cfg['update_prompt_enabled'] == false && !forceUpdate) return null;

    final serverBuild = (cfg['build'] as num?)?.toInt() ?? 0;
    final serverVersion = cfg['version'] as String? ?? '';
    final hasNew = serverBuild > 0
        ? serverBuild > currentBuild
        : (serverVersion.isNotEmpty && serverVersion != currentVersion);
    if (!hasNew) return null;

    final title = cfg['update_prompt_title'] as String? ?? '';
    final content = (cfg['update_prompt_content'] ??
            cfg['update_content'] ??
            cfg['release_notes'] ??
            '') as String? ??
        '';
    return AppUpdateInfo(
      title: title,
      content: content,
      downloadUrl: url,
      forceUpdate: forceUpdate,
      version: serverVersion,
      build: serverBuild,
    );
  }

  /// 打开系统浏览器/下载页。返回 false 表示无法打开（调用方提示复制链接）。
  Future<bool> openDownloadPage(String url) async {
    if (!(url.startsWith('https://') || url.startsWith('http://'))) {
      return false;
    }
    if (kIsWeb) {
      return openUrlInBrowser(url);
    }
    try {
      final result = await _channel.invokeMethod<dynamic>('openUrl', {
        'url': url,
      });
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
