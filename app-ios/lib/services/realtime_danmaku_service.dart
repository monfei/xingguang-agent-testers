import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'capture_log_service.dart';
import 'danmaku_engine.dart';

int _asInt(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

/// Parses one realtime danmaku / gift message from the backend WS feed.
/// Supports both the original field names (`self`, `fanLevel`, `hasMember`,
/// `giftName`, `giftIcon`, `giftCount`) and snake_case variants.
DanmakuItem parseDanmakuItem(Map item) {
  final giftName = item['giftName'] ?? item['gift_name'];
  final giftCount = _asInt(item['giftCount'] ?? item['gift_count']);
  final rawContent = '${item['content'] ?? ''}';
  final content = rawContent.isEmpty && giftName is String && giftName.isNotEmpty
      ? '送出$giftName'
      : rawContent;
  return DanmakuItem(
    level: _asInt(item['level']),
    fanClub: _asInt(
      item['fanLevel'] ?? item['fanClub'] ?? item['fan_level'] ?? item['fan_club'],
    ),
    isVip: item['hasMember'] == true ||
        item['isMember'] == true ||
        item['isVip'] == true ||
        item['is_vip'] == true,
    isAdmin: item['isAdmin'] == true || item['is_admin'] == true,
    hasMember: item['hasMember'] == true ||
        item['has_member'] == true ||
        item['isMember'] == true ||
        item['is_member'] == true,
    isHost: item['isHostDanmaku'] == true ||
        item['is_host_danmaku'] == true ||
        item['isHost'] == true ||
        item['is_host'] == true,
    nickname: '${item['nickname'] ?? ''}',
    content: content,
    isSelf: item['self'] == true,
    giftName: giftName is String && giftName.isNotEmpty ? giftName : null,
    giftIcon: item['giftIcon'] is String ? item['giftIcon'] as String : null,
    giftCount: giftCount > 0 ? giftCount : null,
  );
}

/// Connects to the backend `/api/danmaku/ws` realtime danmaku feed.
class RealtimeDanmakuService extends ChangeNotifier {
  final StreamController<DanmakuItem> _controller =
      StreamController<DanmakuItem>.broadcast();
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  bool _connected = false;
  bool _disposed = false;
  String _statusMessage = statusWaiting;

  static const String statusWaiting = '正在等待实时弹幕…';
  static const String statusConnected = '实时弹幕已连接';
  static const String statusPolling = '公屏定时更新中';
  static const String statusHistoryWaiting = '已收到历史公屏，等待实时弹幕…';
  static const String statusEnded = '直播已结束或弹幕已停止';

  Stream<DanmakuItem> get stream => _controller.stream;
  bool get isConnected => _connected;
  String get statusMessage => _statusMessage;

  void _setStatus(String message) {
    if (_disposed || _statusMessage == message) return;
    _statusMessage = message;
    notifyListeners();
  }

  /// 兼容原版 v1.1.77 实时弹幕协议（status/event 帧）与重建版协议（ready/danmaku）。
  void _handleServerMessage(dynamic event) {
    Map data;
    try {
      final decoded = jsonDecode('$event');
      if (decoded is! Map) return;
      data = decoded;
    } catch (_) {
      return;
    }
    final type = data['type'];
    if (type == 'ready') {
      _connected = true;
      _setStatus(statusConnected);
      return;
    }
    if (type == 'danmaku' && data['data'] is Map) {
      final item = data['data'] as Map;
      _controller.add(parseDanmakuItem(item));
      return;
    }
    if (type == 'status') {
      final status = '${data['status'] ?? ''}';
      if (status == 'polling') {
        _connected = false;
        _setStatus(statusPolling);
      } else if (status == 'failed' || status == 'stopped') {
        _connected = false;
        final message = data['message'];
        final text = message is String && message.trim().isNotEmpty
            ? message.trim()
            : statusEnded;
        _setStatus(text);
        if (status == 'failed') {
          unawaited(CaptureLogService.instance.log(
            'danmaku_failed',
            text,
            detail: {'status': status},
          ));
        }
      } else if (status == 'running' || status == 'waiting') {
        _connected = false;
        _setStatus(statusWaiting);
      } else if (status == 'connected' || status == 'ready') {
        _connected = true;
        _setStatus(statusConnected);
      }
      return;
    }
    if (type == 'event') {
      final method = '${data['method'] ?? ''}';
      final content = '${data['content'] ?? ''}'.trim();
      if (method == 'WebcastChatMessage' && content.isNotEmpty) {
        final isHistory = data['history'] == true;
        final polled = data['polled'] == true;
        if (polled) {
          _setStatus(statusPolling);
        } else if (isHistory) {
          _setStatus(statusHistoryWaiting);
        } else {
          _connected = true;
          _setStatus(statusConnected);
        }
      }
    }
  }

  Future<void> connect({required String baseUrl, required String wsUrl}) async {
    await disconnect();
    final base = Uri.parse(baseUrl);
    final scheme = base.scheme == 'https' ? 'wss' : 'ws';
    final uri = Uri.parse('$scheme://${base.authority}$wsUrl');
    _statusMessage = statusWaiting;
    notifyListeners();
    try {
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;
      _subscription = channel.stream.listen(
        _handleServerMessage,
        onError: (Object error) {
          _connected = false;
          _setStatus('连接异常');
          unawaited(CaptureLogService.instance.log(
            'danmaku_ws_error',
            '实时弹幕连接异常',
            detail: {'error': error.toString()},
          ));
        },
        onDone: () {
          if (_connected) {
            _connected = false;
            _setStatus(statusEnded);
          }
        },
      );
    } catch (error) {
      _statusMessage = '连接失败';
      notifyListeners();
      unawaited(CaptureLogService.instance.log(
        'danmaku_connect_failed',
        '实时弹幕连接失败',
        detail: {'error': error.toString()},
      ));
    }
  }

  Future<void> disconnect() async {
    await _subscription?.cancel();
    _subscription = null;
    try {
      await _channel?.sink.close();
    } catch (_) {
      // Ignore close errors.
    }
    _channel = null;
    if (_connected) {
      _connected = false;
      if (!_disposed) {
        _statusMessage = statusWaiting;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _connected = false;
    final subscription = _subscription;
    _subscription = null;
    try {
      subscription?.cancel();
    } catch (_) {
      // Ignore cancel errors during dispose.
    }
    try {
      _channel?.sink.close();
    } catch (_) {
      // Ignore close errors during dispose.
    }
    _channel = null;
    _controller.close();
    super.dispose();
  }
}
