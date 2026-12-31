import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../models/gift.dart';

/// 原版两套连击按钮样式：
/// - [GiftComboVariant.panel]：礼物窗内礼物格里的「长按 / 连击」+ 顶部次数角标；
/// - [GiftComboVariant.room]：有特效礼物送完后收起礼物窗，房间内显示的
///   「倒计时数字 / 连击」按钮（深色轨道 + 浅粉描边 + 30 段粉色虚线环）。
enum GiftComboVariant { panel, room }

/// 原版礼物面板 / 直播间里的连击圆形按钮。
class GiftComboButton extends StatefulWidget {
  const GiftComboButton({
    super.key,
    required this.combo,
    this.variant = GiftComboVariant.panel,
    this.onTap,
    this.onLongPressStart,
    this.onLongPressEnd,
    this.onLongPressCancel,
  });

  final GiftComboState combo;
  final GiftComboVariant variant;
  final VoidCallback? onTap;
  final VoidCallback? onLongPressStart;
  final VoidCallback? onLongPressEnd;
  final VoidCallback? onLongPressCancel;

  /// 原版测量色值 #EA3D68。
  static const Color pink = Color(0xFFEA3D68);

  /// 礼物窗链条基准方框最大边长（原版取屏宽 20%）。
  static const double maxChainSize = 96;

  /// 房间内连击按钮基准方框上限 78dp（原版 78 设计稿）。
  static const double roomChainSize = 78;

  /// 礼物窗按钮：圆钮 80%、虚线环半径 50%、描边 3/78、40 段
  /// （相位 7.1°、周期 9°）。
  static const double ringRadiusRatio = 0.5;
  static const double ringStrokeRatio = 3 / 78;
  static const double circleRatio = 0.8;
  static const double fontSizeRatio = 13.65 / 78;
  static const double badgeFontSizeRatio = 13.65 / 78;

  static const int dashCount = 40;
  static const double dashPhaseDeg = 7.1;
  static const double dashPeriodDeg = 360 / dashCount;
  static const double dashVisibleDeg = 8.75;

  /// 房间按钮（对齐原版 zO/FG）：
  /// - 实心圆直径 59/78，外圈浅粉光晕 0.855；
  /// - 深色轨道环半径 36/78、描边 6/78、黑色约 30% 透明度；
  /// - 粉色虚线弧半径 36/78、描边 3/78，从 12 点右侧 18.33° 开始顺时针
  ///   最多推进 323.33°（27 段，步长 0.21rad、每段 0.104rad），顶部留
  ///   36.67° 固定缺口；进度减少时从 12 点右侧开始沿顺时针方向熄灭，
  ///   与礼物托盘内小礼物连击圆环方向一致。
  static const double roomHaloRatio = 0.855;
  static const double roomCircleRatio = 59 / 78;
  static const double roomRingRadiusRatio = 36 / 78;
  static const double roomDashStrokeRatio = 3 / 78;
  static const double roomTrackStrokeRatio = 6 / 78;
  static const double roomArcStartRad = -1.2507963267948965;
  static const double roomArcMaxSweepRad = 5.6431853071795866;
  static const double roomDashStepRad = 0.21;
  static const double roomDashLengthRad = 0.104;

  /// 当前进度下各段虚线的起始偏移（弧度，相对弧起点）。
  /// 与托盘内圆环方向一致：保留靠近弧末端（12 点左侧）的虚线，
  /// 倒计时减少时从 12 点右侧开始沿顺时针方向熄灭。
  static List<double> roomDashStarts(double progress) {
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0) return const <double>[];
    final sweep = roomArcMaxSweepRad * p;
    final total = ((roomArcMaxSweepRad / roomDashStepRad).floor()) + 1;
    final active =
        ((sweep / roomDashStepRad).floor() + 1).clamp(0, total);
    if (active <= 0) return const <double>[];
    final startSlot = total - active;
    return <double>[
      for (var i = 0; i < active; i++) (startSlot + i) * roomDashStepRad,
    ];
  }

  @override
  State<GiftComboButton> createState() => _GiftComboButtonState();
}

