import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/services/wallpaper_cache.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  HttpOverrides? previousOverrides;

  setUp(() {
    // Flutter 测试会注入拦截 HttpClient（所有请求返回 400），这里恢复真实
    // HttpClient 以便访问本机 HttpServer 验证磁盘缓存。
    previousOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    tempDir = Directory.systemTemp.createTempSync('wp-cache-test-');
    WallpaperCache.overrideDirectory = tempDir;
  });

  tearDown(() {
    WallpaperCache.overrideDirectory = null;
    HttpOverrides.global = previousOverrides;
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<HttpServer> serveBytes(List<int> body, {List<int>? requests}) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests?.add(1);
      request.response.headers.contentLength = body.length;
      request.response.add(body);
      await request.response.close();
    });
    return server;
  }

  test('first download is cached and subsequent calls reuse local file', () async {
    final body = List<int>.generate(256, (i) => i % 251);
    final requests = <int>[];
    final server = await serveBytes(body, requests: requests);
    addTearDown(() => server.close(force: true));
    final url = 'http://127.0.0.1:${server.port}/media/wallpapers/a.jpg';

    final results = await Future.wait([
      WallpaperCache.obtain(url),
      WallpaperCache.obtain(url),
    ]);
    expect(results[0].path, results[1].path);
    expect(await results[0].readAsBytes(), body);
    expect(requests.length, 1);

    final again = await WallpaperCache.obtain(url);
    expect(again.path, results[0].path);
    expect(requests.length, 1);

    // 视频缩略图与主文件同名不同目录时缓存文件互不覆盖。
    final thumbUrl =
        'http://127.0.0.1:${server.port}/media/wallpapers/thumbs/a.jpg';
    final thumb = await WallpaperCache.obtain(thumbUrl);
    expect(thumb.path, isNot(results[0].path));
    expect(await thumb.exists(), isTrue);

    await WallpaperCache.clear();
    expect(await results[0].exists(), isFalse);
  });

  test('HTTP errors fail and do not leave cached files', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      request.response.statusCode = 404;
      await request.response.close();
    });
    final url = 'http://127.0.0.1:${server.port}/media/wallpapers/missing.jpg';
    await expectLater(WallpaperCache.obtain(url), throwsA(isA<Exception>()));
    final files = tempDir.listSync();
    expect(files, isEmpty);
  });
}
