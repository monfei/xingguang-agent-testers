import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/services/gift_video_cache.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('downloads large gift videos with parallel range requests and merges', () async {
    HttpOverrides.global = null;
    final total = 2 * 1024 * 1024 + 1234;
    final data = List<int>.generate(total, (i) => (i * 31 + 7) & 0xff);
    final rangeHeaders = <String>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final sub = server.listen((req) async {
      final range = req.headers.value(HttpHeaders.rangeHeader);
      if (req.method == 'HEAD') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.set(HttpHeaders.contentLengthHeader, total);
        req.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
        await req.response.close();
        return;
      }
      if (range != null && range.startsWith('bytes=')) {
        rangeHeaders.add(range);
        final parts = range.substring(6).split('-');
        final start = int.parse(parts[0]);
        final end = int.parse(parts[1]);
        req.response.statusCode = HttpStatus.partialContent;
        req.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$end/$total',
        );
        req.response.headers.set(
          HttpHeaders.contentLengthHeader,
          end - start + 1,
        );
        req.response.add(data.sublist(start, end + 1));
        await req.response.close();
        return;
      }
      req.response.statusCode = HttpStatus.ok;
      req.response.headers.set(HttpHeaders.contentLengthHeader, total);
      req.response.add(data);
      await req.response.close();
    });

    final tempDir = await Directory.systemTemp.createTemp('gift_video_cache_test_');
    GiftVideoCache.debugCacheDir = tempDir;
    addTearDown(() async {
      GiftVideoCache.debugCacheDir = null;
      await sub.cancel();
      await server.close(force: true);
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final file = await GiftVideoCache.obtain(
      'http://127.0.0.1:${server.port}/video.mp4',
    ).timeout(const Duration(seconds: 30));
    expect(await file.length(), total);
    expect(await file.readAsBytes(), data);
    // 4 个分段请求，证明走了并行 Range 下载。
    expect(rangeHeaders.length, 4);
    expect(rangeHeaders.every((r) => r.startsWith('bytes=')), isTrue);
  });
}
