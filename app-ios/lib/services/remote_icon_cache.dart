import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/app_config.dart';

/// Disk cache for remote gift icons / level icons.
///
/// 对齐原版 v1.1.60：礼物图标不内置在 APK 里，走服务器 `/img/gifticon/`；
/// 等级图标走原版 CDN。下载一次后缓存在 App 临时目录，避免重复拉取。
class RemoteIconCache {
  RemoteIconCache._();

  static final Map<String, Future<File?>> _inflight = {};

  static Future<File?> _fileForUrl(String url, String cacheKey) async {
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/remote_icons/$cacheKey');
      if (await file.exists() && await file.length() > 0) {
        return file;
      }
      final existing = _inflight[cacheKey];
      if (existing != null) return await existing;
      final fut = _download(url, file);
      _inflight[cacheKey] = fut;
      try {
        return await fut;
      } finally {
        _inflight.remove(cacheKey);
      }
    } catch (_) {
      // Missing plugins in tests / no cache dir: caller shows fallback icon.
      return null;
    }
  }

  static Future<File?> _download(String url, File file) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      await file.parent.create(recursive: true);
      final req = await client.getUrl(Uri.parse(url));
      final resp = await req.close().timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) {
        return null;
      }
      final bytes = await resp
          .fold<List<int>>(<int>[], (a, b) => a..addAll(b))
          .timeout(const Duration(seconds: 15));
      if (bytes.isEmpty) return null;
      final tmp = File('${file.path}.part');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(file.path);
      return file;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Server URL for a gift icon (`/img/gifticon/<dir>/<file>`), with the file
  /// name URL-encoded (Chinese names).
  static String giftUrl(String directory, String imageFile) {
    final base = AppConfig.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
    return '$base/img/gifticon/${Uri.encodeComponent(directory)}/'
        '${Uri.encodeComponent(imageFile)}';
  }

  static Future<File?> giftIconFile(String directory, String imageFile) =>
      _fileForUrl(giftUrl(directory, imageFile), 'gift/$directory/$imageFile');

  /// 原版等级图标 URL：`<api>/img/levelicon/<path>`（v2~v10 真实图标）。
  static String levelIconUrl(String path) {
    final base = AppConfig.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
    return '$base/img/levelicon/$path';
  }

  static Future<File?> levelIconFile(String path) =>
      urlFile(levelIconUrl(path));

  /// 清理等级图标（webp）磁盘缓存。
  static Future<void> clearLevelIcons() async {
    try {
      final dir = await getTemporaryDirectory();
      final root = Directory('${dir.path}/remote_icons/url');
      if (!await root.exists()) return;
      await for (final e in root.list()) {
        if (e is File && e.path.toLowerCase().endsWith('.webp')) {
          try {
            await e.delete();
          } catch (_) {}
        }
      }
    } catch (_) {
      // Missing plugins in tests / no cache dir: ignore.
    }
  }

  /// Cache any absolute URL (e.g. original CDN level icons).
  static Future<File?> urlFile(String url) {
    var hash = 17;
    for (final c in url.codeUnits) {
      hash = (hash * 31 + c) & 0x7fffffff;
    }
    final name = url.split('/').last;
    return _fileForUrl(url, 'url/${hash}_$name');
  }
}
