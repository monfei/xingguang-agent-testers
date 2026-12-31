import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xingguangzhilian/core/api_client.dart';
import 'package:xingguangzhilian/services/capture_log_service.dart';

void main() {
  final service = CaptureLogService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    service.debugSetUploadEnabled(true);
    service.setToken(null);
    service.clearCaptureContext();
    await service.flush();
  });

  tearDown(() {
    service.debugSetUploadEnabled(false);
    service.setToken(null);
    service.clearCaptureContext();
  });

  test('persists capture logs and uploads them with the session token', () async {
    final requests = <http.Request>[];
    service.debugConfigure(
      api: ApiClient(
        baseUrl: 'https://api.example.test',
        client: MockClient((request) async {
          requests.add(request);
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {'accepted': 1},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
    );
    service.setCaptureContext(
      input: 'https://v.douyin.com/abc/',
      roomId: '123',
      webRid: 'abc',
      nickname: '主播',
    );
    await service.log(
      'stream_play_failed',
      '直播源网络连接失败',
      detail: {'url': 'https://pull.example.test/live.m3u8', 'code': 403},
    );
    final prefs = await SharedPreferences.getInstance();
    final pendingBefore = jsonDecode(prefs.getString('capture_logs_pending_v1')!) as List;
    expect(pendingBefore, hasLength(1));
    expect(pendingBefore.first['stage'], 'stream_play_failed');
    expect(pendingBefore.first['context']['roomId'], '123');

    service.setToken('token-1');
    await service.flush();

    expect(requests, hasLength(1));
    expect(requests.first.url.path, '/api/v2/capture/logs');
    expect(requests.first.headers['Authorization'], 'Bearer token-1');
    final payload = jsonDecode(requests.first.body) as Map<String, dynamic>;
    final logs = payload['logs'] as List;
    expect(logs, hasLength(1));
    expect(logs.first['stage'], 'stream_play_failed');
    expect(logs.first['input'], 'https://v.douyin.com/abc/');
    expect(logs.first['detail']['code'], 403);

    final pendingAfter = jsonDecode(prefs.getString('capture_logs_pending_v1')!) as List;
    expect(pendingAfter, isEmpty);
  });

  test('keeps failed uploads queued and removes them after a retry succeeds', () async {
    var shouldFail = true;
    var calls = 0;
    service.debugConfigure(
      api: ApiClient(
        baseUrl: 'https://api.example.test',
        client: MockClient((request) async {
          calls += 1;
          if (shouldFail) {
            return http.Response(
              jsonEncode({
                'success': false,
                'error': {'code': 'SERVER_ERROR', 'message': '失败'},
              }),
              500,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {'accepted': 1},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
    );
    await service.log('parse_failed', '不是有效的直播间链接');
    service.setToken('token-2');
    await service.flush();
    expect(calls, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(
      jsonDecode(prefs.getString('capture_logs_pending_v1')!) as List,
      hasLength(1),
    );

    shouldFail = false;
    await service.flush();
    expect(calls, 2);
    expect(
      jsonDecode(prefs.getString('capture_logs_pending_v1')!) as List,
      isEmpty,
    );
  });

  test('logout clears pending logs and capture context', () async {
    service.debugConfigure(
      api: ApiClient(
        baseUrl: 'https://api.example.test',
        client: MockClient((request) async => http.Response('{}', 500)),
      ),
    );
    service.setCaptureContext(input: 'https://v.douyin.com/abc/', roomId: '123');
    await service.log('stream_play_failed', '连接失败');
    final prefs = await SharedPreferences.getInstance();
    expect(
      jsonDecode(prefs.getString('capture_logs_pending_v1')!) as List,
      hasLength(1),
    );
    final first = (jsonDecode(prefs.getString('capture_logs_pending_v1')!) as List).single as Map;
    expect(first['id'], isA<String>());

    service.setToken(null);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(
      jsonDecode(prefs.getString('capture_logs_pending_v1')!) as List,
      isEmpty,
    );
    await service.log('parse_failed', '无上下文');
    final entry = (jsonDecode(prefs.getString('capture_logs_pending_v1')!) as List).single as Map;
    expect(entry.containsKey('input'), isFalse);
    expect(entry.containsKey('context'), isFalse);
  });

  test('does not upload capture logs by default when debug switch is off', () async {
    service.debugSetUploadEnabled(false);
    var calls = 0;
    service.debugConfigure(
      api: ApiClient(
        baseUrl: 'https://api.example.test',
        client: MockClient((request) async {
          calls += 1;
          return http.Response(
            jsonEncode({'success': true, 'data': {'accepted': 1}}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
    );
    await service.log('parse_failed', '未开启调试上传');
    service.setToken('token-off');
    await service.flush();
    expect(calls, 0);
    final prefs = await SharedPreferences.getInstance();
    final pending = prefs.getString('capture_logs_pending_v1');
    expect(pending == null ? const [] : jsonDecode(pending), isEmpty);
    // 本地历史仍然保留，便于用户反馈时导出。
    final history = jsonDecode(prefs.getString('capture_logs_history_v1')!) as List;
    expect(history, hasLength(1));

    // 打开调试开关后再记录并 flush 才会上传。
    service.debugSetUploadEnabled(true);
    await service.log('parse_failed', '开启调试上传');
    await service.flush();
    expect(calls, 1);
  });

  test('safeUrl strips stream signatures and query strings', () {
    expect(
      CaptureLogService.safeUrl(
        'https://pull.example.test/live/stream.m3u8?expire=1&sign=secret',
      ),
      'https://pull.example.test/live/stream.m3u8',
    );
    expect(CaptureLogService.safeUrl(''), '');
  });
}
