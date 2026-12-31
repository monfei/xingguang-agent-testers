import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard;
import 'package:provider/provider.dart';

import 'core/app_route_observer.dart';
import 'core/storage.dart';
import 'core/theme.dart';
import 'pages/login_page.dart';
import 'pages/main_shell.dart';
import 'services/ai_service.dart';
import 'services/app_update_service.dart';
import 'services/auth_service.dart';
import 'services/clipboard_auto_fill.dart';
import 'services/agent_service.dart';
import 'services/benefits_service.dart';
import 'services/chat_realtime_service.dart';
import 'services/chat_service.dart';
import 'services/feedback_service.dart';
import 'services/gift_catalog_service.dart';
import 'services/gift_controller.dart';
import 'services/live_capture_service.dart';
import 'services/wallpaper_service.dart';
import 'services/realtime_danmaku_service.dart';
import 'services/icon_channel.dart';
import 'services/media_service.dart';
import 'state/room_controller.dart';
import 'state/session_controller.dart';
import 'widgets/console/console_sheet.dart';
import 'widgets/keyboard_dismiss.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

class XingguangApp extends StatelessWidget {
  const XingguangApp({
    super.key,
    required this.storage,
    required this.authService,
    required this.roomController,
    required this.session,
    this.mediaService,
    this.iconChannel = const IconChannel(),
  });

  final AppStorage storage;
  final AuthService authService;
  final RoomController roomController;
  final SessionController session;
  final MediaService? mediaService;
  final IconChannel iconChannel;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AppStorage>.value(value: storage),
        Provider<AuthService>.value(value: authService),
        Provider<BenefitsService>(create: (_) => BenefitsService()),
        Provider<ChatService>(create: (_) => ChatService()),
        Provider<AgentService>(create: (_) => AgentService()),
        Provider<FeedbackService>(create: (_) => FeedbackService()),
        Provider<GiftCatalogService>(create: (_) => GiftCatalogService()),
        Provider<LiveCaptureService>(create: (_) => LiveCaptureService()),
        Provider<WallpaperService>(create: (_) => WallpaperService()),
        Provider<AiService>(create: (_) => AiService()),
        ChangeNotifierProvider<RealtimeDanmakuService>(
          create: (_) => RealtimeDanmakuService(),
        ),
        ChangeNotifierProvider<ChatRealtimeService>(
          create: (_) => ChatRealtimeService(),
        ),
        Provider<MediaService>.value(value: mediaService ?? MediaService()),
        Provider<IconChannel>.value(value: iconChannel),
        ChangeNotifierProvider<RoomController>.value(value: roomController),
        ChangeNotifierProvider<SessionController>.value(value: session),
        ChangeNotifierProvider<GiftController>(
          create: (context) => GiftController(
            session: context.read<SessionController>(),
            benefits: context.read<BenefitsService>(),
            catalogService: context.read<GiftCatalogService>(),
            roomController: context.read<RoomController>(),
          )..init(),
        ),
      ],
      child: MaterialApp(
        navigatorKey: appNavigatorKey,
        navigatorObservers: [_ClipboardReturnObserver(), appRouteObserver],
        title: '极光之恋',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        // 点击页面空白区域时收起键盘（输入框、按钮等自身可点击控件仍优先响应）。
        builder: (context, child) => KeyboardDismissOnTap(
          child: Stack(
            children: [
              ?child,
              const _ClipboardAutoFillHost(),
              const SvipGrantedDialogHost(),
            ],
          ),
        ),
        home: const RootGate(),
      ),
    );
  }
}

