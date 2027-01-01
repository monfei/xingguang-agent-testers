import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/level_icon_version.dart';
import '../services/remote_icon_cache.dart';

/// Remote gift icon: loaded from the API host `/img/gifticon/<dir>/<file>`
/// with disk cache (原版 v1.1.60 不内置礼物图标).
class GiftIcon extends StatefulWidget {
  const GiftIcon({
    super.key,
    required this.iconKey,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.fallbackIconSize,
    this.fallbackColor = Colors.white38,
  });

  /// `directory/imageFile`, e.g. `tuijian/一束花开.png`.
  final String iconKey;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double? fallbackIconSize;
  final Color fallbackColor;

  @override
  State<GiftIcon> createState() => _GiftIconState();
}

class _GiftIconState extends State<GiftIcon> {
  Future<File?>? _future;
  String _loadedKey = '';

  Future<File?> _load() {
    final key = widget.iconKey;
    if (_loadedKey != key || _future == null) {
      _loadedKey = key;
      final slash = key.indexOf('/');
      if (slash <= 0) {
        _future = Future<File?>.value(null);
      } else {
        _future = RemoteIconCache.giftIconFile(
          key.substring(0, slash),
          key.substring(slash + 1),
        );
      }
    }
    return _future!;
  }

  Widget _fallback() => SizedBox(
    width: widget.width,
    height: widget.height,
    child: FittedBox(
      child: Icon(
        Icons.card_giftcard,
        color: widget.fallbackColor,
        size: widget.fallbackIconSize ?? 24,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Browsers have their own HTTP cache and no local disk cache directory.
    if (kIsWeb) {
      final key = widget.iconKey;
      final slash = key.indexOf('/');
      if (slash <= 0) return _fallback();
      return Image.network(
        RemoteIconCache.giftUrl(
          key.substring(0, slash),
          key.substring(slash + 1),
        ),
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        gaplessPlayback: true,
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : _fallback(),
        errorBuilder: (_, _, _) => _fallback(),
      );
    }
    return FutureBuilder<File?>(
      future: _load(),
      builder: (context, snapshot) {
        final file = snapshot.data;
        if (file != null) {
          return Image.file(
            file,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            errorBuilder: (_, _, _) => _fallback(),
          );
        }
        // 加载中先显示占位礼物图标（原来返回空白 SizedBox，首开礼物面板整格像没图标）。
        return _fallback();
      },
    );
  }
}

/// 荣誉等级徽章：优先使用抖音网页版真实图标资源
/// `assets/danmaku/level/level_<1..75>.png`（96x48），缺失时回退本地绘制。
///
/// 原版 CDN（`level_config.json` 的 `level_icon_base_url`）已经 403 失效，
/// 以前加载失败只留一个透明占位，导致弹幕前面没有等级且出现空白间距；
/// 现在直接用本地绘制，离线也能稳定显示。
class LevelBadge extends StatefulWidget {
  const LevelBadge({super.key, required this.level, this.height = 15});

  final int level;
  final double height;

  @override
  State<LevelBadge> createState() => _LevelBadgeState();
}

class _LevelBadgeState extends State<LevelBadge> {
  Future<File?>? _future;
  String _loadedPath = '';

  Future<File?> _load(String path) {
    if (_loadedPath != path || _future == null) {
      _loadedPath = path;
      _future = RemoteIconCache.levelIconFile(path);
    }
    return _future!;
  }

  Widget _local(int value, double width, double height) => SizedBox(
    width: width,
    height: height,
    child: Image.asset(
      'assets/danmaku/level/level_$value.png',
      width: width,
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => CustomPaint(painter: _LevelBadgePainter(value)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final value = widget.level.clamp(1, 75).toInt();
    // 等级图标版本（原版 v1~v10）：v1 用本地内置图标（抖音网页版真实图标）；
    // v2~v10 按原版 1.1.55 的 /img/levelicon/... 路径从服务器拉取真实图标
    // （含 35 级以上动态 webp），磁盘缓存；加载中/失败时回退本地图标。
    return ValueListenableBuilder<String>(
      valueListenable: LevelIconVersion.notifier,
      builder: (context, version, _) {
        final width = widget.height * LevelIconVersion.widthRatio(version, value);
        final path = LevelIconVersion.remotePath(version, value);
        if (path == null) return _local(value, width, widget.height);
        final url = RemoteIconCache.levelIconUrl(path);
        if (kIsWeb) {
          return SizedBox(
            width: width,
            height: widget.height,
            child: Image.network(
              url,
              width: width,
              height: widget.height,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => _local(value, width, widget.height),
            ),
          );
        }
        return FutureBuilder<File?>(
          future: _load(path),
          builder: (context, snapshot) {
            final file = snapshot.data;
            if (file != null) {
              return SizedBox(
                width: width,
                height: widget.height,
                child: Image.file(
                  file,
                  width: width,
                  height: widget.height,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) =>
                      _local(value, width, widget.height),
                ),
              );
            }
            return _local(value, width, widget.height);
          },
        );
      },
    );
  }
}

class _LevelBadgePainter extends CustomPainter {
  _LevelBadgePainter(this.level);

  final int level;

  List<Color> _colors() {
    // 抖音荣誉等级胶囊：低等级偏蓝，中等级紫蓝，高等级橙红/金。
    if (level <= 60) {
      return const [Color(0xFF7568FF), Color(0xFF4A78FF)];
    }
    return const [Color(0xFFFFA04A), Color(0xFFF2557A)];
  }

  Path _hexagon(Offset center, double radius) {
    final path = Path();
    for (var i = 0; i < 6; i++) {
      final angle = -math.pi / 2 + i * math.pi / 3;
      final p = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius,
      );
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(h * 0.46));
    final colors = _colors();

    // 胶囊按钮底色。
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: colors,
        ).createShader(rect),
    );

    // 顶部高光。
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, h * 0.48),
      Paint()..color = Colors.white.withValues(alpha: 0.16),
    );
    canvas.restore();

    // 外圈亮边 + 内圈细边，做出按钮质感。
    canvas.drawRRect(
      rrect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, h * 0.055)
        ..color = const Color(0xFFFFE6F2).withValues(alpha: 0.88),
    );
    canvas.drawRRect(
      rrect.deflate(h * 0.12),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.6, h * 0.025)
        ..color = Colors.white.withValues(alpha: 0.28),
    );

    // 左侧宝石徽记：圆形底托 + 六边形宝石，左右留出胶囊内边距。
    final center = Offset(h * 0.42, h * 0.5);
    final ringRadius = h * 0.30;
    canvas.drawCircle(
      center,
      ringRadius,
      Paint()..color = Colors.white.withValues(alpha: 0.20),
    );
    canvas.drawCircle(
      center,
      ringRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, h * 0.045)
        ..color = Colors.white.withValues(alpha: 0.72),
    );
    final hex = _hexagon(center, h * 0.21);
    canvas.drawPath(
      hex,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFD9E2), Color(0xFFFF9B7C)],
        ).createShader(Rect.fromCircle(center: center, radius: h * 0.22)),
    );
    canvas.drawPath(
      hex,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.7, h * 0.035)
        ..color = Colors.white.withValues(alpha: 0.9),
    );
    canvas.drawPath(
      _hexagon(center, h * 0.085),
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(covariant _LevelBadgePainter oldDelegate) =>
      oldDelegate.level != level;
}

