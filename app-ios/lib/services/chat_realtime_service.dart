import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/chat.dart';
import 'chat_service.dart';

class ChatRealtimeEvent {
  const ChatRealtimeEvent({required this.userId, required this.message});

  final int userId;
  final ChatMessage message;
}

/// 客服聊天 WebSocket 实时推送：登录后由主框架启动，断线 5 秒自动重连；
/// 离线/连接失败时 ChatPage 的 2 秒轮询继续兜底。
class ChatRealtimeService extends ChangeNotifier {
  final StreamController<ChatRealtimeEvent> _events =
      StreamController<ChatRealtimeEvent>.broadcast();
  Stream<ChatRealtimeEvent> get stream => _events.stream;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  String? _token;
  String? _baseUrl;
  ChatService? _service;
  Timer? _retryTimer;
  bool _connecting = false;
  bool _closed = false;
  bool _disposed = false;
  bool _connected = false;

  bool get isConnected => _connected;

  Future<void> start({
    required String baseUrl,
    required String token,
    required ChatService service,
  }) async {
    _closed = false;
    final sameSession =
        _token == token && _baseUrl == baseUrl && _service == service;
    if (!sameSession && (_channel != null || _sub != null || _retryTimer != null)) {
      // 登录令牌变更（改密/重新登录）：关闭旧连接并立即用新 token 重连。
      _retryTimer?.cancel();
      _retryTimer = null;
      final oldSub = _sub;
      _sub = null;
      await oldSub?.cancel();
      final oldChannel = _channel;
      _channel = null;
      _connected = false;
      try {
        await oldChannel?.sink.close();
      } catch (_) {
        // Ignore close errors.
      }
    }
    _token = token;
    _baseUrl = baseUrl;
    _service = service;
    if (sameSession && (_channel != null || _connecting)) return;
    _retryTimer?.cancel();
    _retryTimer = null;
    await _connect();
  }

  Future<void> _connect() async {
    if (_closed || _connecting) return;
    final token = _token;
    final service = _service;
    final baseUrl = _baseUrl;
    if (token == null || service == null || baseUrl == null) return;
    _connecting = true;
    try {
      String? wsUrl;
      try {
        wsUrl = await service.createTicket(token: token);
      } catch (_) {
        wsUrl = null;
      }
      if (wsUrl == null || wsUrl.isEmpty || _closed || token != _token) {
        return;
      }
      final base = Uri.parse(baseUrl);
      final scheme = base.scheme == 'https' ? 'wss' : 'ws';
      final uri = Uri.parse('$scheme://${base.authority}$wsUrl');
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;
      _sub = channel.stream.listen(
        (raw) {
          try {
            final data = jsonDecode('$raw');
            if (data is! Map) return;
            if (data['type'] == 'ready') {
              _connected = true;
              _safeNotify();
            } else if (data['type'] == 'chat_message' && data['data'] is Map) {
              final payload = (data['data'] as Map).cast<String, dynamic>();
              final msgRaw = payload['message'];
              if (msgRaw is Map) {
                _events.add(ChatRealtimeEvent(
                  userId: (payload['userId'] as num?)?.toInt() ?? 0,
                  message:
                      ChatMessage.fromJson(msgRaw.cast<String, dynamic>()),
                ));
              }
            }
          } catch (_) {
            // 忽略格式异常的单条推送。
          }
        },
        onDone: () {
          _connected = false;
          _channel = null;
          _sub = null;
          _safeNotify();
          _scheduleReconnect();
        },
        onError: (_) {
          _connected = false;
          _channel = null;
          _sub = null;
          _safeNotify();
          _scheduleReconnect();
        },
      );
    } catch (_) {
      _scheduleReconnect();
    } finally {
      _connecting = false;
    }
  }

  void _scheduleReconnect() {
    if (_closed || _retryTimer != null) return;
    _retryTimer = Timer(const Duration(seconds: 5), () {
      _retryTimer = null;
      if (!_closed && _channel == null) _connect();
    });
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> stop() async {
    _closed = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    await _sub?.cancel();
    _sub = null;
    try {
      await _channel?.sink.close();
    } catch (_) {
      // Ignore close errors.
    }
    _channel = null;
    _connected = false;
    _token = null;
    _service = null;
    _baseUrl = null;
    _safeNotify();
  }

  @override
  void dispose() {
    _disposed = true;
    _closed = true;
    _retryTimer?.cancel();
    _sub?.cancel();
    try {
      _channel?.sink.close();
    } catch (_) {
      // Ignore close errors.
    }
    if (!_events.isClosed) _events.close();
    super.dispose();
  }
}
