import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../models/captured_room.dart';
import '../../models/enums.dart';
import '../../models/room_state.dart';
import '../../services/capture_log_service.dart';
import '../../services/clipboard_auto_fill.dart';
import '../../services/live_capture_service.dart';
import '../../state/room_controller.dart';
import '../../state/session_controller.dart';
import '../room/room_wallpaper_actions.dart';
import 'console_widgets.dart';
import 'pk_icon_picker.dart';

class Section1Screen extends StatefulWidget {
  const Section1Screen({super.key, required this.controller});

  final RoomController controller;

  @override
  State<Section1Screen> createState() => _Section1ScreenState();
}

class _Section1ScreenState extends State<Section1Screen> {
  bool _capturing = false;
  bool _multiMode = false;
  bool _multiParsing = false;
  String? _captureStatus;
  final List<TextEditingController> _multiControllers = List.generate(
    5,
    (_) => TextEditingController(),
  );
  List<String> _multiStatuses = List.filled(5, '');
  Map<String, dynamic>? _quota;
  String? _quotaError;
  bool _quotaLoaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadQuota());
  }

  Future<void> _loadQuota() async {
    if (!mounted) return;
    final token = context.read<SessionController>().token;
    if (token == null) {
      setState(() {
        _quota = null;
        _quotaError = null;
        _quotaLoaded = true;
      });
      return;
    }
    try {
      final data = await context.read<LiveCaptureService>().fetchQuota(token);
      if (!mounted) return;
      setState(() {
        _quota = data;
        _quotaError = null;
        _quotaLoaded = true;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _quota = null;
        _quotaError = e.message;
        _quotaLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _quota = null;
        _quotaError = '获取失败，请稍后重试';
        _quotaLoaded = true;
      });
    }
  }

  void _applyQuotaFromResponse(Map<String, dynamic> data) {
    final quota = data['quota'];
    if (quota is Map) {
      setState(() {
        _quota = <String, dynamic>{
          ...?_quota,
          ...quota.cast<String, dynamic>(),
        };
        _quotaError = null;
        _quotaLoaded = true;
      });
    }
  }

  String _quotaText() {
    final quota = _quota;
    if (quota != null) {
      final used = quota['used'] ?? quota['used_today'] ?? 0;
      final limit = quota['limit'] ?? 0;
      final remaining = quota['remaining'] ?? 0;
      return '今日解析额度：已用$used次，上限$limit次，剩余$remaining次';
    }
    if (!_quotaLoaded) return '今日解析额度：加载中…';
    final error = _quotaError;
    if (error != null && error.isNotEmpty) return '今日解析额度：$error';
    return '今日解析额度：会员每日 30 次，非会员每日 1 次';
  }

  bool _capturedHasStream(CapturedRoom room) =>
      room.streamUrl.isNotEmpty ||
      room.hlsUrl.isNotEmpty ||
      room.flvUrl.isNotEmpty;

  void _logParseStart(String input, {String mode = 'single'}) {
    unawaited(
      CaptureLogService.instance.log(
        'parse_request',
        '开始解析直播间',
        level: 'info',
        input: input,
        detail: {'mode': mode},
      ),
    );
  }

  void _logParseSuccess(
    String input,
    CapturedRoom room,
    int elapsedMs, {
    String mode = 'single',
  }) {
    final hasStream = _capturedHasStream(room);
    unawaited(
      CaptureLogService.instance.log(
        hasStream ? 'parse_ok' : 'parse_no_stream',
        hasStream ? '解析成功' : '未返回直播画面地址',
        level: hasStream ? 'info' : 'warn',
        input: input,
        detail: {
          'mode': mode,
          'elapsedMs': elapsedMs,
          'roomId': room.roomId,
          'webRid': room.webRid,
          'nickname': room.nickname,
          'hasStreamUrl': room.streamUrl.isNotEmpty,
          'hasHlsUrl': room.hlsUrl.isNotEmpty,
          'hasFlvUrl': room.flvUrl.isNotEmpty,
        },
      ),
    );
    CaptureLogService.instance.setCaptureContext(
      input: input,
      roomId: room.roomId,
      webRid: room.webRid,
      nickname: room.nickname,
    );
  }

  void _logParseError(
    String input,
    Object error,
    int elapsedMs, {
    String mode = 'single',
  }) {
    if (error is ApiException) {
      unawaited(
        CaptureLogService.instance.log(
          'parse_failed',
          error.message,
          input: input,
          detail: {
            'mode': mode,
            'elapsedMs': elapsedMs,
            'code': error.code,
            'status': error.statusCode,
          },
        ),
      );
    } else {
      unawaited(
        CaptureLogService.instance.log(
          'parse_failed',
          '解析失败',
          input: input,
          detail: {
            'mode': mode,
            'elapsedMs': elapsedMs,
            'error': error.toString(),
          },
        ),
      );
    }
  }

  @override
  void dispose() {
    for (final controller in _multiControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _toggleMultiMode() {
    if (_capturing || _multiParsing) return;
    setState(() {
      _multiMode = !_multiMode;
      if (!_multiMode) {
        // 收起时清掉上一次多直播解析的逐条状态和校验提示，避免残留在控制台顶部。
        _captureStatus = null;
        _multiStatuses = List.filled(5, '');
      }
    });
  }

  void _setMultiStatus(int index, String status) {
    final next = List<String>.from(_multiStatuses);
    next[index] = status;
    setState(() => _multiStatuses = next);
  }

  Future<void> _parseMulti() async {
    if (_capturing || _multiParsing) return;
    final token = context.read<SessionController>().token;
    if (token == null) return;

    final inputs = [
      for (final controller in _multiControllers) controller.text.trim(),
    ];
    final nonEmpty = inputs.where((e) => e.isNotEmpty).toList();
    if (nonEmpty.length < 2 || nonEmpty.toSet().length != nonEmpty.length) {
      setState(() => _captureStatus = '请粘贴 2 至 5 个不同的直播间链接');
      return;
    }

    setState(() {
      _multiParsing = true;
      _captureStatus = null;
      _multiStatuses = [
        for (final input in inputs) input.isEmpty ? '' : '等待解析',
      ];
    });

    final service = context.read<LiveCaptureService>();
    final rooms = <CapturedRoom>[];
    try {
      for (var i = 0; i < inputs.length; i++) {
        final input = inputs[i];
        if (input.isEmpty) continue;
        if (!mounted) return;
        _setMultiStatus(i, '解析中…');
        setState(() => _captureStatus = '正在解析第 ${i + 1} 个直播间…');
        final started = DateTime.now();
        _logParseStart(input, mode: 'multi');
        try {
          final data = await service.parseDouyinShare(
            token: token,
            input: input,
          );
          final elapsedMs = DateTime.now().difference(started).inMilliseconds;
          final room = CapturedRoom.fromParseData(input, data);
          _logParseSuccess(input, room, elapsedMs, mode: 'multi');
          if (!mounted) return;
          _applyQuotaFromResponse(data);
          rooms.add(room);
          final hasStream = _capturedHasStream(room);
          _setMultiStatus(
            i,
            hasStream
                ? '已解析 · ${room.nickname.isNotEmpty ? room.nickname : '直播间 ${i + 1}'}'
                : '未获取到直播画面 · 请确认主播正在开播',
          );
        } on ApiException catch (e) {
          _logParseError(
            input,
            e,
            DateTime.now().difference(started).inMilliseconds,
            mode: 'multi',
          );
          if (!mounted) return;
          _setMultiStatus(i, '解析失败 · ${e.message}');
        } catch (e) {
          _logParseError(
            input,
            e,
            DateTime.now().difference(started).inMilliseconds,
            mode: 'multi',
          );
          if (!mounted) return;
          _setMultiStatus(i, '解析失败 · 解析失败，请检查链接后重试');
        }
      }
      if (!mounted) return;
      if (rooms.isEmpty) {
        setState(() => _captureStatus = '解析失败，请检查链接后重试');
        return;
      }
      widget.controller.setCapturedRooms(rooms);
      if (mounted) {
        final anyStream = rooms.any(_capturedHasStream);
        setState(
          () => _captureStatus = anyStream
              ? '直播间 1/${rooms.length} · 正在加载直播画面…'
              : '未获取到直播画面地址，请确认主播正在开播',
        );
      }
    } finally {
      if (mounted) setState(() => _multiParsing = false);
    }
  }

  bool _hasCapturedStream(RoomState state) {
    final bg = state.background;
    final path = bg.path ?? '';
    return state.capturedRoomId.trim().isNotEmpty ||
        (bg.kind == BackgroundKind.video &&
            (path.startsWith('http://') ||
                path.startsWith('https://') ||
                path.startsWith('blob:')));
  }

  Future<void> _toggleLivePk(PkMode mode) async {
    final state = widget.controller.state;
    final already = state.pkMode == mode;
    if (already) {
      widget.controller.setLivePk(mode);
      return;
    }
    if (!_hasCapturedStream(state)) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          key: const Key('livePkNeedCaptureDialog'),
          backgroundColor: const Color(0xFF1E1D33),
          title: const Text(
            '无法开启动态血条',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: const Text(
            '请先在“采集直播间-偷瞄爱播”处采集成功（显示直播画面）后再开启。',
            style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
          ),
          actions: [
            TextButton(
              key: const Key('livePkNeedCaptureOkButton'),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('我知道了'),
            ),
          ],
        ),
      );
      return;
    }
    // 对齐 1.1.55：开启双人/四人 PK 前弹出「选择PK图标」弹窗（红方/蓝方图标）。
    final selection = await showPkIconPicker(
      context,
      redIcon: state.regularPkRedIcon,
      blueIcon: state.regularPkBlueIcon,
    );
    if (selection == null || !mounted) return;
    widget.controller.setRegularPkIcons(
      red: selection.red,
      blue: selection.blue,
    );
    widget.controller.setLivePk(mode);
  }

  Future<void> _showQuotaExhaustedDialog(String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('parseQuotaExhaustedDialog'),
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text(
          '解析次数已用完',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          message.trim().isEmpty
              ? '今日解析次数已用完，请明天再试或开通会员获取更多次数。'
              : message,
          style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
        ),
        actions: [
          TextButton(
            key: const Key('parseQuotaExhaustedOkButton'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('我知道了'),
          ),
        ],
      ),
    );
  }

  /// 用户改了输入框内容后清掉上一次的解析错误/状态，避免旧报错残留。
  void _onCaptureInputChanged() {
    if (_captureStatus != null) {
      setState(() => _captureStatus = null);
    }
  }

  Future<String> _resolveCaptureInput() async {
    final current = widget.controller.state.captureInput.trim();
    // 网页端读取剪贴板会弹 iOS 系统「粘贴」气泡，只在用户点输入框的
    // 「粘贴」按钮时才读取；原生端保留点采集时自动读取剪贴板。
    if (kIsWeb) return current;
    // 对齐原版 1.1.55：点采集时自动读取剪贴板里的直播间分享链接并填入，
    // 优先使用剪贴板最新链接，不再要求用户手动粘贴/覆盖旧链接。
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim() ?? '';
      if (isRecognizedCaptureLinkText(text)) {
        if (text != current) {
          widget.controller.update((s) => s.copyWith(captureInput: text));
        }
        return text;
      }
    } catch (_) {
      // Clipboard unavailable/denied.
    }
    return current;
  }

  Future<void> _capture() async {
    if (_capturing) return;
    final input = await _resolveCaptureInput();
    if (!mounted) return;
    if (input.isEmpty) {
      showConsoleSnack(context, '请先粘贴直播间分享链接');
      return;
    }
    final token = context.read<SessionController>().token;
    if (token == null) return;
    final service = context.read<LiveCaptureService>();
    final started = DateTime.now();
    _logParseStart(input);
    setState(() {
      _capturing = true;
      _captureStatus = '正在采集，请稍候…';
    });
    try {
      final data = await service.parseDouyinShare(token: token, input: input);
      final elapsedMs = DateTime.now().difference(started).inMilliseconds;
      final captured = CapturedRoom.fromParseData(input, data);
      _logParseSuccess(input, captured, elapsedMs);
      if (!mounted) return;
      final quota = data['quota'] is Map
          ? (data['quota'] as Map).cast<String, dynamic>()
          : null;
      if (quota != null) {
        setState(() {
          _quota = quota;
          _quotaError = null;
          _quotaLoaded = true;
        });
      }
      widget.controller.applyCapturedRoom(captured);
      final remaining = quota != null ? '，今日剩余解析 ${quota['remaining']} 次' : '';
      final hasStream = _capturedHasStream(captured);
      if (mounted) {
        setState(
          () => _captureStatus = hasStream
              ? '采集完成$remaining'
              : '未获取到直播画面地址，请确认主播正在开播',
        );
      }
      showConsoleSnack(
        context,
        hasStream
            ? '采集完成$remaining'
            : '未获取到直播画面地址，请确认主播正在开播',
      );
    } on ApiException catch (e) {
      _logParseError(
        input,
        e,
        DateTime.now().difference(started).inMilliseconds,
      );
      if (mounted) {
        setState(() => _captureStatus = e.message);
        unawaited(_loadQuota());
        if (e.code == 'PARSE_QUOTA_EXCEEDED') {
          await _showQuotaExhaustedDialog(e.message);
        }
        // 其他错误只显示在按钮下方的内嵌状态里，不再重复弹 toast（避免遮挡表单）。
      }
    } catch (e) {
      _logParseError(
        input,
        e,
        DateTime.now().difference(started).inMilliseconds,
      );
      if (mounted) {
        setState(() => _captureStatus = '采集失败，请稍后重试');
      }
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _buildCard(context),
    );
  }

  Widget _buildCard(BuildContext context) {
    final state = widget.controller.state;
    return ConsoleCard(
      title: '1. 直播间壁纸',
      borderColor: AppColors.cyanBorder,
      children: [
        RoomWallpaperActions(controller: widget.controller),
        ConsoleSelectButton(
          key: const Key('multiParseToggle'),
          label: '多直播解析',
          selected: _multiMode,
          activeColor: const Color(0xFF2D4A8A),
          inactiveColor: const Color(0xFF141C3B),
          onTap: (_capturing || _multiParsing) ? null : _toggleMultiMode,
        ),
        const SizedBox(height: 10),
        if (_multiMode) ...[
          for (var i = 0; i < 5; i++) ...[
            ConsoleInput(
              key: Key('multiShareField_$i'),
              controller: _multiControllers[i],
              hint: '直播间 ${i + 1} 分享链接',
              keyboardType: TextInputType.url,
              onChanged: (_) {
                if (_multiStatuses[i].isNotEmpty) {
                  _setMultiStatus(i, '');
                }
              },
            ),
            if (_multiStatuses[i].isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 2),
                child: Text(
                  _multiStatuses[i],
                  key: Key('multiShareStatus_$i'),
                  style: TextStyle(
                    color: _multiStatuses[i].startsWith('已解析')
                        ? const Color(0xFF6FE39A)
                        : _multiStatuses[i].startsWith('解析失败')
                        ? const Color(0xFFFF6B81)
                        : AppColors.warning,
                    fontSize: 11,
                  ),
                ),
              ),
            const SizedBox(height: 8),
          ],
          ConsoleActionButton(
            key: const Key('multiParseSubmit'),
            label: (_capturing || _multiParsing) ? '处理中…' : '解析直播间',
            height: 45,
            onTap: (_capturing || _multiParsing) ? null : _parseMulti,
          ),
        ] else ...[
          _CaptureInput(
            controller: widget.controller,
            onInputChanged: _onCaptureInputChanged,
          ),
          const SizedBox(height: 10),
          ConsoleActionButton(
            key: const Key('captureButton'),
            label: (_capturing || _multiParsing) ? '处理中…' : '采集直播间-偷瞄爱播',
            height: 45,
            onTap: (_capturing || _multiParsing) ? null : () => _capture(),
          ),
        ],
        if (_captureStatus != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _captureStatus!,
              key: const Key('captureStatus'),
              style: const TextStyle(color: AppColors.warning, fontSize: 12),
            ),
          ),
        const SizedBox(height: 8),
        Text(
          _quotaText(),
          key: const Key('parseQuotaText'),
          style: const TextStyle(color: AppColors.warning, fontSize: 12),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _LivePkButton(
                key: const Key('livePkDoubleButton'),
                label: '双人PK模式',
                selected: state.pkMode == PkMode.liveDouble,
                onTap: () => _toggleLivePk(PkMode.liveDouble),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _LivePkButton(
                key: const Key('livePkQuadButton'),
                label: '四人PK模式',
                selected: state.pkMode == PkMode.liveQuad,
                onTap: () => _toggleLivePk(PkMode.liveQuad),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 对齐原版 1.1.55：紫粉渐变 + 粉色描边发光的 PK 模式按钮。
class _LivePkButton extends StatelessWidget {
  const _LivePkButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 43,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: selected
                ? const [Color(0xFFB84C92), Color(0xFF7A2C6A)]
                : const [Color(0xFF6A2D61), Color(0xFF431B44)],
          ),
          border: Border.all(
            color: selected
                ? const Color(0xFFFF9BC8)
                : const Color(0xFFF0569E),
            width: 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFF0569E).withValues(
                alpha: selected ? 0.55 : 0.32,
              ),
              blurRadius: selected ? 14 : 9,
              spreadRadius: 0.5,
            ),
          ],
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _CaptureInput extends StatefulWidget {
  const _CaptureInput({required this.controller, this.onInputChanged});

  final RoomController controller;
  final VoidCallback? onInputChanged;

  @override
  State<_CaptureInput> createState() => _CaptureInputState();
}

class _CaptureInputState extends State<_CaptureInput> {
  late final TextEditingController _text;
  bool _pasting = false;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: widget.controller.state.captureInput);
    widget.controller.addListener(_syncFromController);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncFromController);
    _text.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard({bool auto = false}) async {
    if (_pasting) return;
    _pasting = true;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      final text = data?.text?.trim() ?? '';
      if (text.isEmpty) {
        if (!auto) showConsoleSnack(context, '剪贴板里没有可粘贴的内容');
        return;
      }
      // 自动读取只认直播间分享链接/主播主页名片，避免把无关内容填进来。
      if (auto && !isRecognizedCaptureLinkText(text)) return;
      _text.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      widget.controller.update((s) => s.copyWith(captureInput: text));
      widget.onInputChanged?.call();
      if (!auto && mounted) showConsoleSnack(context, '已粘贴剪贴板内容');
    } catch (_) {
      if (!auto && mounted) {
        showConsoleSnack(context, '无法读取剪贴板，请长按输入框手动粘贴');
      }
    } finally {
      _pasting = false;
    }
  }

  /// 剪贴板自动读取等外部入口更新 captureInput 时同步到输入框。
  void _syncFromController() {
    final value = widget.controller.state.captureInput;
    if (value == _text.text) return;
    _text.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 自动读取剪贴板不再提供设置开关，默认开启（逻辑保留在 clipboard_auto_fill）。
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConsoleInput(
          controller: _text,
          hint: '粘贴直播间分享链接…',
          keyboardType: TextInputType.url,
          onChanged: (value) {
            widget.controller.update((s) => s.copyWith(captureInput: value));
            widget.onInputChanged?.call();
          },
          suffix: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                key: const Key('capturePasteButton'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: _pasting ? null : () => _pasteFromClipboard(),
                child: const Text(
                  '粘贴',
                  style: TextStyle(
                    color: AppColors.accentBlue,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                tooltip: '清除',
                icon: const Icon(Icons.close, color: Colors.white70, size: 18),
                onPressed: () {
                  _text.clear();
                  widget.controller.update((s) => s.copyWith(captureInput: ''));
                  widget.onInputChanged?.call();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