/// 璀璨段位徽章：优先使用抖音网页版真实图标 `assets/danmaku/rank_badge.png`
/// （66x48），缺失时回退本地绘制（部分用户未开通时不显示）。
class RankBadge extends StatelessWidget {
  const RankBadge({super.key, this.height = 15, this.tier = 3});

  final double height;

  /// 抖音段位勋章 1-5：黄金 / 铂金 / 钻石 / 星耀 / 王者
  /// （素材来自抖音 App「段位权益」页截取的 5 张段位勋章，透明 PNG）。
  final int tier;

  static const int tierCount = 5;

  /// 各段位勋章素材与宽高比（按抖音原图比例）。
  static const List<String> tierAssets = [
    'assets/danmaku/tier_gold.png',
    'assets/danmaku/tier_platinum.png',
    'assets/danmaku/tier_diamond.png',
    'assets/danmaku/tier_star.png',
    'assets/danmaku/tier_king.png',
  ];
  static const List<double> tierAspect = [1.5, 1.5, 1.552, 1.594, 2.01];

  @override
  Widget build(BuildContext context) {
    final t = tier.clamp(1, tierCount);
    final width = height * tierAspect[t - 1];
    return SizedBox(
      width: width,
      height: height,
      child: Image.asset(
        tierAssets[t - 1],
        width: width,
        height: height,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => CustomPaint(painter: _RankBadgePainter()),
      ),
    );
  }
}

