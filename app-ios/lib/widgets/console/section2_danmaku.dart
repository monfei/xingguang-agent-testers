import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/app_config.dart';
import '../../core/theme.dart';
import '../../models/enums.dart';
import '../../services/live_capture_service.dart';
import '../../services/realtime_danmaku_service.dart';
import '../../state/room_controller.dart';
import '../../state/session_controller.dart';
import 'console_widgets.dart';

class Section2Danmaku extends StatefulWidget {
  const Section2Danmaku({super.key, required this.controller});

  final RoomController controller;

  @override
  State<Section2Danmaku> createState() => _Section2DanmakuState();
}

class _Section2DanmakuState extends State<Section2Danmaku> {
  bool _working = false;

  Future<void> _startRealtime() async {
    if (_working) return;
    final state = widget.controller.state;
    final realtime = context.read<RealtimeDanmakuService>();
    if (state.danmakuMode == DanmakuMode.realtime) return;
    if (state.pkMode == PkMode.liveQuad) {
      showConsoleSnack(context, '四人 PK 需使用系统弹幕');
      return;
    }
    if (state.capturedRoomId.isEmpty) {
      showConsoleSnack(context, '请先在菜单 1 完成直播间采集');
      return;
    }
    final token = context.read<SessionController>().token;
    if (token == null) return;
    final service = context.read<LiveCaptureService>();
    setState(() => _working = true);
    try {
      final data = await service.startDanmaku(
          token: token, roomId: state.capturedRoomId);
      final wsUrl = data['wsUrl'] as String? ?? '';
      if (wsUrl.isEmpty) {
        throw const ApiException('BAD_RESPONSE', '服务端未返回弹幕连接地址');
      }
      await realtime.connect(baseUrl: AppConfig.apiBaseUrl, wsUrl: wsUrl);
      if (!mounted) return;
      widget.controller.update((s) => s.copyWith(danmakuMode: DanmakuMode.realtime));
      showConsoleSnack(context, '实时弹幕已开启');
    } on ApiException catch (e) {
      if (mounted) showConsoleSnack(context, e.message);
    } catch (_) {
      if (mounted) showConsoleSnack(context, '实时弹幕开启失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _switchToSystem() async {
    final realtime = context.read<RealtimeDanmakuService>();
    final token = context.read<SessionController>().token;
    final captureService = context.read<LiveCaptureService>();
    final roomId = widget.controller.state.capturedRoomId;
    await realtime.disconnect();
    if (token != null && roomId.isNotEmpty) {
      try {
        await captureService.stopDanmaku(token: token, roomId: roomId);
      } catch (_) {
        // 停止服务端会话失败不阻塞切换系统弹幕。
      }
    }
    if (!mounted) return;
    widget.controller.update((s) => s.copyWith(danmakuMode: DanmakuMode.system));
    showConsoleSnack(context, '已切换为系统弹幕');
  }

  @override
  Widget build(BuildContext context) {
    final realtime = context.watch<RealtimeDanmakuService>();
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _buildCard(context, realtime),
    );
  }

  Widget _buildCard(BuildContext context, RealtimeDanmakuService realtime) {
    final state = widget.controller.state;
    final isRealtime = state.danmakuMode == DanmakuMode.realtime;
    final hasLink = state.captureInput.trim().isNotEmpty;
    final String status;
    if (isRealtime) {
      status = '状态：${realtime.statusMessage}';
    } else if (state.capturedRoomId.isNotEmpty) {
      status = '状态：已采集直播间，可开启实时弹幕';
    } else if (hasLink) {
      status = '状态：请点击菜单 1「采集直播间-偷瞄爱播」';
    } else {
      status = '状态：请粘贴直播间分享链接';
    }
    return ConsoleCard(
      title: '2. 实时获取弹幕',
      borderColor: AppColors.pinkBorder,
      children: [
        Row(
          children: [
            Expanded(
              child: ConsoleSelectButton(
                label: _working ? '处理中...' : '实时弹幕',
                selected: isRealtime,
                activeColor: AppColors.accentBlue,
                onTap: isRealtime || _working ? null : _startRealtime,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ConsoleSelectButton(
                label: '系统弹幕',
                selected: !isRealtime,
                activeColor: const Color(0xFFE23D6E),
                onTap: isRealtime ? _switchToSystem : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(
              realtime.isConnected && isRealtime
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 12,
              color: const Color(0xFFB9BED8),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                status,
                style: const TextStyle(color: Color(0xFFB9BED8), fontSize: 12),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
