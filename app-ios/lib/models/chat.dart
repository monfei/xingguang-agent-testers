int _asInt(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

String _asStr(Object? v, [String fallback = '']) =>
    v is String ? v : fallback;

int? _asIntOrNull(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toInt();
  return int.tryParse('$v');
}

class ChatAgent {
  const ChatAgent({
    required this.id,
    required this.nickname,
    this.level,
    this.contactWechat = '',
    this.contactPhone = '',
    this.contactQrUrl = '',
  });

  final int id;
  final String nickname;
  final int? level;
  final String contactWechat;
  final String contactPhone;
  final String contactQrUrl;

  bool get hasContact =>
      contactWechat.isNotEmpty ||
      contactPhone.isNotEmpty ||
      contactQrUrl.isNotEmpty;

  factory ChatAgent.fromJson(Map<String, dynamic> json) => ChatAgent(
        id: _asInt(json['id']),
        nickname: _asStr(json['nickname'], '代理'),
        level: _asIntOrNull(json['level']),
        contactWechat: _asStr(json['contactWechat']),
        contactPhone: _asStr(json['contactPhone']),
        contactQrUrl: _asStr(json['contactQrUrl']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'nickname': nickname,
        'level': level,
        'contactWechat': contactWechat,
        'contactPhone': contactPhone,
        'contactQrUrl': contactQrUrl,
      };
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderRole,
    required this.senderNickname,
    required this.content,
    required this.createdAt,
    this.userId,
    this.senderId,
    this.kind = 'text',
  });

  final int id;
  final int? userId;
  final int? senderId;
  final String senderRole; // user / agent / admin
  final String senderNickname;
  final String content;
  final String kind; // text / image
  final int createdAt;

  bool get isImage => kind == 'image';

  bool get isUser => senderRole == 'user';
  bool get isAgent => senderRole == 'agent';
  bool get isAdmin => senderRole == 'admin';

  String get roleLabel => switch (senderRole) {
        'agent' => '代理',
        'admin' => '平台客服',
        _ => '用户',
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: _asInt(json['id']),
        userId: _asIntOrNull(json['userId'] ?? json['user_id']),
        senderId: _asIntOrNull(json['senderId'] ?? json['sender_id']),
        senderRole: _asStr(json['senderRole'] ?? json['sender_role'], 'user'),
        senderNickname:
            _asStr(json['senderNickname'] ?? json['sender_nickname']),
        content: _asStr(json['content']),
        kind: _asStr(json['kind'], 'text'),
        createdAt: _asInt(json['createdAt'] ?? json['created_at']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'senderId': senderId,
        'senderRole': senderRole,
        'senderNickname': senderNickname,
        'content': content,
        'kind': kind,
        'createdAt': createdAt,
      };
}

class ChatThread {
  const ChatThread({
    required this.messages,
    this.agent,
    this.escalated = false,
    this.unread = 0,
  });

  final List<ChatMessage> messages;
  final ChatAgent? agent;
  final bool escalated;
  final int unread;
}