class _GiftComboButtonState extends State<GiftComboButton>
    with TickerProviderStateMixin {
  /// 原版节奏：按住 280ms 触发连击并持续连发，提前松手算单击一次。
  static const Duration _holdDelay = Duration(milliseconds: 280);

  /// 原版波纹 0.6s ease-out；次数回弹 0.3s cubic-bezier(.175,.885,.32,1.275)。
  static const Duration _waveDuration = Duration(milliseconds: 600);
  static const Duration _scoreDuration = Duration(milliseconds: 300);
  static const Curve _scoreCurve = Cubic(0.175, 0.885, 0.32, 1.275);

  late final Ticker _ticker;
  late final ValueNotifier<double> _progress;
  late final ValueNotifier<int> _seconds;
  late final AnimationController _wave;
  late final AnimationController _score;
  Timer? _holdTimer;
  bool _held = false;
  bool _cancelled = false;
  Offset? _downPosition;

  double _computeProgress() {
    final total = GiftComboState.window.inMicroseconds;
    if (total <= 0) return 0;
    final remaining = widget.combo.deadline.difference(DateTime.now());
    final fraction = remaining.inMicroseconds / total;
    return fraction.clamp(0.0, 1.0);
  }

  int _computeSeconds() {
    final remainingMs =
        widget.combo.deadline.difference(DateTime.now()).inMilliseconds;
    if (remainingMs <= 0) return 0;
    return ((remainingMs + 999) ~/ 1000).clamp(0, 99);
  }

  @override
  void initState() {
    super.initState();
    _progress = ValueNotifier<double>(_computeProgress());
    _seconds = ValueNotifier<int>(_computeSeconds());
    _ticker = createTicker((_) {
      final next = _computeProgress();
      if ((next - _progress.value).abs() > 0.0005) {
        _progress.value = next;
      }
      final nextSeconds = _computeSeconds();
      if (nextSeconds != _seconds.value) {
        _seconds.value = nextSeconds;
      }
    })..start();
    _wave = AnimationController(vsync: this, duration: _waveDuration);
    _score = AnimationController(vsync: this, duration: _scoreDuration);
    _restart(playPulse: true);
  }

  @override
  void didUpdateWidget(covariant GiftComboButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed =
        oldWidget.combo.comboCount != widget.combo.comboCount ||
        oldWidget.combo.deadline != widget.combo.deadline ||
        oldWidget.combo.gift.key != widget.combo.gift.key;
    if (changed) {
      _progress.value = _computeProgress();
      _seconds.value = _computeSeconds();
      _restart(playPulse: true);
    }
  }

  void _restart({required bool playPulse}) {
    if (playPulse) {
      _wave.forward(from: 0);
      _score.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _ticker.dispose();
    _progress.dispose();
    _seconds.dispose();
    _wave.dispose();
    _score.dispose();
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent e) {
    _held = false;
    _cancelled = false;
    _downPosition = e.position;
    _holdTimer?.cancel();
    _holdTimer = Timer(_holdDelay, () {
      _held = true;
      _downPosition = null;
      widget.onLongPressStart?.call();
    });
  }

  void _onPointerMove(PointerMoveEvent e) {
    final start = _downPosition;
    if (start != null && (e.position - start).distance > 8) {
      _cancelled = true;
      _downPosition = null;
      _holdTimer?.cancel();
      _holdTimer = null;
    }
  }

  void _onPointerUp(PointerUpEvent e) {
    _holdTimer?.cancel();
    _holdTimer = null;
    _downPosition = null;
    if (_cancelled) {
      _cancelled = false;
      _held = false;
      return;
    }
    final held = _held;
    _held = false;
    if (held) {
      widget.onLongPressEnd?.call();
    } else {
      widget.onTap?.call();
    }
  }

  void _onPointerCancel(PointerCancelEvent e) {
    _holdTimer?.cancel();
    _holdTimer = null;
    _downPosition = null;
    _cancelled = false;
    final held = _held;
    _held = false;
    if (held) widget.onLongPressCancel?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isRoom = widget.variant == GiftComboVariant.room;
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = MediaQuery.sizeOf(context).width;
        final maxChain = math.min(
          isRoom ? GiftComboButton.roomChainSize : GiftComboButton.maxChainSize,
          screenWidth * 0.20,
        );
        var chain = math.min(constraints.maxWidth, constraints.maxHeight);
        if (!chain.isFinite) chain = maxChain;
        chain = math.min(chain, maxChain);
        final left = (constraints.maxWidth - chain) / 2;
        // 房间按钮：次数徽标位于圆钮上方 4dp，圆钮贴底对齐；
        // 礼物窗按钮：圆钮在礼物格内居中，次数角标压在格子上沿。
        final top = isRoom
            ? constraints.maxHeight - chain
            : (constraints.maxHeight - chain) / 2;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerUp,
          onPointerCancel: _onPointerCancel,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: left,
                top: top,
                width: chain,
                height: chain,
                child: isRoom
                    ? _buildRoomButton(context, chain)
                    : _buildPanelButton(chain),
              ),
              _buildBadge(constraints, chain, top, isRoom: isRoom),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPanelButton(double chain) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        AnimatedBuilder(
          animation: _progress,
          builder: (_, _) => CustomPaint(
            size: Size.square(chain),
            painter: _ComboRingPainter(
              progress: _progress.value,
              color: GiftComboButton.pink,
              strokeWidth: chain * GiftComboButton.ringStrokeRatio,
              radius: chain * GiftComboButton.ringRadiusRatio,
            ),
          ),
        ),
        _buildWave(chain, chain * GiftComboButton.circleRatio / 2),
        Container(
          width: chain * GiftComboButton.circleRatio,
          height: chain * GiftComboButton.circleRatio,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: GiftComboButton.pink,
          ),
          child: Text(
            '长按\n连击',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: chain * GiftComboButton.fontSizeRatio,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRoomButton(BuildContext context, double chain) {
    final radius = chain * GiftComboButton.roomRingRadiusRatio;
    final dashStroke = chain * GiftComboButton.roomDashStrokeRatio;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        AnimatedBuilder(
          animation: _progress,
          builder: (_, _) => CustomPaint(
            size: Size.square(chain),
            painter: _RoomComboRingPainter(
              progress: _progress.value,
              color: GiftComboButton.pink,
              radius: radius,
              dashStrokeWidth: dashStroke,
              trackStrokeWidth: chain * GiftComboButton.roomTrackStrokeRatio,
            ),
          ),
        ),
        _buildWave(chain, chain * GiftComboButton.roomHaloRatio / 2),
        // 浅粉色外圈（原版按钮外沿的淡粉描边/光晕）+ 实心粉圆。
        Container(
          width: chain * GiftComboButton.roomHaloRatio,
          height: chain * GiftComboButton.roomHaloRatio,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: GiftComboButton.pink.withValues(alpha: 0.26),
          ),
        ),
        Container(
          width: chain * GiftComboButton.roomCircleRatio,
          height: chain * GiftComboButton.roomCircleRatio,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: GiftComboButton.pink,
          ),
        ),
        AnimatedBuilder(
          animation: _seconds,
          builder: (_, _) => Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${_seconds.value}',
                key: const Key('roomComboCountdown'),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: chain * 23 / 78,
                  fontWeight: FontWeight.w700,
                  height: 1.05,
                ),
              ),
              Text(
                '连击',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: chain * 13.5 / 78,
                  fontWeight: FontWeight.w700,
                  height: 1.28,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWave(double chain, double baseRadius) {
    return AnimatedBuilder(
      animation: _wave,
      builder: (_, _) {
        final t = _wave.value;
        if (t <= 0 || t >= 1) return const SizedBox.shrink();
        return CustomPaint(
          size: Size.square(chain),
          painter: _ComboWavePainter(
            progress: t,
            color: GiftComboButton.pink,
            strokeWidth: chain * GiftComboButton.ringStrokeRatio,
            baseRadius: baseRadius,
          ),
        );
      },
    );
  }

  Widget _buildBadge(
    BoxConstraints constraints,
    double chain,
    double top, {
    required bool isRoom,
  }) {
    final bottom = isRoom
        ? chain + 4
        : constraints.maxHeight - (top - chain * 0.072);
    return Positioned(
      left: 0,
      right: 0,
      bottom: bottom,
      child: Center(
        child: AnimatedBuilder(
          animation: _score,
          builder: (_, child) {
            final value = _scoreCurve.transform(_score.value);
            final scale = 1.3 - 0.3 * value;
            return Transform.scale(scale: scale, child: child);
          },
          child: Container(
            key: Key(isRoom ? 'roomComboCount' : 'giftComboCount'),
            padding: EdgeInsets.symmetric(
              horizontal: chain * (isRoom ? 7 : 7.8) / 78,
              vertical: chain * (isRoom ? 1 : 1.17) / 78,
            ),
            decoration: BoxDecoration(
              color: GiftComboButton.pink,
              borderRadius:
                  BorderRadius.circular(chain * (isRoom ? 6 : 3.9) / 78),
            ),
            child: Text(
              '${widget.combo.comboCount}',
              style: TextStyle(
                color: Colors.white,
                fontSize: chain * (isRoom ? 12 : 13.65) / 78,
                fontWeight: FontWeight.w700,
                height: isRoom ? 1.2 : 1.1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComboRingPainter extends CustomPainter {
  const _ComboRingPainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
    required this.radius,
  });

  /// 剩余时间比例（1 = 满环，0 = 空环）。
  final double progress;
  final Color color;
  final double strokeWidth;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0) return;
    const total = GiftComboButton.dashCount;
    final active = (p * total).floor().clamp(0, total);
    if (active <= 0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    // 圆头端点会额外延伸 stroke/2，换算成角度后从弧长中扣除，
    // 使可见虚线段长度与原版一致。
    final capDeg =
        math.asin((strokeWidth / 2 / radius).clamp(0.0, 1.0)) *
            180 /
            math.pi;
    final sweepDeg = math.max(
      1.0,
      GiftComboButton.dashVisibleDeg - capDeg * 2,
    );
    final sweepRad = sweepDeg * math.pi / 180;

    final startSlot = active >= total ? 0 : total - 1 - active;
    final endSlot = active >= total ? total - 1 : total - 2;
    for (var k = startSlot; k <= endSlot; k++) {
      final slotStart =
          GiftComboButton.dashPhaseDeg + k * GiftComboButton.dashPeriodDeg;
      final centerDeg = slotStart + GiftComboButton.dashVisibleDeg / 2;
      final startRad = (centerDeg - sweepDeg / 2 - 90) * math.pi / 180;
      canvas.drawArc(rect, startRad, sweepRad, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ComboRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.radius != radius;
}

/// 房间连击按钮外圈（对齐原版 Yt）：整圈深色轨道 + 从 12 点右侧 18.33°
/// 开始顺时针推进的粉色虚线弧（最多 323.33° / 27 段），顶部留固定缺口；
/// 倒计时减少时与礼物托盘圆环同向，沿顺时针方向熄灭。
class _RoomComboRingPainter extends CustomPainter {
  const _RoomComboRingPainter({
    required this.progress,
    required this.color,
    required this.radius,
    required this.dashStrokeWidth,
    required this.trackStrokeWidth,
  });

  final double progress;
  final Color color;
  final double radius;
  final double dashStrokeWidth;
  final double trackStrokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);
    // 深色底环轨道（原版黑色约 30% 透明度、描边 6）。
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0x4D000000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = trackStrokeWidth,
    );
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0) return;
    final starts = GiftComboButton.roomDashStarts(p);
    if (starts.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = dashStrokeWidth
      ..strokeCap = StrokeCap.round;
    for (final offset in starts) {
      final length = math.min(
        GiftComboButton.roomDashLengthRad,
        GiftComboButton.roomArcMaxSweepRad - offset,
      );
      if (length <= 0.0001) continue;
      canvas.drawArc(
        rect,
        GiftComboButton.roomArcStartRad + offset,
        length,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RoomComboRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.radius != radius ||
      oldDelegate.dashStrokeWidth != dashStrokeWidth ||
      oldDelegate.trackStrokeWidth != trackStrokeWidth;
}

class _ComboWavePainter extends CustomPainter {
  const _ComboWavePainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
    required this.baseRadius,
  });

  final double progress;
  final Color color;
  final double strokeWidth;
  final double baseRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.clamp(0.0, 1.0);
    if (t <= 0 || t >= 1) return;
    // 原版 .chain:before inset:10%（80% 圆）ease-out 0.6s，
    // scale(1 → 1.8) 同时 opacity(1 → 0)，边框随 transform 一起放大。
    final eased = Curves.easeOut.transform(t);
    final scale = 1 + 0.8 * eased;
    final paint = Paint()
      ..color = color.withValues(alpha: (1 - eased).clamp(0.0, 1.0))
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * scale;
    final center = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(
      center,
      (baseRadius - strokeWidth / 2) * scale,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _ComboWavePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.baseRadius != baseRadius;
}
