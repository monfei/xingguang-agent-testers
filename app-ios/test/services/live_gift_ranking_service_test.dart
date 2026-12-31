import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:xingguangzhilian/core/api_client.dart';
import 'package:xingguangzhilian/models/live_gift_ranking.dart';
import 'package:xingguangzhilian/services/live_gift_ranking_service.dart';

void main() {
  setUp(LiveGiftRankingService.clearCache);

  ApiClient clientReturning(Map<String, dynamic> body, {int status = 200}) {
    return ApiClient(
      baseUrl: 'http://example.test',
      client: MockClient((_) async => http.Response(
            jsonEncode(body),
            status,
            headers: {'content-type': 'application/json; charset=utf-8'},
          )),
    );
  }

  test('fetch parses, sorts and caches live gift ranking entries', () async {
    var calls = 0;
    final api = ApiClient(
      baseUrl: 'http://example.test',
      client: MockClient((req) async {
        calls++;
        expect(req.url.path, '/api/v2/live-gift-ranking');
        expect(req.url.queryParameters['source'], 'room42');
        expect(req.headers['Authorization'], 'Bearer t1');
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'source': 'room42',
              'items': [
                {
                  'rank': 2,
                  'avatarUrl': 'https://p3.douyinpic.com/2.jpg',
                  'payLevel': 30,
                  'fansLevel': 12,
                },
                {
                  'rank': 1,
                  'avatar_url': 'https://p3.douyinpic.com/1.jpg',
                  'pay_level': 52,
                  'fans_level': 20,
                },
                {'rank': 0, 'avatarUrl': 'bad'},
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    final service = LiveGiftRankingService(api: api);
    final items = await service.fetch(token: 't1', source: 'room42');
    expect(items.length, 2);
    expect(items.first.rank, 1);
    expect(items.first.avatarUrl, 'https://p3.douyinpic.com/1.jpg');
    expect(items.first.payLevel, 52);
    expect(items.first.fansLevel, 20);
    // 30 秒内命中缓存，不再发请求。
    final again = await service.fetch(token: 't1', source: 'room42');
    expect(again.length, 2);
    expect(calls, 1);
  });

  test('sanitizeRankingSource only accepts rid/roomId/share link ids', () {
    expect(sanitizeRankingSource('  room42  '), 'room42');
    expect(sanitizeRankingSource('https://live.douyin.com/123456'), '123456');
    expect(sanitizeRankingSource('room_id=7123456789012345678'), '7123456789012345678');
    expect(sanitizeRankingSource('<script>alert(1)</script>'), '');
    expect(sanitizeRankingSource('x' * 600), '');
    expect(
      LiveGiftRankingEntry.sanitizeAvatarUrl('https://p3.douyinpic.com/a.jpg'),
      'https://p3.douyinpic.com/a.jpg',
    );
    expect(LiveGiftRankingEntry.sanitizeAvatarUrl('http://p3.douyinpic.com/a.jpg'), isNull);
    expect(LiveGiftRankingEntry.sanitizeAvatarUrl('https://evil.test/a.jpg'), isNull);
  });

  test('fetch returns empty on error and when token/source missing', () async {
    final api = clientReturning(
      {
        'success': false,
        'error': {'code': 'UPSTREAM', 'message': 'boom'},
      },
      status: 500,
    );
    final service = LiveGiftRankingService(api: api);
    expect(await service.fetch(token: 't1', source: 'room42'), isEmpty);
    expect(await service.fetch(token: '', source: 'room42'), isEmpty);
    expect(await service.fetch(token: 't1', source: '  '), isEmpty);
  });
}
