import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/app_config.dart';

/// Circular avatar that accepts either a bundled asset path, an absolute
/// file path from the gallery, or null (falls back to [fallbackAsset]).
class AvatarView extends StatelessWidget {
  const AvatarView({
    super.key,
    required this.path,
    required this.fallbackAsset,
    this.size = 44,
    this.border,
    this.borderRadius,
    this.dottedBorder = false,
  });

  final String? path;
  final String fallbackAsset;
  final double size;
  final BoxBorder? border;

  /// 为空时显示圆形；设置后显示对应圆角方形（原版控制台成员头像）。
  final double? borderRadius;

  /// 圆角方形头像外圈的半透明虚线雾状边框（对齐原版 1.1.55 控制台头像）。
  final bool dottedBorder;

  /// 解析头像地址：assets 内置图、网络 URL、本机文件、服务端相对路径（/api/...）。
  /// 注意 Android 本机文件的绝对路径同样以 `/` 开头（如 /data/user/...），
  /// 必须优先判断本机文件是否存在，否则会被误当成服务端相对路径。
  @visibleForTesting
  static ImageProvider? resolveProvider(
    String? path, {
    bool? web,
    bool Function(String path)? fileExists,
  }) {
    final p = path;
    if (p == null || p.isEmpty) return null;
    if (p.startsWith('assets/')) return AssetImage(p);
    if (p.startsWith('data:image/')) {
      final comma = p.indexOf(',');
      if (comma > 0) {
        try {
          return MemoryImage(base64Decode(p.substring(comma + 1)));
        } catch (_) {
          return null;
        }
      }
      return null;
    }
    // 采集抖音直播时主播/观众头像是网络 URL（原版 anchor_avatar/viewer_avatars）。
    if (p.startsWith('http://') || p.startsWith('https://')) {
      return NetworkImage(p);
    }
    final isWeb = web ?? kIsWeb;
    if (isWeb) {
      if (p.startsWith('blob:')) return NetworkImage(p);
      if (p.startsWith('/')) return NetworkImage('${AppConfig.apiBaseUrl}$p');
      return null;
    }
    final exists = fileExists ?? ((value) => File(value).existsSync());
    if (exists(p)) return FileImage(File(p));
    if (p.startsWith('/')) return NetworkImage('${AppConfig.apiBaseUrl}$p');
    return null;
  }

  ImageProvider? _resolveProvider() => resolveProvider(path);

  @override
  Widget build(BuildContext context) {
    final provider = _resolveProvider();
    final fallback = Image.asset(
      fallbackAsset,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => Container(
        width: size,
        height: size,
        color: const Color(0xFF3A3A55),
        child: Icon(Icons.person, size: size * 0.6, color: Colors.white70),
      ),
    );
    final child = provider == null
        ? fallback
        : Image(
            image: provider,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          );
    if (dottedBorder) {
      const rimWidth = 3.0;
      final radius = borderRadius ?? size / 2;
      return SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: borderRadius == null
                  ? ClipOval(child: child)
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(borderRadius!),
                      child: child,
                    ),
            ),
            IgnorePointer(
              child: CustomPaint(
                painter: AvatarRingPainter(
                  radius: radius,
                  rimWidth: rimWidth,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: borderRadius == null
          ? BoxDecoration(shape: BoxShape.circle, border: border)
          : BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius!),
              border: border,
            ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}


/// 圆角方形外圈的半透明柔和描边（对齐原版 1.1.55：是透明的圆角线，
/// 不是圆点/虚线）。
class AvatarRingPainter extends CustomPainter {
  const AvatarRingPainter({
    required this.radius,
    this.rimWidth = 3,
  });

  final double radius;
  final double rimWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = rimWidth / 2;
    final rect = (Offset.zero & size).deflate(inset);
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular((radius - inset).clamp(0.0, radius)),
    );
    final path = Path()..addRRect(rrect);
    // 外层淡雾光晕 + 内层半透明实线，形成原版那种虚的透明圆角边框。
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0x1FFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = rimWidth + 1.6
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.1),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0x4DFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = rimWidth.clamp(1.6, 2.4)
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant AvatarRingPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.rimWidth != rimWidth;
}


/// 给任意头像/圆形组件外套一圈原版同款半透明圆角描边。
class TranslucentAvatarRing extends StatelessWidget {
  const TranslucentAvatarRing({
    super.key,
    required this.child,
    required this.radius,
    this.rimWidth = 3,
  });

  final Widget child;
  final double radius;
  final double rimWidth;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: AvatarRingPainter(radius: radius, rimWidth: rimWidth),
            ),
          ),
        ),
      ],
    );
  }
}
