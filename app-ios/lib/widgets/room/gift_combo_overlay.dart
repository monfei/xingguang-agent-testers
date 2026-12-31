import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../services/gift_controller.dart';
import 'gift_combo_button.dart';

/// 原版房间里的连击动画（zO）：位于底部栏右上方，顶部次数徽标 + 4dp 间距 +
/// 78dp 连击圆钮（倒计时数字/连击 + 虚线环）；点击/长按（280ms 触发，
/// 100ms 连发）继续连击。
class RoomComboOverlay extends StatefulWidget {
  const RoomComboOverlay({super.key, required this.controller});

  final GiftController controller;

  @override
  State<RoomComboOverlay> createState() => _RoomComboOverlayState();
}

class _RoomComboOverlayState extends State<RoomComboOverlay> {
  bool _holding = false;
  Timer? _holdTimer;

  Future<void> _sendCombo() async {
    final gc = widget.controller;
    final comboGift = gc.combo?.gift;
    if (comboGift == null) return;
    try {
      await gc.sendCombo();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'FEATURE_DISABLED') return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (e.code == 'INSUFFICIENT_DIAMONDS') {
        gc.cancelCombo();
        messenger?.showSnackBar(const SnackBar(content: Text('钻石不足，连击已结束')));
      } else {
        messenger?.showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(const SnackBar(content: Text('连击失败，请稍后重试')));
      }
    }
  }

  void _startHold() {
    _holding = true;
    _sendCombo();
    _holdTimer?.cancel();
    _holdTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || !_holding) return;
      final gc = widget.controller;
      if (gc.combo == null || gc.combo!.isExpired) {
        _stopHold();
        return;
      }
      // 原版节奏：长按期间每 100ms 追加一次连击，请求在控制器里排队合并。
      _sendCombo();
    });
  }

  void _stopHold() {
    _holding = false;
    _holdTimer?.cancel();
    _holdTimer = null;
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final combo = widget.controller.combo;
    if (combo == null) return const SizedBox.shrink();
    return SizedBox(
      key: const Key('roomComboButton'),
      width: 96,
      height: 100,
      child: GiftComboButton(
        key: const Key('giftComboButton'),
        combo: combo,
        variant: GiftComboVariant.room,
        onTap: _sendCombo,
        onLongPressStart: _startHold,
        onLongPressEnd: _stopHold,
        onLongPressCancel: _stopHold,
      ),
    );
  }
}
