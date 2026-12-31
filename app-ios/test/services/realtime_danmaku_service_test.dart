import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/services/danmaku_engine.dart';
import 'package:xingguangzhilian/services/realtime_danmaku_service.dart';

Future<void> waitFor(bool Function() predicate) async {
  final deadline = DateTime.now().add(const Duration(seconds: 3));
  while (!predicate()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for condition');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  test('default status is waiting for realtime danmaku', () {
    final service = RealtimeDanmakuService();
    addTearDown(service.dispose);
    expect(service.statusMessage, RealtimeDanmakuService.statusWaiting);
    expect(service.isConnected, isFalse);
  });

  test('parses v1.1.77 status/event frames and emits danmaku items', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      socket.add(jsonEncode({'type': 'status', 'status': 'polling'}));
      socket.add(jsonEncode({
        'type': 'event',
        'method': 'WebcastChatMessage',
        'content': '历史消息',
        'history': true,
      }));
      socket.add(jsonEncode({'type': 'ready'}));
      socket.add(jsonEncode({
        'type': 'danmaku',
        'data': {'nickname': '观众甲', 'content': '来了'},
      }));
      socket.add(jsonEncode({
        'type': 'status',
        'status': 'failed',
        'message': '直播已结束',
      }));
      socket.add(jsonEncode({'type': 'status', 'status': 'stopped'}));
    });

    final service = RealtimeDanmakuService();
    addTearDown(service.dispose);
    final received = <DanmakuItem>[];
    final sub = service.stream.listen(received.add);
    addTearDown(sub.cancel);

    await service.connect(
      baseUrl: 'http://127.0.0.1:${server.port}',
      wsUrl: '/api/danmaku/ws',
    );
    await waitFor(() => service.statusMessage == RealtimeDanmakuService.statusEnded);
    expect(received, hasLength(1));
    expect(received.first.nickname, '观众甲');
    expect(received.first.content, '来了');
    expect(service.isConnected, isFalse);
  });

  test('history and polled events map to v1.1.77 status copy', () async {
    final seen = <String>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      socket.add(jsonEncode({
        'type': 'event',
        'method': 'WebcastChatMessage',
        'content': '历史一',
        'history': true,
      }));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      socket.add(jsonEncode({
        'type': 'event',
        'method': 'WebcastChatMessage',
        'content': '轮询一',
        'polled': true,
      }));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      socket.add(jsonEncode({
        'type': 'event',
        'method': 'WebcastChatMessage',
        'content': '实时一',
      }));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      socket.add(jsonEncode({'type': 'status', 'status': 'failed', 'message': '开播失败'}));
    });

    final service = RealtimeDanmakuService();
    addTearDown(service.dispose);
    service.addListener(() {
      final message = service.statusMessage;
      if (seen.isEmpty || seen.last != message) seen.add(message);
    });
    await service.connect(
      baseUrl: 'http://127.0.0.1:${server.port}',
      wsUrl: '/api/danmaku/ws',
    );
    await waitFor(() => seen.contains('开播失败'));
    expect(seen, contains(RealtimeDanmakuService.statusHistoryWaiting));
    expect(seen, contains(RealtimeDanmakuService.statusPolling));
    expect(seen, contains(RealtimeDanmakuService.statusConnected));
  });
}