class RootGate extends StatefulWidget {
  const RootGate({super.key});

  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> {
  bool _updatePrompted = false;
  bool _showingUpdateDialog = false;

  @override
  void initState() {
    super.initState();
    final session = context.read<SessionController>();
    Future.microtask(session.restore);
  }

  Future<void> _checkUpdate() async {
    if (_showingUpdateDialog) return;
    const service = AppUpdateService();
    final update = await service.checkForUpdate();
    if (update == null || !mounted) return;
    _showingUpdateDialog = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: !update.forceUpdate,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: const Color(0xFF1E1D33),
          title: Text(update.title.isEmpty ? '发现新版本' : update.title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '最新版本 ${update.version} (${update.build})',
                key: const Key('updateVersionLabel'),
                style: const TextStyle(color: Color(0xFFF5D06A), fontSize: 13),
              ),
              if (update.content.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  update.content,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ],
          ),
          actions: [
            if (!update.forceUpdate)
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('暂不更新'),
              ),
            TextButton(
              key: const Key('updateNowButton'),
              onPressed: () async {
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                final messenger = ScaffoldMessenger.maybeOf(context);
                final ok = await service.openDownloadPage(update.downloadUrl);
                if (ok) {
                  messenger?.showSnackBar(
                    const SnackBar(content: Text('已打开浏览器，请下载安装新版本')),
                  );
                } else {
                  messenger?.showSnackBar(
                    SnackBar(
                      content: Text(
                        '无法打开下载页，请复制链接到浏览器打开：${update.downloadUrl}',
                      ),
                    ),
                  );
                }
              },
              child: const Text('立即更新'),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) _showingUpdateDialog = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    if (session.initializing) {
      return const _SplashScreen();
    }
    if (session.isLoggedIn && !_updatePrompted) {
      _updatePrompted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _checkUpdate();
      });
    }
    return session.isLoggedIn ? const MainShell() : const LoginPage();
  }
}

/// Watches the system clipboard (SVIP only) when the app is opened, returns
/// from the background, or comes back from another page: runs a short 1s burst
/// of reads instead of polling continuously. When the clipboard has new
/// non-empty content different from the last observed clipboard, fills it into
/// 「1. 直播间实时画面 · 方式二」 and opens the console sheet — matching the
/// original app's clipboard auto-read behaviour.
class _ClipboardAutoFillHost extends StatefulWidget {
  const _ClipboardAutoFillHost();

  @override
  State<_ClipboardAutoFillHost> createState() => _ClipboardAutoFillHostState();
}

class _ClipboardAutoFillHostState extends State<_ClipboardAutoFillHost>
    with WidgetsBindingObserver {
  static const Duration _burstInterval = Duration(seconds: 1);
  static const int _burstReads = 5;

  Timer? _timer;
  int _readsLeft = 0;
  String? _lastSeen;
  bool _polling = false;
  bool _wasSvip = false;
  AppLifecycleState _lifecycle = AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    clipboardAutoFillEnabled.addListener(_onEnabledChanged);
    clipboardAutoFillReturnTick.addListener(_onReturn);
    loadClipboardAutoFillPref();
    _startBurst();
  }

  @override
  void dispose() {
    clipboardAutoFillEnabled.removeListener(_onEnabledChanged);
    clipboardAutoFillReturnTick.removeListener(_onReturn);
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    if (state == AppLifecycleState.resumed) {
      _startBurst();
    } else {
      _stopBurst();
    }
  }

  void _onEnabledChanged() {
    _lastSeen = null;
    if (clipboardAutoFillEnabled.value) {
      _startBurst();
    } else {
      _stopBurst();
    }
  }

  void _onReturn() {
    _startBurst();
  }

  void _stopBurst() {
    _timer?.cancel();
    _timer = null;
    _readsLeft = 0;
  }

  /// Reads immediately, then once per second for a few seconds (a burst), so
  /// there is no permanent background polling.
  void _startBurst() {
    _stopBurst();
    if (kIsWeb) {
      // 网页端调用读取剪贴板会弹 iOS 系统的「粘贴」授权气泡（例如送礼后
      // 礼物弹窗关闭触发页面返回时也会弹），所以不在后台/返回时自动读取；
      // 只在控制台输入框里的「粘贴」按钮或打开控制台时按需读取。
      return;
    }
    if (_lifecycle != AppLifecycleState.resumed ||
        !clipboardAutoFillEnabled.value) {
      return;
    }
    _readsLeft = _burstReads;
    _readOnce();
    _timer = Timer.periodic(_burstInterval, (timer) {
      if (_readsLeft <= 1 ||
          _lifecycle != AppLifecycleState.resumed ||
          !clipboardAutoFillEnabled.value) {
        timer.cancel();
        _timer = null;
        return;
      }
      _readsLeft--;
      _readOnce();
    });
  }

  Future<void> _readOnce() async {
    if (_polling || !mounted || !clipboardAutoFillEnabled.value) return;
    if (!context.read<SessionController>().isSvipActive) return;
    final room = context.read<RoomController>();
    _polling = true;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      final text = data?.text;
      final trimmed = text?.trim() ?? '';
      final previous = _lastSeen;
      _lastSeen = trimmed;
      if (!shouldAutoFillClipboard(text: text, lastSeen: previous)) return;
      // 只识别直播间分享链接和主播主页分享名片；其他格式不自动弹出控制台。
      if (!isRecognizedCaptureLinkText(text)) return;
      room.update((s) => s.copyWith(captureInput: trimmed));
      final navContext = appNavigatorKey.currentContext;
      if (navContext == null || !navContext.mounted) return;
      if (!consoleSheetOpen) {
        showConsoleSheet(navContext, room);
      }
      final messenger = ScaffoldMessenger.maybeOf(navContext);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('已自动读取剪贴板内容')));
    } catch (_) {
      // Clipboard reads can fail when the app is not focused; ignore.
    } finally {
      _polling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSvip = context.watch<SessionController>().isSvipActive;
    if (isSvip && !_wasSvip) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startBurst();
      });
    }
    _wasSvip = isSvip;
    return const SizedBox.shrink();
  }
}

