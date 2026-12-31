import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../models/enums.dart';
import '../../models/gift.dart';
import 'room_user_avatar.dart';
import 'room_input_panel.dart';

/// Bottom "说点什么…" + action bar, aligned with the original room UI:
/// 左侧头像（输入胶囊外）+ 头像下方等级徽标，中间输入胶囊（bg
/// rgb(36,39,55)@0.286, radius 24，右侧笑脸），右侧 35px 操作图标。
class BottomBar extends StatelessWidget {
  const BottomBar({
    super.key,
    required this.aiEntryMode,
    this.avatarPath,
    this.level = 0,
    this.showInputAvatar = true,
    this.hideAvatarLevel = false,
    this.heartComboDeadline,
    this.onAvatarTap,
    this.onAiTap,
    this.onHeartTap,
    this.onGiftTap,
    this.onInputTap,
    this.onSendMessage,
    this.onSmileyTap,
    this.onConsoleTap,
  });

  final AiEntryMode aiEntryMode;
  final String? avatarPath;

  /// 当前用户等级（显示在左下角头像底部的紫色弧形等级徽标里）。
  final int level;

  /// 是否显示输入框左侧头像（控制台「我」/「我的信息 → 显示头像」开关，默认关）；
  /// 关闭时隐藏头像，输入胶囊左移占满（对齐抖音/原版 1.1.55 的「我」开关默认关闭）。
  final bool showInputAvatar;

  /// 控制台「11. 显示控制 → 头像隐藏」：只隐藏左下角头像上的等级徽标，头像本身保留。
  final bool hideAvatarLevel;

  /// 送小心心后的连击倒计时（在底部爱心按钮外圈显示红色进度环）。
  final DateTime? heartComboDeadline;
  final VoidCallback? onAvatarTap;
  final VoidCallback? onAiTap;
  final VoidCallback? onHeartTap;
  final VoidCallback? onGiftTap;
  final VoidCallback? onInputTap;
  final ValueChanged<String>? onSendMessage;
  final VoidCallback? onSmileyTap;
  final VoidCallback? onConsoleTap;

  @override
  Widget build(BuildContext context) {
    final isAi = aiEntryMode == AiEntryMode.ai;
    return Row(
      children: [
        if (showInputAvatar) ...[
          _AvatarLevelButton(
            avatarPath: avatarPath,
            level: level,
            showLevel: !hideAvatarLevel,
            onTap: onAvatarTap,
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: _ChatInputPill(
            isAi: isAi,
            onAiTap: onAiTap,
            onSmileyTap: onSmileyTap,
            onInputTap: onInputTap,
            onSendMessage: onSendMessage,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 2),
          child: _HeartComboIcon(
            key: const Key('heartSendButton'),
            deadline: heartComboDeadline,
            onTap: onHeartTap,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 2),
          child: _GiftActionImage(
            key: const Key('giftEntryButton'),
            onTap: onGiftTap,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 2),
          child: _ActionImage(
            key: const Key('consoleButton'),
            asset: 'assets/room/qa04.png',
            fallbackIcon: Icons.share,
            semanticLabel: '控制台',
            onTap: onConsoleTap,
          ),
        ),
      ],
    );
  }
}

/// 原版礼物按钮：`gift_heart_70.webp` 以 60.79×60.79 绘制后用 35 圆形裁剪，
/// 让粉色礼物盒填满圆形按钮（直接按 35 缩小整张图会导致礼物显得很小）。
class _GiftActionImage extends StatelessWidget {
  const _GiftActionImage({super.key, this.onTap});

  static const double size = 40;
  static const double innerSize = 69.47368421052632;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget child = ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: OverflowBox(
          maxWidth: innerSize,
          maxHeight: innerSize,
          child: Image.asset(
            'assets/room/gift_heart_70.webp',
            width: innerSize,
            height: innerSize,
            fit: BoxFit.fill,
            errorBuilder: (_, _, _) => Image.asset(
              'assets/room/qa2.png',
              width: size,
              height: size,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Icon(
                Icons.card_giftcard,
                color: Colors.white,
                size: 30,
              ),
            ),
          ),
        ),
      ),
    );
    if (onTap == null) return child;
    // 视觉 40dp 不变，外扩 4dp 让点按区域达到 48dp，并给图标加无障碍名称。
    return Semantics(
      button: true,
      label: '礼物',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(4), child: child),
      ),
    );
  }
}

/// 左下角头像（在输入框外侧）+ 头像底部紫色弧形等级徽标（原版「39」样式）。
class _AvatarLevelButton extends StatelessWidget {
  const _AvatarLevelButton({
    required this.avatarPath,
    required this.level,
    this.showLevel = true,
    this.onTap,
  });

  static const double size = 34;

  final String? avatarPath;
  final int level;
  final bool showLevel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key('inputAvatarButton'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: RoomUserAvatar(
        avatarPath: avatarPath,
        level: level,
        size: size,
        showLevel: showLevel,
      ),
    );
  }
}

