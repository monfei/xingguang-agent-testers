import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/app_config.dart';
import '../models/chat.dart';
import '../services/chat_realtime_service.dart';
import '../services/chat_service.dart';
import '../services/media_service.dart';
import '../state/session_controller.dart';

/// 三方客服聊天页（用户 + 绑定代理 + 平台后台，同一个群聊）。
///
/// - 用户模式：SVIP 页「点击开通」/联系客服进入，发消息给绑定代理与后台；
/// - 代理模式：代理页「客户消息」进入，只读写自己名下客户的会话；
/// - REST + 2 秒轮询（参考小鱼智控客服框架，服务端已持久化与未读计数）。
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    this.userId,
    this.agentMode = false,
    this.title,
    this.initialText,
  });

  /// 代理模式必填：目标客户 user id。
  final int? userId;
  final bool agentMode;
  final String? title;
  final String? initialText;

  /// 当前打开的会话（按会话所属用户 id 计数）；同一会话打开时不弹系统通知，
  /// 其他会话的新消息仍会通知（代理/后台同时服务多个客户）。
  static final Map<int, int> _openConversations = {};
  static bool isConversationOpen(int userId) =>
      userId > 0 && (_openConversations[userId] ?? 0) > 0;
  static int get openCount =>
      _openConversations.values.fold(0, (sum, n) => sum + n);

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  static const Color _pageBg = Color(0xFFF6F6FA);
  static const Color _textPrimary = Color(0xFF16161F);
  static const Color _textSecondary = Color(0xFF8A8A99);
  static const Color _border = Color(0xFFECECF2);
  static const Color _accent = Color(0xFF6C4DF6);

  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final List<ChatMessage> _messages = [];
  StreamSubscription<ChatRealtimeEvent>? _realtimeSub;
  ChatRealtimeService? _realtime;
  DateTime _lastPullAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _conversationUserId = 0;
  Timer? _timer;
  int _lastId = 0;
  bool _loading = true;
  bool _sending = false;
  bool _pulling = false;
  String? _pendingRequestId;
  String _error = '';
  bool _escalated = false;
  ChatAgent? _agent;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialText?.trim() ?? '';
    if (initial.isNotEmpty) {
      _input.text = initial;
      _input.selection = TextSelection.collapsed(offset: _input.text.length);
    }
    _conversationUserId = widget.agentMode
        ? (widget.userId ?? 0)
        : (_session.user?.id ?? 0);
    if (_conversationUserId > 0) {
      ChatPage._openConversations[_conversationUserId] =
          (ChatPage._openConversations[_conversationUserId] ?? 0) + 1;
    }
    _pull();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_pulling) return;
      // WebSocket 已连接时新消息会即时触发拉取，这里降为 10 秒兜底轮询。
      if (_realtime?.isConnected == true &&
          DateTime.now().difference(_lastPullAt) < const Duration(seconds: 10)) {
        return;
      }
      _pull(silent: true);
    });
    try {
      final realtime = context.read<ChatRealtimeService>();
      _realtime = realtime;
      _realtimeSub = realtime.stream.listen((event) {
        if (!mounted) return;
        if (widget.agentMode) {
          if (event.userId == (widget.userId ?? 0)) _pull(silent: true);
        } else if (event.userId == _session.user?.id) {
          _pull(silent: true);
        }
      });
    } catch (_) {
      _realtimeSub = null;
    }
  }

  @override
  void dispose() {
    if (_conversationUserId > 0) {
      final next = (ChatPage._openConversations[_conversationUserId] ?? 0) - 1;
      if (next <= 0) {
        ChatPage._openConversations.remove(_conversationUserId);
      } else {
        ChatPage._openConversations[_conversationUserId] = next;
      }
    }
    _realtimeSub?.cancel();
    _timer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  ChatService get _service => context.read<ChatService>();
  SessionController get _session => context.read<SessionController>();

  void _scrollToEnd({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final target = _scroll.position.maxScrollExtent;
      if (animate) {
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      } else {
        _scroll.jumpTo(target);
      }
    });
  }

  Future<void> _pull({bool silent = false}) async {
    final token = _session.token;
    if (token == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '请先登录账号';
        });
      }
      return;
    }
    if (_pulling) return;
    _pulling = true;
    try {
      List<ChatMessage> incoming;
      if (widget.agentMode) {
        final result = await _service.fetchAgentMessages(
          token: token,
          userId: widget.userId ?? 0,
          afterId: _lastId,
        );
        incoming = result.messages;
        if (mounted) _escalated = result.escalated;
      } else {
        final thread = await _service.fetchThread(token: token, afterId: _lastId);
        incoming = thread.messages;
        if (mounted) {
          _escalated = thread.escalated;
          if (thread.agent != null) _agent = thread.agent;
        }
      }
      if (!mounted) return;
      final grew = incoming.any((m) => m.id > _lastId) || _lastId == 0;
      setState(() {
        _loading = false;
        _error = '';
        for (final m in incoming) {
          if (m.id > _lastId) {
            _messages.add(m);
            _lastId = m.id;
          }
        }
      });
      if (grew && (_messages.isNotEmpty)) {
        if (silent) {
          _scrollToEnd(animate: true);
        } else {
          _scrollToEnd(animate: false);
        }
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _loading = false;
          _error = e.message;
        });
      }
      if (e.code == 'UNAUTHORIZED') {
        await _session.logout();
      }
    } catch (_) {
      if (!mounted || silent) return;
      setState(() {
        _loading = false;
        _error = '加载失败，请检查网络后重试';
      });
    } finally {
      _pulling = false;
      _lastPullAt = DateTime.now();
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _send({String? imageUrl}) async {
    final isImage = imageUrl != null;
    final content = isImage ? imageUrl : _input.text.trim();
    final kind = isImage ? 'image' : 'text';
    if (content.isEmpty || _sending) return;
    final token = _session.token;
    if (token == null) return;
    // 同一次发送（含失败后重试）复用同一个 requestId，服务端幂等去重。
    final requestId = _pendingRequestId ??=
        '${widget.agentMode ? 'agent' : 'user'}-${widget.userId ?? 'me'}-${DateTime.now().microsecondsSinceEpoch}';
    setState(() => _sending = true);
    try {
      final ChatMessage sent;
      if (widget.agentMode) {
        sent = await _service.sendAgentMessage(
          token: token,
          userId: widget.userId ?? 0,
          content: content,
          kind: kind,
          requestId: requestId,
        );
      } else {
        sent = await _service.sendMessage(
          token: token,
          content: content,
          kind: kind,
          requestId: requestId,
        );
      }
      if (!mounted) return;
      _pendingRequestId = null;
      if (!isImage) _input.clear();
      setState(() {
        _sending = false;
        if (sent.id > _lastId && !_messages.any((m) => m.id == sent.id)) {
          _messages.add(sent);
          _lastId = sent.id;
        }
      });
      _scrollToEnd();
      await _pull(silent: true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      if (e.code == 'UNAUTHORIZED') {
        await _session.logout();
        return;
      }
      _snack(e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      _snack('发送失败，请稍后重试');
    }
  }

  Future<void> _pickImage() async {
    if (_sending) return;
    final token = _session.token;
    if (token == null) return;
    try {
      final media = context.read<MediaService>();
      final path = await media.pickImage();
      if (path == null || path.isEmpty || !mounted) return;
      final bytes = await media.readBytes(path);
      if (bytes.isEmpty) {
        _snack('图片为空');
        return;
      }
      if (bytes.length > 1500 * 1024) {
        _snack('图片不能超过 1.5MB');
        return;
      }
      setState(() => _sending = true);
      final url = await _service.uploadImage(
        token: token,
        base64Data: base64Encode(bytes),
      );
      if (!mounted) return;
      setState(() => _sending = false);
      await _send(imageUrl: url);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      _snack(e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      _snack('图片发送失败，请稍后重试');
    }
  }

  List<String> get _quickReplies => widget.agentMode
      ? const ['您好，请问需要什么帮助？', '月卡30元，季卡88元，年卡298元', '已为您开通，请查看']
      : const ['你好', '我想开通会员', '请问代理在吗'];

  void _applyQuickReply(String text) {
    _input.text = text;
    _input.selection = TextSelection.collapsed(offset: text.length);
    setState(() {});
  }

  Widget _contentWidget(ChatMessage m, bool mine) {
    if (!m.isImage) {
      return Text(
        m.content,
        style: TextStyle(
          color: mine ? Colors.white : _textPrimary,
          fontSize: 14,
          height: 1.3,
        ),
      );
    }
    final raw = m.content;
    final url = raw.startsWith('http') ? raw : '${AppConfig.apiBaseUrl}$raw';
    final token = _session.token;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        url,
        key: Key('chatImage_${m.id}'),
        width: 160,
        height: 160,
        fit: BoxFit.cover,
        headers: token == null ? null : {'Authorization': 'Bearer $token'},
        errorBuilder: (_, _, _) => Container(
          width: 160,
          height: 120,
          color: const Color(0xFFEDEDF3),
          alignment: Alignment.center,
          child: const Icon(
            Icons.broken_image_outlined,
            color: _textSecondary,
          ),
        ),
      ),
    );
  }

  bool _isMine(ChatMessage m) =>
      widget.agentMode ? m.isAgent : m.isUser;

  Color _roleColor(String role) => switch (role) {
        'agent' => const Color(0xFF3B82F6),
        'admin' => const Color(0xFF0E9F6E),
        _ => const Color(0xFF6B7280),
      };

  String _displayName(ChatMessage m) {
    final nick = m.senderNickname.trim();
    if (nick.isNotEmpty) return nick;
    return m.roleLabel;
  }

  String _formatTime(int ms) {
    if (ms <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  Widget _bubble(ChatMessage m) {
    final mine = _isMine(m);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Column(
          crossAxisAlignment:
              mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!mine) ...[
                  Container(
                    key: Key('chatRoleTag_${m.id}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: _roleColor(m.senderRole).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      m.roleLabel,
                      style: TextStyle(
                        color: _roleColor(m.senderRole),
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  mine ? '我' : _displayName(m),
                  style: const TextStyle(
                    color: _textSecondary,
                    fontSize: 10,
                  ),
                ),
                if (m.createdAt > 0) ...[
                  const SizedBox(width: 4),
                  Text(
                    _formatTime(m.createdAt),
                    style: const TextStyle(color: Color(0xFFB0B0BC), fontSize: 9),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 3),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.74,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: mine ? _accent : Colors.white,
                  borderRadius: BorderRadius.circular(13),
                  border: mine ? null : Border.all(color: _border),
                ),
                child: _contentWidget(m, mine),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAgentContact() async {
    final agent = _agent;
    if (agent == null) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text(
          '代理联系方式',
          style: TextStyle(
            color: _textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (agent.contactWechat.isNotEmpty) ...[
                Text(
                  '微信号：${agent.contactWechat}',
                  style: const TextStyle(color: _textPrimary, fontSize: 14),
                ),
                TextButton(
                  key: const Key('chatAgentCopyWechat'),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                  ),
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: agent.contactWechat),
                    );
                    if (mounted) _snack('微信号已复制');
                  },
                  child: const Text(
                    '复制微信号',
                    style: TextStyle(color: _accent, fontSize: 12),
                  ),
                ),
              ],
              if (agent.contactPhone.isNotEmpty) ...[
                Text(
                  '联系电话：${agent.contactPhone}',
                  style: const TextStyle(color: _textPrimary, fontSize: 14),
                ),
                TextButton(
                  key: const Key('chatAgentCopyPhone'),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                  ),
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: agent.contactPhone),
                    );
                    if (mounted) _snack('电话已复制');
                  },
                  child: const Text(
                    '复制电话',
                    style: TextStyle(color: _accent, fontSize: 12),
                  ),
                ),
              ],
              if (agent.contactQrUrl.isNotEmpty) ...[
                const SizedBox(height: 6),
                Center(
                  child: Image.network(
                    agent.contactQrUrl.startsWith('http')
                        ? agent.contactQrUrl
                        : '${AppConfig.apiBaseUrl}${agent.contactQrUrl}',
                    key: const Key('chatAgentContactQr'),
                    width: 180,
                    height: 180,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      width: 180,
                      height: 120,
                      color: const Color(0xFFEDEDF3),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.broken_image_outlined,
                        color: _textSecondary,
                      ),
                    ),
                  ),
                ),
                const Center(
                  child: Text(
                    '扫码添加代理',
                    style: TextStyle(color: _textSecondary, fontSize: 11),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final userMode = !widget.agentMode;
    final agentName = _agent?.nickname.trim();
    final title = userMode
        ? (agentName != null && agentName.isNotEmpty
            ? '专属代理：$agentName'
            : '平台客服为您服务')
        : (widget.title ?? '客户聊天');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          Icon(
            userMode ? Icons.support_agent : Icons.chat_bubble_outline,
            color: _accent,
            size: 18,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (userMode && _agent != null && _agent!.hasContact)
            GestureDetector(
              key: const Key('chatAgentContactButton'),
              behavior: HitTestBehavior.opaque,
              onTap: _showAgentContact,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Icon(
                  Icons.contact_phone_outlined,
                  color: _accent,
                  size: 20,
                ),
              ),
            ),
          if (_escalated)
            Container(
              key: const Key('chatEscalatedTag'),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFFFE8E8),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                '已转平台后台',
                style: TextStyle(
                  color: Color(0xFFD92D20),
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (_error.isNotEmpty && _messages.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error,
              style: const TextStyle(color: _textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              key: const Key('chatRetryButton'),
              onPressed: () {
                setState(() {
                  _loading = true;
                  _error = '';
                });
                _pull();
              },
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (_messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            widget.agentMode
                ? '暂无消息'
                : '有问题请留言，代理或平台客服会回复您',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _textSecondary, fontSize: 13),
          ),
        ),
      );
    }
    return ListView.builder(
      key: const Key('chatMessageList'),
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      itemCount: _messages.length,
      itemBuilder: (_, index) => _bubble(_messages[index]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.agentMode
        ? (widget.title ?? '客户聊天')
        : '在线客服';
    return Scaffold(
      backgroundColor: _pageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: Text(
          title,
          style: const TextStyle(
            color: _textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: Column(
        children: [
          _buildHeader(),
          Expanded(child: _buildBody()),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: _border)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.zero,
                      children: [
                        for (var i = 0; i < _quickReplies.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 6, bottom: 6),
                            child: GestureDetector(
                              key: Key('chatQuickReply_$i'),
                              onTap: () => _applyQuickReply(_quickReplies[i]),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: _pageBg,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: _border),
                                ),
                                child: Text(
                                  _quickReplies[i],
                                  style: const TextStyle(
                                    color: _textPrimary,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: _pageBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _border),
                      ),
                      child: TextField(
                        key: const Key('chatInputField'),
                        controller: _input,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 1000,
                        style: const TextStyle(
                          color: _textPrimary,
                          fontSize: 14,
                        ),
                        cursorColor: _accent,
                        decoration: const InputDecoration(
                          isDense: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          counterText: '',
                          hintText: '请输入消息…',
                          hintStyle: TextStyle(
                            color: Color(0xFF9A9AA8),
                            fontSize: 14,
                          ),
                          contentPadding: EdgeInsets.symmetric(vertical: 9),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    key: const Key('chatImageButton'),
                    behavior: HitTestBehavior.opaque,
                    onTap: _sending ? null : _pickImage,
                    child: const Padding(
                      padding: EdgeInsets.only(bottom: 5),
                      child: Icon(
                        Icons.image_outlined,
                        color: _accent,
                        size: 26,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    key: const Key('chatSendButton'),
                    behavior: HitTestBehavior.opaque,
                    onTap: _sending ? null : _send,
                    child: Container(
                      height: 38,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _sending ? const Color(0xFFB9A8F5) : _accent,
                        borderRadius: BorderRadius.circular(19),
                      ),
                      child: const Text(
                        '发送',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
