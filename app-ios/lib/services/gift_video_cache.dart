import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// 礼物特效视频本地缓存：首次完整下载到应用私有目录后再播放，之后直接读本地文件。
/// 大文件优先使用多连接分段下载（HTTP Range），失败时退回单连接下载。
class GiftVideoCache {
  GiftVideoCache._();

  static const int _parallelThresholdBytes = 1024 * 1024;
  static const int _parallelConnections = 4;
  static final Map<String, Future<File>> _inflight = {};

  /// 测试钩子：指定缓存目录，避免依赖 path_provider。
  @visibleForTesting
  static Directory? debugCacheDir;

  static String _safeFileName(String url) {
    try {
      final uri = Uri.parse(url);
      final seg = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
      final decoded = Uri.decodeComponent(seg);
      final safe = decoded.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_');
      if (safe.isNotEmpty) return safe;
    } catch (_) {
      // Fall back to a stable hash-like name below.
    }
    return 'gift_${url.hashCode.abs()}.mp4';
  }

  static Future<Directory> _cacheDir() async {
    final debug = debugCacheDir;
    if (debug != null) {
      if (!await debug.exists()) await debug.create(recursive: true);
      return debug;
    }
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/gift_effect_videos');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// 清空本地特效视频缓存。
  static Future<void> clear() async {
    try {
      final dir = await _cacheDir();
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // Ignore cleanup failure.
    }
  }

  /// 获取特效视频本地文件：已缓存直接返回；否则完整下载完成后返回。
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

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Ignore cleanup failure.
    }
  }

  static Future<File> _obtain(String url) async {
    final dir = await _cacheDir();
    final file = File('${dir.path}/${_safeFileName(url)}');
    if (await file.exists() && await file.length() > 1000) {
      return file;
    }
    final client = http.Client();
    final part = File('${file.path}.part');
    try {
      await _deleteQuietly(part);
      var done = false;
      final uri = Uri.parse(url);
      final total = await _probeLength(client, uri);
      if (total != null && total >= _parallelThresholdBytes) {
        try {
          await _downloadParallel(client, uri, part, total);
          done = true;
        } catch (_) {
          await _deleteQuietly(part);
        }
      }
      if (!done) {
        await _downloadSingle(client, uri, part);
      }
      final received = await part.length();
      if (received < 100) {
        throw const HttpException('视频文件无效');
      }
      if (await file.exists()) await file.delete();
      await part.rename(file.path);
      return file;
    } catch (_) {
      await _deleteQuietly(part);
      rethrow;
    } finally {
      client.close();
    }
  }

  static Future<int?> _probeLength(http.Client client, Uri uri) async {
    try {
      final req = http.Request('HEAD', uri);
      final response = await client.send(req).timeout(const Duration(seconds: 10));
      await response.stream.drain<void>();
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final len = response.contentLength;
      if (len == null || len <= 0) return null;
      final acceptRanges = response.headers['accept-ranges'] ?? '';
      if (acceptRanges.isNotEmpty && acceptRanges.toLowerCase() != 'bytes') {
        return null;
      }
      return len;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _downloadSingle(
    http.Client client,
    Uri uri,
    File part,
  ) async {
    final request = http.Request('GET', uri);
    final response = await client.send(request).timeout(const Duration(seconds: 30));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    final expected = response.contentLength;
    final sink = part.openWrite();
    var received = 0;
    try {
      await for (final chunk in response.stream.timeout(const Duration(seconds: 60))) {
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
  }

  static Future<void> _downloadParallel(
    http.Client client,
    Uri uri,
    File part,
    int total,
  ) async {
    final chunkSize = (total / _parallelConnections).ceil();
    final segments = <File>[];
    final errors = <Object>[];
    var aborted = false;
    var downloaded = 0;

    Future<void> worker(int index, int start, int end) async {
      final expected = end - start + 1;
      if (expected <= 0) return;
      final seg = File('${part.path}.seg$index');
      segments.add(seg);
      try {
        final req = http.Request('GET', uri);
        req.headers['Range'] = 'bytes=$start-$end';
        final response =
            await client.send(req).timeout(const Duration(seconds: 30));
        if (response.statusCode != 206) {
          await response.stream.drain<void>();
          throw HttpException('HTTP ${response.statusCode}');
        }
        final sink = seg.openWrite();
        var got = 0;
        try {
          await for (final chunk in response.stream.timeout(
            const Duration(seconds: 60),
          )) {
            if (aborted) {
              throw const HttpException('aborted');
            }
            sink.add(chunk);
            got += chunk.length;
            downloaded += chunk.length;
          }
          await sink.flush();
        } finally {
          await sink.close();
        }
        if (got != expected) {
          throw const HttpException('分段下载不完整');
        }
      } catch (e) {
        aborted = true;
        errors.add(e);
      }
    }

    final workers = <Future<void>>[];
    for (var i = 0; i < _parallelConnections; i++) {
      final start = i * chunkSize;
      if (start >= total) break;
      final end = math.min(total - 1, start + chunkSize - 1);
      workers.add(worker(i, start, end));
    }
    await Future.wait(workers);

    if (errors.isNotEmpty || downloaded != total) {
      for (final seg in segments) {
        await _deleteQuietly(seg);
      }
      throw errors.isNotEmpty
          ? HttpException('分段下载失败：${errors.first}')
          : const HttpException('分段下载不完整');
    }

    final sink = part.openWrite();
    try {
      for (final seg in segments) {
        await sink.addStream(seg.openRead());
      }
      await sink.flush();
    } finally {
      await sink.close();
      for (final seg in segments) {
        await _deleteQuietly(seg);
      }
    }
    final length = await part.length();
    if (length != total) {
      throw const HttpException('分段合并后大小不一致');
    }
  }
}
