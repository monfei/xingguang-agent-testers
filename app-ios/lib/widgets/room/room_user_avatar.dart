import 'package:flutter/material.dart';

import 'avatar_view.dart';

/// 直播间用户圆形头像：底部紫色弧形等级徽标 + 浅色细描边。
/// 用于左下角「说点什么」头像、贡献榜/观众席/控制台榜一头像，保证样式一致。
class RoomUserAvatar extends StatelessWidget {
  const RoomUserAvatar({
    super.key,
    required this.avatarPath,
    required this.level,
    this.size = 34,
    this.showLevel = true,
  });

  final String? avatarPath;
  final int level;
  final double size;
  final bool showLevel;

  @override
  Widget build(BuildContext context) {
    final shownLevel = level > 0 ? level : 1;
    final waveHeight = 15.5 * size / 34;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ClipOval(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AvatarView(
                    path: avatarPath,
                    fallbackAsset: 'assets/room/mysterious_person.png',
                    size: size,
                  ),
                  if (showLevel)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: waveHeight,
                      child: CustomPaint(
                        painter: _RoomAvatarLevelWavePainter(
                          shownLevel,
                          scale: size / 34,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFFE9E6FA),
                    width: 1.4 * size / 34,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 头像底部紫色弧形条 + 白色斜体等级数字。
class _RoomAvatarLevelWavePainter extends CustomPainter {
  const _RoomAvatarLevelWavePainter(this.level, {this.scale = 1});

  final int level;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.37)
      ..quadraticBezierTo(w * 0.5, -h * 0.38, w, h * 0.37)
      ..lineTo(w, h)
      ..close();
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFFC4B9F7),
          Color(0xFF9385DC),
          Color(0xFF8A7BDA),
        ],
        stops: [0.0, 0.38, 1.0],
      ).createShader(rect);
    canvas.drawPath(path, paint);
    final rim = Path()
      ..moveTo(0, h * 0.37)
      ..quadraticBezierTo(w * 0.5, -h * 0.38, w, h * 0.37);
    canvas.drawPath(
      rim,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8 * scale
        ..color = Colors.white.withValues(alpha: 0.35),
    );

    final tp = TextPainter(
      text: TextSpan(
        text: '$level',
        style: TextStyle(
          color: Colors.white,
          fontSize: 13.3 * scale,
          fontWeight: FontWeight.w800,
          fontStyle: FontStyle.italic,
          height: 1.0,
          shadows: const [
            Shadow(
              color: Color(0x33000000),
              offset: Offset(0, 0.6),
              blurRadius: 1.2,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: w);
    tp.paint(
      canvas,
      Offset((w - tp.width) / 2, (h - tp.height) / 2 - 0.6 * scale),
    );
  }

  @override
  bool shouldRepaint(covariant _RoomAvatarLevelWavePainter oldDelegate) =>
      oldDelegate.level != level || oldDelegate.scale != scale;
}