class _RankBadgePainter extends CustomPainter {
  Path _eightPointStar(Offset center, double longR, double shortR) {
    final path = Path();
    const points = 8;
    for (var i = 0; i < points; i++) {
      final outerAngle = -math.pi / 2 + i * 2 * math.pi / points;
      final outerRadius = i.isEven ? longR : shortR;
      final op = Offset(
        center.dx + math.cos(outerAngle) * outerRadius,
        center.dy + math.sin(outerAngle) * outerRadius,
      );
      if (i == 0) {
        path.moveTo(op.dx, op.dy);
      } else {
        path.lineTo(op.dx, op.dy);
      }
      final innerAngle = outerAngle + math.pi / points;
      final innerRadius = longR * 0.30;
      final ip = Offset(
        center.dx + math.cos(innerAngle) * innerRadius,
        center.dy + math.sin(innerAngle) * innerRadius,
      );
      path.lineTo(ip.dx, ip.dy);
    }
    path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(h * 0.46));

    // 深紫底。
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4A238F), Color(0xFF26115C)],
        ).createShader(rect),
    );

    // 顶部微弱高光。
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, h * 0.45),
      Paint()..color = Colors.white.withValues(alpha: 0.10),
    );
    canvas.restore();

    // 金色外框（带粉金渐变）+ 内细框。
    final borderRect = rect.deflate(math.max(0.8, h * 0.06));
    final borderRrect = RRect.fromRectAndRadius(
      borderRect,
      Radius.circular(h * 0.40),
    );
    canvas.drawRRect(
      borderRrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, h * 0.075)
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFE7B0), Color(0xFFF6B5C9), Color(0xFFFFD98A)],
        ).createShader(borderRect),
    );
    canvas.drawRRect(
      borderRrect.deflate(h * 0.10),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.5, h * 0.02)
        ..color = Colors.white.withValues(alpha: 0.18),
    );

    // 中央银蓝八芒星。
    final center = Offset(size.width / 2, h * 0.5);
    final star = _eightPointStar(center, h * 0.37, h * 0.22);
    canvas.drawPath(
      star,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFFFFF), Color(0xFFBFD9FF), Color(0xFF7E96FF)],
        ).createShader(Rect.fromCircle(center: center, radius: h * 0.38)),
    );
    canvas.drawPath(
      star,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.6, h * 0.035)
        ..color = const Color(0xFFFFE8B8),
    );
    // 星心亮点。
    canvas.drawCircle(
      center,
      h * 0.075,
      Paint()..color = Colors.white.withValues(alpha: 0.95),
    );
  }

  @override
  bool shouldRepaint(covariant _RankBadgePainter oldDelegate) => false;
}

/// 等级图标：原版从 CDN 加载，CDN 失效后统一改为本地绘制的 [LevelBadge]。
/// 保留原有构造参数以兼容调用方（iconIds/baseUrl 不再使用）。
class LevelIcon extends StatelessWidget {
  const LevelIcon({
    super.key,
    required this.level,
    this.iconIds,
    this.baseUrl,
    this.height,
    this.fallback,
  });

  final int level;
  final List<int>? iconIds;
  final String? baseUrl;
  final double? height;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    if (level < 1 || level > 75) {
      return fallback ?? const SizedBox.shrink();
    }
    return LevelBadge(level: level, height: height ?? 17);
  }
}
