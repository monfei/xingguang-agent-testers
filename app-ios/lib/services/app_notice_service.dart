import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_config.dart';
import 'app_update_service.dart';

class AppNoticeConfig {
  const AppNoticeConfig({
    required this.startupEnabled,
    required this.title,
    required this.content,
    required this.url,
    required this.buttonText,
    required this.frequency,
    required this.bannerEnabled,
    required this.bannerUrl,
    required this.bannerLink,
  });

  final bool startupEnabled;
  final String title;
  final String content;
  final String url;
  final String buttonText;
  final String frequency;
  final bool bannerEnabled;
  final String bannerUrl;
  final String bannerLink;
}

class AppNoticeService {
  const AppNoticeService();

  Future<AppNoticeConfig?> fetch() async {
    try {
      final response = await http
          .get(Uri.parse('${AppConfig.apiBaseUrl}/api/app/version'))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map) return null;
      Map<String, dynamic>? cfg;
      final byApp = decoded['app_config_by_app'];
      if (byApp is Map) {
        String? packageName;
        try {
          packageName = (await PackageInfo.fromPlatform()).packageName;
        } catch (_) {
          packageName = null;
        }
        var raw = packageName == null ? null : byApp[packageName];
        if (raw == null) {
          final entries = byApp.values.whereType<Map>().toList();
          if (entries.length == 1) raw = entries.first;
        }
        if (raw is Map) cfg = raw.cast<String, dynamic>();
      }
      if (cfg == null && decoded['app_config'] is Map) {
        cfg = (decoded['app_config'] as Map).cast<String, dynamic>();
      }
      if (cfg == null) return null;
      return AppNoticeConfig(
        startupEnabled: cfg['startup_notice_enabled'] == true,
        title: '${cfg['startup_notice_title'] ?? ''}'.trim(),
        content: '${cfg['startup_notice_content'] ?? ''}'.trim(),
        url: '${cfg['startup_notice_url'] ?? ''}'.trim(),
        buttonText: '${cfg['startup_notice_button_text'] ?? ''}'.trim(),
        frequency: '${cfg['startup_notice_frequency'] ?? 'once_day'}'.trim(),
        bannerEnabled: cfg['activity_banner_enabled'] == true,
        bannerUrl: '${cfg['activity_banner_url'] ?? ''}'.trim(),
        bannerLink: '${cfg['activity_banner_link'] ?? ''}'.trim(),
      );
    } catch (_) {
      return null;
    }
  }

  /// 启动公告：按后台配置的频次（每次/每天/每个版本一次）弹出。
  Future<void> showStartupNoticeIfNeeded(BuildContext context) async {
    final cfg = await fetch();
    if (cfg == null || !cfg.startupEnabled || cfg.content.isEmpty) return;
    if (!context.mounted) return;
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final day = '${now.year}-${now.month}-${now.day}';
    final sig = _hash('${cfg.title}|${cfg.content}|${cfg.url}');
    final key = 'startup_notice_seen_$sig';
    final mode = cfg.frequency.isEmpty ? 'once_day' : cfg.frequency;
    if (mode == 'once') {
      if (prefs.getString(key) == '1') return;
    } else if (mode == 'once_version') {
      final versionKey = '$key@${AppConfig.versionName}';
      if (prefs.getString(versionKey) == '1') return;
      await prefs.setString(versionKey, '1');
    } else if (mode == 'always') {
      // 每次启动都显示。
    } else {
      if (prefs.getString(key) == day) return;
      await prefs.setString(key, day);
    }
    if (mode == 'once') await prefs.setString(key, '1');
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: Text(
          cfg.title.isEmpty ? '公告' : cfg.title,
          style: const TextStyle(color: Colors.white),
        ),
        content: SingleChildScrollView(
          child: Text(
            cfg.content,
            key: const Key('startupNoticeContent'),
            style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
          ),
        ),
        actions: [
          if (cfg.url.isNotEmpty)
            TextButton(
              onPressed: () {
                const AppUpdateService().openDownloadPage(cfg.url);
              },
              child: Text(cfg.buttonText.isEmpty ? '查看' : cfg.buttonText),
            ),
          TextButton(
            key: const Key('startupNoticeConfirmButton'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(cfg.url.isEmpty ? (cfg.buttonText.isEmpty ? '知道了' : cfg.buttonText) : '关闭'),
          ),
        ],
      ),
    );
  }

  static String _hash(String value) {
    var hash = 17;
    for (final c in value.codeUnits) {
      hash = (hash * 31 + c) & 0x7fffffff;
    }
    return hash.toRadixString(16);
  }
}
