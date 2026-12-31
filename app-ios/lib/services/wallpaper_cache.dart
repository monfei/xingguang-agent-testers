import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// 直播间服务器壁纸本地缓存：图片、缩略图和动态壁纸视频首次完整下载到
/// 应用私有目录后，之后直接读取本地文件（与礼物特效视频缓存机制一致）。
class WallpaperCache {
  WallpaperCache._();

  static const int _minValidBytes = 16;
  static final Map<String, Future<File>> _inflight = {};

  /// 测试用：覆盖缓存目录，避免依赖 path_provider 平台通道。
  @visibleForTesting
  static Directory? overrideDirectory;

  static bool isRemoteUrl(String value) =>
      value.startsWith('http://') || value.startsWith('https://');

  static String _stableHash(String input) {
    // FNV-1a 32-bit，跨进程稳定，用于避免同名文件冲突。
    var hash = 0x811c9dc5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  static String _safeFileName(String url) {
    String last = '';
    String parent = '';
    try {
      final segments = Uri.parse(url).pathSegments;
      if (segments.isNotEmpty) {
        last = Uri.decodeComponent(segments.last);
      }
      if (segments.length > 1) {
        parent = Uri.decodeComponent(segments[segments.length - 2]);
      }
    } catch (_) {
      // Fall through to hash-only name below.
    }
    final baseName = parent == 'thumbs' ? 'thumb_$last' : last;
    final safe = baseName.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_');
    final hash = _stableHash(url);
    final dot = safe.lastIndexOf('.');
    if (dot > 0) {
      return '${safe.substring(0, dot)}_$hash${safe.substring(dot)}';
    }
    if (safe.isNotEmpty) return '${safe}_$hash';
    return hash;
  }

  static Future<Directory> _cacheDir() async {
    final override = overrideDirectory;
    final dir = override ??
        Directory(
          '${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}wallpaper_cache',
        );
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// 获取壁纸/缩略图本地文件：已缓存直接返回；否则完整下载完成后返回。
  static Future<File> obtain(String url) {
    final existing = _inflight[url];
    if (existing != null) return existing;
    final future = _obtain(url);
    _inflight[url] = future;
    future.then<void>(
      (_) {
        _inflight.remove(url);
      },
      onError: (_) {
        _inflight.remove(url);
      },
    );
    return future;
  }

  static Future<File> _obtain(String url) async {
    final dir = await _cacheDir();
    final file = File('${dir.path}${Platform.pathSeparator}${_safeFileName(url)}');
    if (await file.exists() && await file.length() > _minValidBytes) {
      return file;
    }
    final client = http.Client();
    final part = File('${file.path}.part');
    try {
      final request = http.Request('GET', Uri.parse(url));
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final expected = response.contentLength;
      if (await part.exists()) await part.delete();
      final sink = part.openWrite();
      var received = 0;
      try {
        await for (final chunk
            in response.stream.timeout(const Duration(seconds: 90))) {
          sink.add(chunk);
          received += chunk.length;
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (expected != null && expected > 0 && received != expected) {
        throw const HttpException('下载不完整');
      }
      if (received < _minValidBytes) {
        throw const HttpException('壁纸文件无效');
      }
      if (await file.exists()) await file.delete();
      await part.rename(file.path);
      return file;
    } catch (_) {
      try {
        if (await part.exists()) await part.delete();
      } catch (_) {
        // Ignore cleanup failure.
      }
      rethrow;
    } finally {
      client.close();
    }
  }

  /// 清理已下载的壁纸缓存。
  static Future<void> clear() async {
    _inflight.clear();
    try {
      final dir = await _cacheDir();
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {
      // Ignore cache cleanup failures.
    }
  }
}