/// 底部「说点什么…」输入胶囊：可直接输入文字，发送后显示在发言内容（弹幕聊天流）里。
class _ChatInputPill extends StatelessWidget {
  const _ChatInputPill({
    required this.isAi,
    this.onAiTap,
    this.onSmileyTap,
    this.onInputTap,
    this.onSendMessage,
  });

  final bool isAi;
  final VoidCallback? onAiTap;
  final VoidCallback? onSmileyTap;
  final VoidCallback? onInputTap;
  final ValueChanged<String>? onSendMessage;

  void _openPanel(BuildContext context) {
    showRoomInputPanel(context, onSend: (text) => onSendMessage?.call(text));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('chatInput'),
      constraints: const BoxConstraints(minHeight: 35),
      padding: const EdgeInsets.only(
        left: 14,
        right: 10,
        top: 3.5,
        bottom: 3.5,
      ),
      decoration: BoxDecoration(
        color: const Color.fromRGBO(36, 39, 55, 0.286),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          // 点击胶囊主体：原版不在此处直接编辑，而是弹出白色输入面板贴到输入法上方。
          Expanded(
            child: GestureDetector(
              key: const Key('chatInputTapArea'),
              behavior: HitTestBehavior.opaque,
              onTap: onInputTap ?? () => _openPanel(context),
              child: const SizedBox(
                height: 28,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '说点什么…',
                    style: TextStyle(
                      color: Color.fromRGBO(255, 255, 255, 0.55),
                      fontSize: 14,
                      height: 1.0,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            key: const Key('aiOrSmileyButton'),
            onTap: isAi ? onAiTap : onSmileyTap,
            behavior: HitTestBehavior.opaque,
            child: isAi
                ? const Icon(
                    Icons.smart_toy_outlined,
                    key: Key('aiOrSmileyIcon'),
                    color: Colors.white70,
                    size: 28,
                  )
                : Image.asset(
                    'assets/room/smiley.png',
                    key: const Key('aiOrSmileyIcon'),
                    height: 28,
                    width: 28,
                    // 原版用白色 srcIn 半透明着色，表情图标比输入框略亮。
                    color: const Color.fromRGBO(255, 255, 255, 0.55),
                    colorBlendMode: BlendMode.srcIn,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.emoji_emotions_outlined,
                      color: Colors.white54,
                      size: 22,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// 底部爱心按钮（qa03）：送小心心后外圈出现红色倒计时进度环（抖音样式）。
class _HeartComboIcon extends StatefulWidget {
  const _HeartComboIcon({super.key, this.deadline, this.onTap});

  static const double size = 40;

  final DateTime? deadline;
  final VoidCallback? onTap;

  @override
  State<_HeartComboIcon> createState() => _HeartComboIconState();
}

class _HeartComboIconState extends State<_HeartComboIcon>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) {
    if (mounted) setState(() {});
  });

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant _HeartComboIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.deadline == null) != (widget.deadline == null)) {
      _syncTicker();
    }
  }

  void _syncTicker() {
    if (widget.deadline != null) {
      if (!_ticker.isActive) _ticker.start();
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const size = _HeartComboIcon.size;
    final deadline = widget.deadline;
    double? fraction;
    if (deadline != null) {
      final remaining = deadline.difference(DateTime.now()).inMilliseconds;
      final total = GiftComboState.window.inMilliseconds;
      fraction = total <= 0 ? null : (remaining / total).clamp(0.0, 1.0);
      if (fraction != null && fraction <= 0) fraction = null;
    }
    final child = SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Image.asset(
            'assets/room/qa03.png',
            width: size,
            height: size,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) =>
                const Icon(Icons.favorite, color: Colors.white, size: 30),
          ),
          if (fraction != null)
            Positioned(
              left: -4.5,
              top: -4.5,
              child: IgnorePointer(
                child: CustomPaint(
                  key: const Key('heartComboRing'),
                  size: const Size(size + 9, size + 9),
                  painter: _HeartRingPainter(fraction),
                ),
              ),
            ),
        ],
      ),
    );
    if (widget.onTap == null) return child;
    return Semantics(
      button: true,
      label: '点赞送小心心',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(padding: const EdgeInsets.all(4), child: child),
      ),
    );
  }
}

class _HeartRingPainter extends CustomPainter {
  _HeartRingPainter(this.fraction);

  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 1.5;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFFF3B5C);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * fraction,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _HeartRingPainter oldDelegate) =>
      oldDelegate.fraction != fraction;
}

class _ActionImage extends StatelessWidget {
  const _ActionImage({
    super.key,
    required this.asset,
    required this.fallbackIcon,
    this.semanticLabel,
    this.onTap,
  });

  static const double iconSize = 40;

  final String asset;
  final IconData fallbackIcon;
  final String? semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget child = Image.asset(
      asset,
      width: iconSize,
      height: iconSize,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) =>
          Icon(fallbackIcon, color: Colors.white, size: 30),
    );
    if (onTap == null) return child;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(4), child: child),
      ),
    );
  }
}
