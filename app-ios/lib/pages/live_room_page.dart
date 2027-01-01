import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/app_config.dart';
import '../core/app_route_observer.dart';
import '../models/captured_room.dart';
import '../models/enums.dart';
import '../models/gift.dart';
import '../models/room_state.dart';
import '../services/gift_controller.dart';
import '../services/live_capture_service.dart';
import '../services/realtime_danmaku_service.dart';
import '../state/room_controller.dart';
import '../state/session_controller.dart';
import 'ai_chat_page.dart';
import '../widgets/console/console_sheet.dart';
import '../widgets/room/non_member_watermark.dart';
import '../widgets/room/audience_sheet.dart';
import '../widgets/room/bottom_bar.dart';
import '../widgets/room/contribution_panel.dart';
import '../widgets/room/danmaku_layer.dart';
import '../widgets/room/room_input_panel.dart';
import '../widgets/room/emoji_panel.dart';
import '../widgets/room/exhibit_overlay.dart';
import '../widgets/room/gift_banner_overlay.dart';
import '../widgets/room/gift_combo_overlay.dart';
import '../widgets/room/gift_effect_overlay.dart';
import '../widgets/room/gift_panel.dart';
import '../widgets/room/room_edit_dialogs.dart';
import '../widgets/room/misc_overlays.dart';
import '../widgets/room/pk_overlay.dart';
import '../widgets/room/room_background.dart';
import '../widgets/room/room_wallpaper_actions.dart';
import '../widgets/room/top_overlay.dart';

class LiveRoomPage extends StatefulWidget {
  const LiveRoomPage({super.key, this.onClose, this.isActive = true});

  /// 右上角 X 的点击行为；主框架里用于返回首页，未提供时默认退出应用。
  final VoidCallback? onClose;

  /// 当前是否选中直播间页签（主框架底部栏切走时为 false）。
  final bool isActive;

  /// 退出直播间多久算「长时间退出」：超过后回来不重抓直播画面，回退壁纸。
  static Duration recaptureIdleLimit = const Duration(minutes: 10);

  @override
  State<LiveRoomPage> createState() => _LiveRoomPageState();
}

