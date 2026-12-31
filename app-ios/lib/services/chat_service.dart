import '../core/api_client.dart';
import '../core/app_config.dart';
import '../models/chat.dart';

/// 三方客服聊天（用户 + 绑定代理 + 平台后台）接口封装。
class ChatService {
  ChatService({ApiClient? api})
      : _api = api ?? ApiClient(baseUrl: AppConfig.apiBaseUrl);

  final ApiClient _api;

  List<ChatMessage> _parseMessages(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => ChatMessage.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  ChatAgent? _parseAgent(Object? raw) =>
      raw is Map ? ChatAgent.fromJson(raw.cast<String, dynamic>()) : null;

  Future<ChatThread> fetchThread({required String token, int afterId = 0}) async {
    final data = await _api.get(
      '/api/v2/chat/thread?afterId=$afterId',
      token: token,
    );
    return ChatThread(
      messages: _parseMessages(data['messages']),
      agent: _parseAgent(data['agent']),
      escalated: data['escalated'] == true,
    );
  }

  Future<ChatMessage> sendMessage({
    required String token,
    required String content,
    String? requestId,
    String kind = 'text',
  }) async {
    final data = await _api.post('/api/v2/chat/messages', token: token, body: {
      'content': content,
      'kind': kind,
      'requestId': ?requestId,
    });
    final raw = data['message'];
    return ChatMessage.fromJson(
      raw is Map ? raw.cast<String, dynamic>() : const {},
    );
  }

  Future<Map<String, dynamic>> fetchUnread({required String token}) =>
      _api.get('/api/v2/chat/unread', token: token);

  /// 获取聊天 WebSocket 一次性连接地址（失败返回 null，调用方回退轮询）。
  Future<String?> createTicket({required String token}) async {
    final data = await _api.post('/api/v2/chat/ticket', token: token, body: {});
    final wsUrl = data['wsUrl'];
    return wsUrl is String && wsUrl.isNotEmpty ? wsUrl : null;
  }

  /// 上传聊天图片（base64），返回图片地址（/api/chat/uploads/...）。
  Future<String> uploadImage({
    required String token,
    required String base64Data,
  }) async {
    final data = await _api.post(
      '/api/v2/chat/upload',
      token: token,
      body: {'data': base64Data},
    );
    final url = data['url'];
    if (url is! String || url.isEmpty) {
      throw const ApiException('BAD_RESPONSE', '图片上传失败');
    }
    return url;
  }

  /// 代理端：拉取某个客户的会话消息（同时清代理未读）。
  Future<({List<ChatMessage> messages, bool escalated})> fetchAgentMessages({
    required String token,
    required int userId,
    int afterId = 0,
  }) async {
    final data = await _api.get(
      '/api/v2/agent/chats/$userId/messages?afterId=$afterId',
      token: token,
    );
    return (
      messages: _parseMessages(data['messages']),
      escalated: data['escalated'] == true,
    );
  }

  Future<ChatMessage> sendAgentMessage({
    required String token,
    required int userId,
    required String content,
    String? requestId,
    String kind = 'text',
  }) async {
    final data = await _api.post(
      '/api/v2/agent/chats/$userId/messages',
      token: token,
      body: {
        'content': content,
        'kind': kind,
        'requestId': ?requestId,
      },
    );
    final raw = data['message'];
    return ChatMessage.fromJson(
      raw is Map ? raw.cast<String, dynamic>() : const {},
    );
  }
}
