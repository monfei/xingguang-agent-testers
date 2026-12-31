import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/services/app_update_service.dart';

void main() {
  Map<String, dynamic> baseConfig({
    int build = 180,
    String version = '1.1.60',
    String url = 'https://example.test/app.apk',
    bool enabled = true,
    bool force = false,
  }) =>
      {
        'build': build,
        'version': version,
        'download_url': url,
        'update_prompt_url': url,
        'update_prompt_enabled': enabled,
        'force_update': force,
        'update_prompt_title': '安卓版本更新',
        'update_prompt_content': '更新内容',
      };

  test('returns update info when server build is newer', () {
    final info = AppUpdateService.parseConfig(
      {'app_config_by_app': {'com.xingguangzhilian.live': baseConfig()}},
      packageName: 'com.xingguangzhilian.live',
      currentVersion: '1.1.55',
      currentBuild: 156,
    );
    expect(info, isNotNull);
    expect(info!.version, '1.1.60');
    expect(info.build, 180);
    expect(info.downloadUrl, 'https://example.test/app.apk');
    expect(info.title, '安卓版本更新');
    expect(info.forceUpdate, isFalse);
  });

  test('returns null when already up to date or no download url', () {
    expect(
      AppUpdateService.parseConfig(
        {'app_config_by_app': {'com.xingguangzhilian.live': baseConfig(build: 156)}},
        packageName: 'com.xingguangzhilian.live',
        currentVersion: '1.1.55',
        currentBuild: 156,
      ),
      isNull,
    );
    expect(
      AppUpdateService.parseConfig(
        {'app_config_by_app': {'com.xingguangzhilian.live': baseConfig(url: '')}},
        packageName: 'com.xingguangzhilian.live',
        currentVersion: '1.1.55',
        currentBuild: 156,
      ),
      isNull,
    );
  });

  test('supports force update, package fallback and app_config fallback', () {
    final forced = AppUpdateService.parseConfig(
      {
        'app_config_by_app': {
          'com.xingguangzhilian.live': baseConfig(enabled: false, force: true),
        },
      },
      packageName: 'com.other.pkg',
      currentVersion: '1.1.55',
      currentBuild: 156,
    );
    expect(forced, isNotNull);
    expect(forced!.forceUpdate, isTrue);

    final fallback = AppUpdateService.parseConfig(
      {'app_config': baseConfig()},
      packageName: 'x',
      currentVersion: '1.1.55',
      currentBuild: 156,
    );
    expect(fallback, isNotNull);
  });

  test('parses the flat /api/app/version response body', () {
    final body = jsonEncode({
      'tuijian': '1.0.18',
      'app_config_by_app': {
        'com.xingguangzhilian.live': baseConfig(),
      },
    });
    final info = AppUpdateService.parseResponseBody(
      body,
      packageName: 'com.xingguangzhilian.live',
      currentVersion: '1.1.55',
      currentBuild: 156,
    );
    expect(info, isNotNull);
    expect(info!.build, 180);
    expect(info.downloadUrl, 'https://example.test/app.apk');

    expect(
      AppUpdateService.parseResponseBody(
        'not json',
        packageName: 'com.xingguangzhilian.live',
        currentVersion: '1.1.55',
        currentBuild: 156,
      ),
      isNull,
    );
  });

  test('iOS ignores android APK update urls and only uses update_prompt_ios_url', () {
    final androidOnly = AppUpdateService.parseConfig(
      {'app_config_by_app': {'com.xingguangzhilian.live': baseConfig()}},
      packageName: 'com.xingguangzhilian.live',
      currentVersion: '1.1.210',
      currentBuild: 311,
      isIOS: true,
    );
    expect(androidOnly, isNull);

    final withIosUrl = AppUpdateService.parseConfig(
      {
        'app_config_by_app': {
          'com.xingguangzhilian.live': {
            ...baseConfig(build: 400, version: '1.1.300'),
            'update_prompt_ios_url': 'https://apps.apple.com/app/id1234567890',
          },
        },
      },
      packageName: 'com.xingguangzhilian.live',
      currentVersion: '1.1.210',
      currentBuild: 311,
      isIOS: true,
    );
    expect(withIosUrl, isNotNull);
    expect(
      withIosUrl!.downloadUrl,
      'https://apps.apple.com/app/id1234567890',
    );
    // Android still uses the APK prompt URL.
    final android = AppUpdateService.parseConfig(
      {
        'app_config_by_app': {
          'com.xingguangzhilian.live': baseConfig(build: 400, version: '1.1.300'),
        },
      },
      packageName: 'com.xingguangzhilian.live',
      currentVersion: '1.1.210',
      currentBuild: 311,
    );
    expect(android, isNotNull);
    expect(android!.downloadUrl, 'https://example.test/app.apk');
  });
}