class _LiveRoomPageState extends State<LiveRoomPage>
    with WidgetsBindingObserver, RouteAware {
  final Random _random = Random();
  bool _showRankPanel = false;
  bool _composerOpen = false;
  bool _keyboardWasVisible = false;
  RoomController? _limitController;
  Timer? _roomLimitTimer;
  String _roomLimitKey = '';
  bool _roomLimitDialogShowing = false;
  PageRoute<dynamic>? _observedRoute;
  bool _routeCovered = false;
  String? _pausedBackgroundKey;

  /// 同一房间 10 分钟体验限制总开关（用户要求关闭，保留代码方便以后开启）。
  static const bool roomSessionLimitEnabled = false;

  /// 同一抖音分享房间（模拟抖音）单次连续体验上限 10 分钟，到时提示重启。
  static const Duration roomSessionLimit = Duration(minutes: 10);
  Timer? _pkTicker;

  bool _restoringDanmaku = false;
  bool _danmakuPending = false;

  /// 离开直播间（点右上角 X / 切到其它底栏页签）时是否已停止采集。
  /// 停止后隐藏/暂停采集画面（不再出声），回到直播间时按原采集地址重新采集。
  bool _captureStopped = false;

  /// 离开直播间（点 X 停止采集）的时间；回来时超过 [recaptureIdleLimit]
  /// 就不再重抓直播画面，直接回退到壁纸。
  DateTime? _captureStoppedAt;
  bool _recapturing = false;
  bool _recapturePending = false;
  String _recaptureInput = '';
  String _captureStoppedBgSig = '';
  String _captureStoppedRoomId = '';
  int _recaptureGeneration = 0;
  int _danmakuGeneration = 0;
  String _danmakuSessionId = '';

  // 提前绑定应用级服务，供 dispose 时（不能用 context）停止采集/弹幕资源。
  RealtimeDanmakuService? _realtimeSvc;
  LiveCaptureService? _captureSvc;
  SessionController? _sessionSvc;
  RoomController? _roomSvc;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _limitController = context.read<RoomController>();
    _limitController!.addListener(_onRoomLimitStateChanged);
    _syncRoomLimitTimer();
    _pkTicker = Timer.periodic(const Duration(seconds: 2), (_) => _tickPk());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureDanmakuVisible();
      _limitController?.ensureLivePkSession();
    });
  }

  String _backgroundSignature(BackgroundState bg) {
    final playlist = bg.playlist
        .map((e) => '${e.kind.name}:${e.path}:${e.loopMuted ? 1 : 0}')
        .join(',');
    return '${bg.kind.name}|${bg.path ?? ''}|${bg.loopMuted ? 1 : 0}|$playlist';
  }

  void _toggleWallpaperPause() {
    final background = context.read<RoomController>().state.background;
    if (!background.canPause) return;
    final key = _backgroundSignature(background);
    setState(() {
      _pausedBackgroundKey = _pausedBackgroundKey == key ? null : key;
    });
  }

  /// 双击直播间壁纸：动态/轮播壁纸暂停/继续；默认（或图片）壁纸弹出
  /// 「更改壁纸」确认，确认后打开与控制台「1. 直播间壁纸」相同的壁纸
  /// 设置程序（同一程序，不同入口）。单击不触发任何操作。
  void _handleBackgroundDoubleTap() {
    final background = context.read<RoomController>().state.background;
    if (background.canPause) {
      _toggleWallpaperPause();
      return;
    }
    if (background.isCapturedStream) return;
    unawaited(_confirmChangeWallpaper());
  }

  Future<void> _confirmChangeWallpaper() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('更改壁纸', style: TextStyle(color: Colors.white)),
        content: const Text(
          '是否更改直播间壁纸？',
          style: TextStyle(color: Color(0xFFD5D5E6)),
        ),
        actions: [
          TextButton(
            key: const Key('changeWallpaperCancelButton'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            key: const Key('changeWallpaperConfirmButton'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await showRoomWallpaperSheet(
      context,
      controller: context.read<RoomController>(),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    try {
      _realtimeSvc = context.read<RealtimeDanmakuService>();
    } catch (_) {}
    try {
      _captureSvc = context.read<LiveCaptureService>();
    } catch (_) {}
    try {
      _sessionSvc = context.read<SessionController>();
    } catch (_) {}
    try {
      _roomSvc = context.read<RoomController>();
    } catch (_) {}
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && route != _observedRoute) {
      if (_observedRoute != null) appRouteObserver.unsubscribe(this);
      _observedRoute = route;
      appRouteObserver.subscribe(this, route);
    }
  }

  /// 直播间被整页路由（展馆/充值/个人中心/AI 聊天等）盖住时停止特效，
  /// 返回直播间后恢复；底部弹窗（礼物面板/控制台）不触发。
  @override
  void didPushNext() {
    if (!widget.isActive || _routeCovered) return;
    _routeCovered = true;
    context.read<GiftController>().setRoomActive(false);
  }

  @override
  void didPopNext() {
    if (!_routeCovered) return;
    _routeCovered = false;
    if (widget.isActive) {
      context.read<GiftController>().setRoomActive(true);
    }
  }

  bool _isCapturedBackground(BackgroundState bg) => bg.isCapturedStream;

  String _originalCaptureInput(RoomController controller) {
    final captured = controller.state.capturedInput.trim();
    if (captured.isNotEmpty) return captured;
    return (controller.currentRoom?.input ?? '').trim();
  }

  T? _tryReadService<T>() {
    try {
      return context.read<T>();
    } catch (_) {
      return null;
    }
  }

  /// 停止采集：取消进行中的弹幕恢复、断开实时弹幕连接，并按需请求服务端
  /// 停止弹幕会话；采集画面由 build 中的播放暂停逻辑立即释放（不再有声音）。
  void _stopCaptureResources({required bool stopDanmakuServer}) {
    _danmakuGeneration++;
    _danmakuPending = false;
    final realtime = _realtimeSvc ?? _tryReadService<RealtimeDanmakuService>();
    if (realtime != null) {
      unawaited(realtime.disconnect().then<void>((_) {}, onError: (_) {}));
    }
    if (!stopDanmakuServer) return;
    final token =
        (_sessionSvc ?? _tryReadService<SessionController>())?.token ?? '';
    final roomId =
        (_roomSvc ?? _tryReadService<RoomController>())?.state.capturedRoomId
            .trim() ??
        '';
    final sessionId = _danmakuSessionId;
    _danmakuSessionId = '';
    if (token.isEmpty || (roomId.isEmpty && sessionId.isEmpty)) return;
    final service = _captureSvc ?? _tryReadService<LiveCaptureService>();
    if (service == null) return;
    unawaited(
      service
          .stopDanmaku(
            token: token,
            sessionId: sessionId.isEmpty ? null : sessionId,
            roomId: roomId.isEmpty ? null : roomId,
          )
          .then<void>((_) {}, onError: (_) {}),
    );
  }

  void _clearCaptureStoppedState() {
    _captureStopped = false;
    _recaptureInput = '';
    _captureStoppedBgSig = '';
    _captureStoppedRoomId = '';
    _captureStoppedAt = null;
  }

  /// 点右上角 X：停止采集并退出直播间（回到首页/SVIP 页）。
  void _handleClose() {
    final controller = context.read<RoomController>();
    final state = controller.state;
    final captured = _isCapturedBackground(state.background);
    _recaptureGeneration++;
    _captureStopped = true;
    if (captured) {
      _recaptureInput = _originalCaptureInput(controller);
      _captureStoppedBgSig = _backgroundSignature(state.background);
      _captureStoppedRoomId = state.capturedRoomId;
      _captureStoppedAt = DateTime.now();
      _stopCaptureResources(stopDanmakuServer: true);
    } else {
      // 非采集背景：只暂停画面，不停实时弹幕会话，也不触发返回重采。
      _recaptureInput = '';
      _captureStoppedBgSig = '';
      _captureStoppedRoomId = '';
    }
    if (mounted) setState(() {});
    (widget.onClose ?? () => SystemNavigator.pop())();
  }

  @override
  void didUpdateWidget(covariant LiveRoomPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive && _captureStopped) {
      unawaited(_recaptureOnReturn());
    }
  }

  void _resumeRealtimeDanmakuIfNeeded() {
    if (!mounted) return;
    final room = _roomSvc ?? _tryReadService<RoomController>();
    if (room?.state.danmakuMode == DanmakuMode.realtime) {
      unawaited(_ensureDanmakuVisible());
    }
  }

  /// 回到直播间：若有原采集地址且离开期间背景/房间未被改动，
  /// 按原地址重新采集并恢复播放；否则只恢复原画面。
  Future<void> _recaptureOnReturn() async {
    if (!mounted) return;
    if (_recapturing) {
      _recapturePending = true;
      return;
    }
    _recapturing = true;
    final generation = ++_recaptureGeneration;
    try {
      final controller = context.read<RoomController>();
      final state = controller.state;
      final stoppedAt = _captureStoppedAt;
      if (stoppedAt != null &&
          DateTime.now().difference(stoppedAt) > LiveRoomPage.recaptureIdleLimit) {
        // 长时间退出直播间后再回来：不再重新抓取直播画面，清掉采集状态回退到壁纸。
        // 此处在 didUpdateWidget（build 阶段）被调用，先让出一帧再改 RoomController，
        // 否则 provider 会在构建中 markNeedsBuild 触发断言。
        await Future<void>.delayed(Duration.zero);
        if (!mounted ||
            generation != _recaptureGeneration ||
            !widget.isActive ||
            !_captureStopped) {
          return;
        }
        controller.resetCapturedToWallpaper();
        setState(_clearCaptureStoppedState);
        _resumeRealtimeDanmakuIfNeeded();
        return;
      }
      final input = _recaptureInput.trim();
      final bgUnchanged =
          _captureStoppedBgSig.isNotEmpty &&
          _backgroundSignature(state.background) == _captureStoppedBgSig &&
          state.capturedRoomId == _captureStoppedRoomId;
      if (input.isEmpty || !bgUnchanged) {
        if (mounted) {
          setState(_clearCaptureStoppedState);
        } else {
          _clearCaptureStoppedState();
        }
        _resumeRealtimeDanmakuIfNeeded();
        return;
      }
      final token = context.read<SessionController>().token;
      if (token == null || token.isEmpty) {
        if (mounted) {
          setState(_clearCaptureStoppedState);
        } else {
          _clearCaptureStoppedState();
        }
        _resumeRealtimeDanmakuIfNeeded();
        return;
      }
      final data = await context.read<LiveCaptureService>().parseDouyinShare(
        token: token,
        input: input,
      );
      if (!mounted) return;
      if (generation != _recaptureGeneration ||
          !widget.isActive ||
          !_captureStopped) {
        return;
      }
      final current = controller.state;
      if (_backgroundSignature(current.background) != _captureStoppedBgSig ||
          current.capturedRoomId != _captureStoppedRoomId) {
        setState(_clearCaptureStoppedState);
        _resumeRealtimeDanmakuIfNeeded();
        return;
      }
      final captured = CapturedRoom.fromParseData(input, data);
      final hasStream =
          captured.streamUrl.isNotEmpty ||
          captured.hlsUrl.isNotEmpty ||
          captured.flvUrl.isNotEmpty;
      if (!hasStream) {
        throw const ApiException('NO_STREAM', '未获取到直播画面地址');
      }
      controller.applyCapturedRoom(captured);
      if (!mounted) return;
      setState(_clearCaptureStoppedState);
      _resumeRealtimeDanmakuIfNeeded();
    } catch (_) {
      if (!mounted) return;
      if (generation != _recaptureGeneration ||
          !widget.isActive ||
          !_captureStopped) {
        return;
      }
      setState(() {
        _captureStopped = false;
        _recaptureInput = '';
      });
      _resumeRealtimeDanmakuIfNeeded();
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(const SnackBar(content: Text('按原地址重新采集失败，请到控制台重新采集')));
    } finally {
      _recapturing = false;
      if (_recapturePending && mounted && widget.isActive && _captureStopped) {
        _recapturePending = false;
        unawaited(_recaptureOnReturn());
      } else {
        _recapturePending = false;
      }
    }
  }

  /// 若上次退出前停留在「实时弹幕」模式：启动时自动重连上次采集的直播间；
  /// 没有采集记录或连接失败时回退到系统预设弹幕，避免进入直播间后一条弹幕都没有。
  Future<void> _ensureDanmakuVisible() async {
    if (!mounted) return;
    if (_restoringDanmaku) {
      _danmakuPending = true;
      return;
    }
    final room = context.read<RoomController>();
    if (room.state.danmakuMode != DanmakuMode.realtime) return;
    final session = context.read<SessionController>();
    final token = session.token;
    final roomId = room.state.capturedRoomId;
    if (token == null || roomId.isEmpty) {
      room.update((s) => s.copyWith(danmakuMode: DanmakuMode.system));
      return;
    }
    if (!widget.isActive || _captureStopped) return;
    _restoringDanmaku = true;
    final gen = ++_danmakuGeneration;
    bool stillValid() =>
        mounted &&
        widget.isActive &&
        !_captureStopped &&
        gen == _danmakuGeneration;
    try {
      final realtime = context.read<RealtimeDanmakuService>();
      final data = await context.read<LiveCaptureService>().startDanmaku(
        token: token,
        roomId: roomId,
      );
      final wsUrl = data['wsUrl'] as String? ?? '';
      final sessionId = data['sessionId'] is String
          ? data['sessionId'] as String
          : '';
      if (wsUrl.isEmpty) {
        throw const ApiException('BAD_RESPONSE', '服务端未返回弹幕连接地址');
      }
      if (!stillValid()) return;
      if (sessionId.isNotEmpty) _danmakuSessionId = sessionId;
      await realtime.connect(baseUrl: AppConfig.apiBaseUrl, wsUrl: wsUrl);
      await Future<void>.delayed(const Duration(seconds: 4));
      if (!stillValid()) return;
      if (!realtime.isConnected) {
        await realtime.disconnect();
        if (stillValid()) {
          room.update((s) => s.copyWith(danmakuMode: DanmakuMode.system));
        }
      }
    } catch (_) {
      if (stillValid()) {
        room.update((s) => s.copyWith(danmakuMode: DanmakuMode.system));
      }
    } finally {
      _restoringDanmaku = false;
      if (_danmakuPending) {
        _danmakuPending = false;
        if (mounted && widget.isActive && !_captureStopped) {
          unawaited(_ensureDanmakuVisible());
        }
      }
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _observedRoute = null;
    WidgetsBinding.instance.removeObserver(this);
    _limitController?.removeListener(_onRoomLimitStateChanged);
    _roomLimitTimer?.cancel();
    _pkTicker?.cancel();
    final roomState = _roomSvc?.state;
    final captured =
        roomState != null && _isCapturedBackground(roomState.background);
    _stopCaptureResources(stopDanmakuServer: captured);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final visible = MediaQuery.of(context).viewInsets.bottom > 0;
      if (visible) {
        _keyboardWasVisible = true;
      } else if (_keyboardWasVisible) {
        _keyboardWasVisible = false;
        // 按返回键/收起键盘后，连同输入面板和表情行一起关闭，回到正常直播间。
        if (_composerOpen) {
          setState(() => _composerOpen = false);
        }
      }
    });
  }

  void _onRoomLimitStateChanged() {
    _syncRoomLimitTimer();
  }

  String _currentLimitRoomKey() {
    final c = _limitController;
    if (c == null) return '';
    final current = c.currentRoom;
    final key = (current?.webRid ?? '').trim().isNotEmpty
        ? current!.webRid.trim()
        : (current?.roomId ?? '').trim().isNotEmpty
        ? current!.roomId.trim()
        : c.state.capturedRoomId.trim();
    return key;
  }

  void _syncRoomLimitTimer() {
    if (!mounted || !roomSessionLimitEnabled) return;
    final key = _currentLimitRoomKey();
    if (key == _roomLimitKey) return;
    _roomLimitKey = key;
    _roomLimitTimer?.cancel();
    _roomLimitTimer = null;
    if (key.isEmpty) return;
    _roomLimitTimer = Timer(roomSessionLimit, _showRoomLimitDialog);
  }

  Future<void> _showRoomLimitDialog() async {
    if (!mounted || _roomLimitDialogShowing) return;
    _roomLimitDialogShowing = true;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('体验时间已到'),
        content: const Text(
          '同一房间已连续体验 10 分钟，请重启软件后继续使用。',
          key: Key('roomLimitMessage'),
          style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
        ),
        actions: [
          TextButton(
            key: const Key('roomLimitRestartButton'),
            onPressed: () async {
              if (dialogContext.mounted) Navigator.of(dialogContext).pop();
              try {
                await const MethodChannel('com.liveroom.display')
                    .invokeMethod('restartApp');
              } catch (_) {}
            },
            child: const Text('重启软件'),
          ),
        ],
      ),
    );
    _roomLimitDialogShowing = false;
  }

  void _openAudienceSheet(RoomController controller) {
    String? token;
    try {
      token = Provider.of<SessionController>(context, listen: false).token;
    } catch (_) {
      token = null;
    }
    showAudienceSheet(context, controller, authToken: token);
  }

  static const List<String> _robotGifts = ['小心心', '玫瑰', '抖音', '人气票'];

  void _tickPk() {
    if (!mounted) return;
    final controller = context.read<RoomController>();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    controller.update((state) {
      var next = state;
      // 直播间双人/四人 PK（1.1.55 实测：蓝方/右方模拟观众送礼涨得多，红方/左方仅偶发小涨）
      if (state.pkMode == PkMode.teamDouble) {
        next = next.copyWith(
          teamPk: next.teamPk.copyWith(
            leftScore: next.teamPk.leftScore + _random.nextInt(80),
            rightScore: next.teamPk.rightScore + _random.nextInt(80),
          ),
        );
      } else if (state.pkMode == PkMode.liveDouble ||
          state.pkMode == PkMode.liveQuad) {
        // 1.1.55：倒计时结束后血条冻结，直到控制台清空血条。
        if (state.isLivePkActiveAt(nowMs)) {
          var left = next.teamPk.leftScore;
          var right = next.teamPk.rightScore;
          right += 40 + _random.nextInt(160);
          if (_random.nextInt(100) < 10) {
            left += 8 + _random.nextInt(80);
          }
          next = next.copyWith(
            teamPk: next.teamPk.copyWith(leftScore: left, rightScore: right),
          );
        }
      }
      // 9. 团播双人PK血条：独立计分（1.1.55 console_dual_pk_*），模拟机器人送礼：
      // 右方（蓝方）大额偏多、左方偶尔小涨；前 30 秒双倍助力期间分数 ×2。
      if (next.dualPkEnabled) {
        final bonus = next.dualPkBonusRemainingSecondsAt(nowMs) > 0;
        final mult = bonus ? 2 : 1;
        var left = next.dualPkLeftAmount;
        var right = next.dualPkRightAmount;
        var leftGift = next.dualPkLeftGift;
        var rightGift = next.dualPkRightGift;
        if (_random.nextInt(100) < 60) {
          right += (800 + _random.nextInt(3200)) * mult;
          rightGift = _robotGifts[_random.nextInt(_robotGifts.length)];
        }
        if (_random.nextInt(100) < 18) {
          left += (60 + _random.nextInt(240)) * mult;
          leftGift = _robotGifts[_random.nextInt(_robotGifts.length)];
        }
        if (left != next.dualPkLeftAmount || right != next.dualPkRightAmount) {
          next = next.copyWith(
            dualPkLeftAmount: left,
            dualPkRightAmount: right,
            dualPkLeftGift: leftGift,
            dualPkRightGift: rightGift,
          );
        }
      }
      return next;
    }, persist: false);
  }

  void _openConsole() {
    showConsoleSheet(context, context.read<RoomController>());
  }

  /// 「直播广场」：列出已采集的多个直播间，点选即可切换（没有采集时给出引导）。
  Future<void> _openLiveSquareSheet(
    BuildContext context,
    RoomController controller,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF161822),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    const Text(
                      '直播广场',
                      key: Key('liveSquareTitle'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        key: const Key('liveSquareClose'),
                        tooltip: '关闭',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(
                          Icons.close,
                          color: Colors.white70,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) {
                    final rooms = controller.rooms;
                    final current = controller.roomIndex;
                    if (rooms.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          '当前直播间：${controller.state.anchor.nickname}\n'
                          '在控制台「1. 直播间壁纸」粘贴直播间分享链接采集后，可在这里切换多个直播间。',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                      );
                    }
                    return ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: rooms.length,
                        separatorBuilder: (_, _) => const Divider(
                          color: Colors.white12,
                          height: 1,
                        ),
                        itemBuilder: (_, i) {
                          final r = rooms[i];
                          final name = r.nickname.isNotEmpty
                              ? r.nickname
                              : '直播间 ${i + 1}';
                          final active = i == current;
                          return ListTile(
                            key: Key('liveSquareRoom_$i'),
                            dense: true,
                            title: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: active
                                    ? const Color(0xFF8B5CF6)
                                    : Colors.white,
                                fontWeight: active
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                            subtitle: r.title.isNotEmpty
                                ? Text(
                                    r.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white54,
                                      fontSize: 11,
                                    ),
                                  )
                                : null,
                            trailing: active
                                ? const Icon(
                                    Icons.check_circle,
                                    color: Color(0xFF8B5CF6),
                                    size: 18,
                                  )
                                : null,
                            onTap: () {
                              controller.selectRoom(i);
                              Navigator.of(sheetContext).pop();
                            },
                          );
                        },
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          ),
        );
      },
    );
  }

  /// 底部爱心按钮（qa03）：原版「直接赠送一个小心心」。
  Future<void> sendHeartGift() async {
    final gc = context.read<GiftController>();
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (gc.catalog == null) {
      await gc.init();
    }
    GiftItem? heart;
    for (final g
        in gc.catalog?.itemsByDirectory['tuijian'] ?? const <GiftItem>[]) {
      if (g.name == '小心心') {
        heart = g;
        break;
      }
    }
    heart ??= gc.catalog?.findByName('小心心');
    if (!mounted) return;
    if (heart == null) {
      messenger?.showSnackBar(const SnackBar(content: Text('小心心暂不可用，请稍后再试')));
      return;
    }
    try {
      await gc.sendGift(heart, count: 1);
    } on ApiException catch (e) {
      if (e.code == 'FEATURE_DISABLED') return;
      messenger?.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger?.showSnackBar(const SnackBar(content: Text('小心心暂不可用，请稍后再试')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RoomController>();
    final gc = context.watch<GiftController>();
    final realtime = context.read<RealtimeDanmakuService>();
    final s = controller.state;
    final clean = s.display.cleanScreen;
    final backgroundKey = _backgroundSignature(s.background);
    final wallpaperPaused =
        _pausedBackgroundKey != null && _pausedBackgroundKey == backgroundKey;
    final capturedActive = _isCapturedBackground(s.background);
    final playbackSuspended = _captureStopped || !widget.isActive;
    final pkLiveActive =
        s.pkMode == PkMode.liveDouble || s.pkMode == PkMode.liveQuad;
    final showDualPk = !pkLiveActive && s.dualPkEnabled;
    final pkActive = s.pkMode != PkMode.none || s.dualPkEnabled;
    // 输入框区域实际高度 = 底部安全区 + 底部 padding 8 + 输入栏 40（图标 40dp）。
    // 弹幕列表底边与输入栏顶边对齐，最后一排自带的 3px 行间距就是两者的视觉间距。
    // 输入状态：输入面板嵌入页面底部，直播间画面缩放到输入面板上方。
    final bottomBarHeight = MediaQuery.paddingOf(context).bottom + 8 + 40;
    // PK / 单人拉票血条在顶部；团播/语音厅三个成员头像不显示（对齐 1.1.55）。
    final danmakuBottom = _composerOpen ? 0.0 : bottomBarHeight;

    // 直播间嵌在 MainShell 的 Scaffold 里，软键盘弹起时外层 Scaffold 已经
    // 按 viewInsets 把页面高度缩到键盘上方；这里不能再额外按键盘高度上移，
    // 否则会重复扣一次键盘高度，在输入栏与键盘之间露出一块黑色区域。
    // 直播间是按 1.1.55 固定尺寸还原的仿直播界面：系统字号很大（1.3x/2.0x）时
    // 聊天、提示、底栏文字会互相覆盖，这里把直播间内的字号缩放封顶到 1.0。
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.8,
      maxScaleFactor: 1.0,
      child: Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity > 200) {
            controller.nextRoom();
          } else if (velocity < -200) {
            controller.prevRoom();
          }
        },
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (pkLiveActive)
                    const Positioned.fill(
                      child: ColoredBox(color: Color(0xFF20212B)),
                    ),
                  if (capturedActive && playbackSuspended)
                    // 离开直播间 / 点 X 停止采集：释放采集画面播放器（不再有声音）。
                    ColoredBox(
                      color: Colors.black,
                      child: _recapturing
                          ? const Center(
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : null,
                    )
                  else
                    RoomBackground(
                      background: s.background,
                      pkMode: s.pkMode,
                      paused: wallpaperPaused || playbackSuspended,
                    ),
                  // 双击壁纸（只挂在背景层，不拦截上层按钮的单击；单击壁纸无操作）。
                  if (!clean && !_composerOpen)
                    Positioned.fill(
                      child: GestureDetector(
                        key: const Key('roomBackgroundDoubleTap'),
                        behavior: HitTestBehavior.opaque,
                        onDoubleTap: _handleBackgroundDoubleTap,
                      ),
                    ),
                  // 发言弹幕在礼物特效下层：特效播放时盖住弹幕发言，但仍位于
                  // 顶栏/底部栏/连击按钮/礼物面板/控制台等交互 UI 之下。
                  if (!clean)
                    Positioned(
                      key: const Key('roomDanmakuLayer'),
                      left: 10,
                      right: 10,
                      bottom: danmakuBottom,
                      height: DanmakuLayer.heightFor(context),
                      child: DanmakuLayer(
                        controller: controller,
                        realtime: realtime,
                      ),
                    ),
                  Positioned.fill(
                    key: const Key('roomGiftEffectLayer'),
                    child: GiftEffectOverlay(controller: gc),
                  ),
                  if (!clean)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: TopOverlay(
                            state: s,
                            onClose: _handleClose,
                            onLiveSquareTap: () =>
                                _openLiveSquareSheet(context, controller),
                            onOnlineTap: () => _openAudienceSheet(controller),
                            onOnlineLongPress: () => setState(
                              () => _showRankPanel = !_showRankPanel,
                            ),
                            onAnchorAvatarTap: () =>
                                showAnchorInfoDialog(context, controller),
                            onAnchorInfoTap: () =>
                                showAnchorInfoDialog(context, controller),
                            onViewerTap: (_) => _openAudienceSheet(controller),
                          ),
                        ),
                      ),
                    ),
                  if (!clean && _showRankPanel)
                    Positioned(
                      left: 10,
                      top: 190,
                      child: ContributionPanel(state: s),
                    ),
                  if (!clean && s.display.luckyBag)
                    const Positioned(
                      left: 12,
                      top: 168,
                      child: LuckyBagOverlay(),
                    ),
                  if (!clean)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ExhibitOverlay(display: s.display),
                      ),
                    ),
                  // 1.1.55「6. 礼物托盘」不是直播间常驻装饰，而是大礼物连击横幅
                  // 上的动画皮肤，见 GiftBannerOverlay / gift_tray.dart。
                  if (!clean && pkLiveActive)
                    Positioned.fill(
                      key: const Key('roomPkExtrasLayer'),
                      child: IgnorePointer(child: PkLiveExtras(state: s)),
                    ),
                  if (!clean && pkActive)
                    Positioned(
                      key: const Key('roomPkOverlayLayer'),
                      left: 0,
                      right: 0,
                      top: pkLiveActive
                          ? pkLiveHeaderTop(context)
                          : (showDualPk
                                ? pkLiveBarTop(context)
                                : pkOverlayTop(context)),
                      child: PkOverlay(
                        state: s,
                        onPkEndAcknowledged: () => controller.update(
                          (st) => st.copyWith(pkEndAcknowledged: true),
                        ),
                        onDualRoundEnd: controller.finalizeDualPkRound,
                      ),
                    ),
                  if (!clean &&
                      s.display.cart &&
                      s.group.mode == GroupMode.none)
                    const Positioned(
                      left: 12,
                      bottom: 90,
                      child: CartOverlay(),
                    ),
                  if (!clean && !_composerOpen)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          // 对齐抖音底栏高度：底部留白 8→3dp（≈下移 14px）。
                          padding: const EdgeInsets.fromLTRB(16, 0, 8, 3),
                          child: BottomBar(
                            aiEntryMode: s.display.aiEntryMode,
                            avatarPath: s.me.avatarPath,
                            level: s.me.level,
                            showInputAvatar: s.showInputAvatar,
                            hideAvatarLevel: s.display.hideAvatar,
                            heartComboDeadline:
                                (gc.combo != null &&
                                    gc.combo!.gift.name == '小心心' &&
                                    !gc.combo!.isExpired)
                                ? gc.combo!.deadline
                                : null,
                            onAvatarTap: () =>
                                showMyInfoDialog(context, controller),
                            onAiTap: () {
                              if (s.display.aiEntryMode != AiEntryMode.ai) {
                                return;
                              }
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const AiChatPage(),
                                ),
                              );
                            },
                            onHeartTap: () => sendHeartGift(),
                            onInputTap: () =>
                                setState(() => _composerOpen = true),
                            onSendMessage: controller.sendMyDanmaku,
                            onGiftTap: () => showGiftPanel(context),
                            onSmileyTap: () =>
                                showEmojiPanel(context, controller),
                            onConsoleTap: () {
                              if (clean) {
                                controller.setCleanScreen(false);
                              } else {
                                _openConsole();
                              }
                            },
                          ),
                        ),
                      ),
                    ),
                  if (!clean && controller.rooms.length > 1)
                    Positioned(
                      right: 8,
                      top: 176,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '直播间 ${controller.roomIndex + 1}/${controller.rooms.length}',
                              key: const Key('multiRoomIndicator'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _RoomNavButton(
                                key: const Key('multiRoomPrev'),
                                label: '上一间',
                                onTap: controller.prevRoom,
                              ),
                              const SizedBox(width: 4),
                              _RoomNavButton(
                                key: const Key('multiRoomNext'),
                                label: '下一间',
                                onTap: controller.nextRoom,
                              ),
                              const SizedBox(width: 4),
                              _RoomNavButton(
                                key: const Key('multiRoomLatest'),
                                label: '回到最新',
                                onTap: controller.latestRoom,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  if (!clean)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: GiftBannerOverlay(controller: gc),
                      ),
                    ),
                  if (!clean &&
                      gc.combo != null &&
                      gc.combo!.gift.name != '小心心')
                    Positioned(
                      right: 10,
                      bottom: bottomBarHeight + 54,
                      child: RoomComboOverlay(controller: gc),
                    ),
                  if (clean)
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () => controller.setCleanScreen(false),
                      ),
                    ),
                  // 非会员水印固定在直播间最上层（盖住直播画面/弹幕/礼物特效等）。
                  const Positioned.fill(child: NonMemberWatermarkOverlay()),
                ],
              ),
            ),
            if (_composerOpen)
              RoomInputPanel(
                key: const Key('roomInlineComposer'),
                embedded: true,
                onSend: (text) {
                  controller.sendMyDanmaku(text);
                  setState(() => _composerOpen = false);
                },
                onClose: () {
                  if (mounted) setState(() => _composerOpen = false);
                },
              ),
          ],
        ),
      ),
      ),
    );
  }
}

class _RoomNavButton extends StatelessWidget {
  const _RoomNavButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 10),
        ),
      ),
    );
  }
}
