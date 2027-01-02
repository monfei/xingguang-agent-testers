import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_config.dart';
import '../services/app_notice_service.dart';
import '../services/agent_service.dart';
import '../services/chat_notify.dart';
import '../services/chat_realtime_service.dart';
import '../services/capture_log_service.dart';
import '../services/chat_service.dart';
import '../services/crash_report_service.dart';
import '../services/gift_controller.dart';
import '../state/room_controller.dart';
import '../state/session_controller.dart';
import '../widgets/console/console_sheet.dart';
import 'agent_page.dart';
import 'chat_page.dart';
import 'live_room_page.dart';
import 'svip_page.dart';

/// 登录后的主框架：底部栏 开始 / SVIP / 代理 / 设置（已去掉首页）。
/// 默认停留在「开始」直播间页面（全屏不显示底部栏）；直播间右上角 X
/// 返回 SVIP 页并显示底部栏。
class MainShell extends StatefulWidget {
  const MainShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  late int _index = widget.initialIndex.clamp(0, 3);
  // 只构建用户访问过的 Tab，避免启动时同时初始化直播间、代理页定时器等，
  // 显著降低启动耗时、内存与后台请求；首次切换时再按原逻辑加载。
  late final Set<int> _visitedTabs = <int>{_index};
  Timer? _refreshTimer;
  Timer? _unreadTimer;
  StreamSubscription<ChatRealtimeEvent>? _realtimeSub;
  ChatRealtimeService? _realtime;
  ChatService? _chatService;
  AgentService? _agentService;
  SessionController? _sessionCtrl;
  String? _lastRealtimeToken;
  int _userUnread = 0;
  DateTime? _lastDiagFlushAt;
  int _agentUnread = 0;
  bool _unreadPolling = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) const AppNoticeService().showStartupNoticeIfNeeded(context);
    });
    WidgetsBinding.instance.addObserver(this);
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => _silentRefresh(),
    );
    _chatService = context.read<ChatService>();
    _agentService = context.read<AgentService>();
    _realtime = context.read<ChatRealtimeService>();
    context.read<GiftController>().setRoomActive(_index == 0);
    _sessionCtrl = context.read<SessionController>();
    _lastRealtimeToken = _sessionCtrl!.token;
    _sessionCtrl!.addListener(_onSessionChanged);
    _realtimeSub = _realtime!.stream.listen(_onChatRealtimeEvent);
    _unreadTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _refreshUnread(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncMeFromAccount();
      _startRealtime();
      _refreshUnread();
    });
  }

  @override
  void dispose() {
    _sessionCtrl?.removeListener(_onSessionChanged);
    _realtimeSub?.cancel();
    _unreadTimer?.cancel();
    _realtime?.stop();
    _refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _silentRefresh();
      _syncMeFromAccount();
      _startRealtime();
      _refreshUnread();
    }
  }

  /// 账号资料（个人中心用户名/头像）为唯一来源：同步到控制台/直播间「我的信息」。
  void _syncMeFromAccount() {
    if (!mounted) return;
    final user = _sessionCtrl?.user;
    if (user == null) return;
    try {
      final room = context.read<RoomController>();
      final cur = room.state.me;
      final nick = user.nickname.trim();
      final nextNick = nick.isEmpty ? cur.nickname : nick;
      // 账号头像为空时也要清掉上一个账号残留的本地头像，避免切号后
      // 飘屏/榜单仍显示旧账号头像。
      final nextAvatar = user.avatar.isNotEmpty ? user.avatar : null;
      final viewers = room.state.viewers.avatarPaths;
      final viewersChanged = viewers.isNotEmpty && viewers[0] != nextAvatar;
      if (nextNick != cur.nickname ||
          nextAvatar != cur.avatarPath ||
          viewersChanged) {
        room.update((s) {
          final nextViewers = List<String?>.from(s.viewers.avatarPaths);
          if (nextViewers.isNotEmpty) nextViewers[0] = nextAvatar;
          return s.copyWith(
            me: s.me.copyWith(nickname: nextNick, avatarPath: nextAvatar),
            viewers: s.viewers.copyWith(avatarPaths: nextViewers),
          );
        });
      }
    } catch (_) {
      // Ignore when RoomController is unavailable.
    }
  }

  /// 登录令牌变化（如修改密码返回新 token）后，用新 token 重建实时连接。
  void _onSessionChanged() {
    if (!mounted) return;
    _syncMeFromAccount();
    final token = _sessionCtrl?.token;
    if (token == _lastRealtimeToken) return;
    _lastRealtimeToken = token;
    if (token != null) {
      _startRealtime();
      _refreshUnread();
    }
  }

  /// 启动客服聊天 WebSocket 实时推送（失败时由各聊天页轮询兜底）。
  void _startRealtime() {
    if (!mounted) return;
    final token = context.read<SessionController>().token;
    if (token == null || _realtime == null || _chatService == null) return;
    _realtime!.start(
      baseUrl: AppConfig.apiBaseUrl,
      token: token,
      service: _chatService!,
    );
  }

  void _onChatRealtimeEvent(ChatRealtimeEvent event) {
    if (!mounted) return;
    final me = context.read<SessionController>().user;
    final msg = event.message;
    final isOwn =
        me != null &&
        msg.senderId == me.id &&
        ((msg.senderRole == 'user' && event.userId == me.id) ||
            msg.senderRole == 'agent');
    if (!isOwn && !ChatPage.isConversationOpen(event.userId)) {
      final preview = msg.isImage ? '[图片]' : msg.content;
      final title = switch (msg.senderRole) {
        'admin' => '平台客服',
        'agent' => '代理',
        _ => '客服消息',
      };
      ChatNotify.show(title: title, body: preview, id: msg.id);
    }
    _refreshUnread();
  }

  Future<void> _refreshUnread() async {
    if (_unreadPolling || !mounted) return;
    final token = context.read<SessionController>().token;
    if (token == null || _chatService == null) return;
    _unreadPolling = true;
    try {
      var userUnread = _userUnread;
      var agentUnread = _agentUnread;
      var hasAgentUnreadField = false;
      try {
        final data = await _chatService!.fetchUnread(token: token);
        final raw = data['unread'];
        userUnread = raw is num ? raw.toInt() : int.tryParse('$raw') ?? 0;
        if (data.containsKey('agentUnread')) {
          hasAgentUnreadField = true;
          final rawAgent = data['agentUnread'];
          agentUnread = rawAgent is num
              ? rawAgent.toInt()
              : int.tryParse('$rawAgent') ?? 0;
        }
      } catch (_) {
        // 网络异常保留旧未读数。
      }
      if (!hasAgentUnreadField) {
        // 兼容旧版服务端：没有 agentUnread 字段时再查询代理会话未读。
        try {
          final me = await _agentService!.fetchMe(token: token);
          if (me.isAgent) {
            final chats = await _agentService!.fetchChats(token: token);
            agentUnread = chats.unread;
          } else {
            agentUnread = 0;
          }
        } catch (_) {
          // 忽略。
        }
      }
      if (!mounted) return;
      if (userUnread != _userUnread || agentUnread != _agentUnread) {
        setState(() {
          _userUnread = userUnread;
          _agentUnread = agentUnread;
        });
      }
    } finally {
      _unreadPolling = false;
    }
  }

  /// 定时/回到前台静默刷新账号信息，确保 SVIP 到期后及时变回非会员。
  void _silentRefresh() {
    if (!mounted) return;
    try {
      context.read<SessionController>().refreshUserSilently();
    } catch (_) {
      // Provider 尚未就绪时忽略。
    }
    // 诊断日志补传 / 原生闪退补报：不必频繁（用户反馈会卡），每 15 分钟最多一次；
    // 60 秒定时器和回前台都会走到这里，由这里统一节流。
    final now = DateTime.now();
    final last = _lastDiagFlushAt;
    if (last == null || now.difference(last) >= const Duration(minutes: 15)) {
      _lastDiagFlushAt = now;
      unawaited(CaptureLogService.instance.flush());
      unawaited(CrashReportService.instance.reportPendingNativeCrash());
    }
  }

  static const List<_TabSpec> _tabs = [
    _TabSpec('开始', Icons.play_circle_fill_rounded),
    _TabSpec('SVIP', Icons.workspace_premium_outlined),
    _TabSpec('代理', Icons.handshake_outlined),
    _TabSpec('设置', Icons.settings_outlined),
  ];

  /// 底部 tab 的稳定键，与服务端 user.hideTabs 的取值对应。
  static const List<String> _tabKeys = ['live', 'svip', 'agent', 'settings'];

  /// 只有 iOS 原生 App 按账号隐藏底部 tab（按服务端 hideTabs，仅白名单账号有值）；
  /// 安卓端和网页版忽略该字段，功能不变。
  static bool get _supportsHideTabs =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  void _select(int index) {
    if (index == _index) return;
    // 礼物特效只允许在直播间内播放：进入/离开直播间同步可播放状态，
    // 离开时立刻停止播放并清空待播放队列，避免特效/声音在别的页面继续。
    context.read<GiftController>().setRoomActive(index == 0);
    setState(() {
      _visitedTabs.add(index);
      _index = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    // 「开始」页即直播间，全屏展示，不显示底部栏。
    final showNav = _index != 0;
    // iOS 原生 App：按服务端下发的账号级 hideTabs 隐藏底部 tab（如 svip/agent）。
    // 其他平台（安卓/网页版）恒为空，行为与之前完全一致。
    final hiddenTabs = _supportsHideTabs
        ? (context.watch<SessionController>().user?.hideTabs ?? const <String>[])
        : const <String>[];
    final visibleTabs = <int>[
      for (var i = 0; i < _tabs.length; i++)
        if (!hiddenTabs.contains(_tabKeys[i])) i,
    ];
    // 直播间关闭/系统返回时的落点：优先 SVIP；若 SVIP 被隐藏则落到第一个
    // 可见的内容 tab（如「设置」）。
    var fallbackTab = _index;
    for (final i in visibleTabs) {
      if (i != 0) {
        fallbackTab = i;
        break;
      }
    }
    // 直播间（全屏无底部栏）按系统返回键时与右上角 X 一致：回到 SVIP 页，
    // 而不是直接把 App 退到桌面。
    return PopScope(
      canPop: _index != 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _index == 0) _select(fallbackTab);
      },
      child: Scaffold(
      backgroundColor: Colors.black,
      body: MediaQuery.removePadding(
        context: context,
        removeBottom: showNav,
        child: IndexedStack(
          index: _index,
          children: [
            _visitedTabs.contains(0)
                ? LiveRoomPage(
                    onClose: () => _select(fallbackTab),
                    isActive: _index == 0,
                  )
                : const SizedBox.shrink(),
            _visitedTabs.contains(1)
                ? const SvipPage()
                : const SizedBox.shrink(),
            _visitedTabs.contains(2)
                ? AgentPage(isActive: _index == 2)
                : const SizedBox.shrink(),
            _visitedTabs.contains(3)
                ? ConsolePage(controller: context.watch<RoomController>())
                : const SizedBox.shrink(),
          ],
        ),
      ),
      bottomNavigationBar: !showNav
          ? null
          : Container(
              key: const Key('mainBottomBar'),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE8E8EE))),
              ),
              // 底部 tab 固定 56 高：超大字号（200%）下图标+文字会撑破 Column
              //（OVERFLOWED BOTTOM 黄黑条），这里和顶栏/礼物面板一样把缩放封顶到 1.0。
              child: MediaQuery.withClampedTextScaling(
                minScaleFactor: 0.8,
                maxScaleFactor: 1.0,
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    height: 56,
                    child: Row(
                      children: [
                        for (final i in visibleTabs)
                          Expanded(
                            child: _TabButton(
                              key: Key('mainTab_$i'),
                              spec: _tabs[i],
                              selected: _index == i,
                              badge: i == 1
                                  ? _userUnread
                                  : (i == 2 ? _agentUnread : 0),
                              onTap: () => _select(i),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      ),
    );
  }
}

class _TabSpec {
  const _TabSpec(this.label, this.icon);

  final String label;
  final IconData icon;
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    super.key,
    required this.spec,
    required this.selected,
    this.badge = 0,
    required this.onTap,
  });

  final _TabSpec spec;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? const Color(0xFF6C4DF6) : const Color(0xFF8A8A99);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(spec.icon, color: color, size: 24),
              if (badge > 0)
                Positioned(
                  right: -10,
                  top: -5,
                  child: Container(
                    key: Key('mainTabBadge_${spec.label}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    constraints: const BoxConstraints(minWidth: 15),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD92D20),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badge > 99 ? '99+' : '$badge',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            spec.label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