/// 后台开通/续费会员后的全局弹窗提示：SessionController 刷新用户信息时
/// 发现会员状态从「非会员」变为有效（开通）或到期时间被延长（续费），
/// 在这里弹出「会员已开通/已续费」提示，买家无需重新登录即可看到。
class SvipGrantedDialogHost extends StatefulWidget {
  const SvipGrantedDialogHost({super.key});

  @override
  State<SvipGrantedDialogHost> createState() => _SvipGrantedDialogHostState();
}

class _SvipGrantedDialogHostState extends State<SvipGrantedDialogHost> {
  bool _showing = false;

  Future<void> _present() async {
    if (_showing || !mounted) return;
    final session = context.read<SessionController>();
    final untilRaw = session.svipGrantedUntil;
    if (untilRaw == null) return;
    final renewal = session.svipGrantedRenewal;
    final navContext = appNavigatorKey.currentContext;
    if (navContext == null || !navContext.mounted) return;
    _showing = true;
    session.consumeSvipGrantedNotice();
    final expiry = DateTime.tryParse(untilRaw)?.toLocal();
    final expiryLabel = expiry == null
        ? ''
        : '${expiry.year}-${expiry.month.toString().padLeft(2, '0')}-${expiry.day.toString().padLeft(2, '0')}';
    try {
      await showDialog<void>(
        context: navContext,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: const Color(0xFF1E1D33),
          title: Text(
            renewal ? '会员已续费' : '会员已开通',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          content: Text(
            '${renewal ? 'SVIP 续费成功' : 'SVIP 会员已开通'}'
            '${expiryLabel.isEmpty ? '' : '\n到期时间：$expiryLabel'}',
            style: const TextStyle(height: 1.5),
          ),
          actions: [
            TextButton(
              key: const Key('svipGrantedConfirmButton'),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
    } finally {
      _showing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    if (session.svipGrantedUntil != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _present();
      });
    }
    return const SizedBox.shrink();
  }
}

/// Triggers a clipboard read burst whenever a page is popped / returned to.
class _ClipboardReturnObserver extends NavigatorObserver {
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    notifyClipboardAutoFillReturn();
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1B1440), Color(0xFF070614)],
          ),
        ),
        child: const Center(
          child: Text(
            '极光之恋',
            style: TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: 6,
              shadows: [Shadow(color: Color(0xFF7C5CFF), blurRadius: 18)],
            ),
          ),
        ),
      ),
    );
  }
}
