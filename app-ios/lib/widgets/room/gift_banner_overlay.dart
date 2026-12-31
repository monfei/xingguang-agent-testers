import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/gift.dart';
import '../../services/gift_controller.dart';
import '../../state/room_controller.dart';
import '../../state/session_controller.dart';
import '../gift_icon.dart';
import 'avatar_view.dart';
import 'gift_tray.dart';

/// 送礼后的左侧礼物连击横幅（对齐抖音当前样式）：
/// 椭圆胶囊约 0.40×屏宽、高宽比约 0.264（即约 150×40dp），内部依次为
/// 头像（约 0.84 倍胶囊高）、昵称 13 粗体 + 「送礼物名」11、右侧礼物图标；
/// 「x N」在胶囊右侧外部、白色粗斜体。整条从左边滑入，停留约 2.5s，
/// 位于屏幕左侧垂直居中位置；两条通道上下错开。
class GiftBannerOverlay extends StatelessWidget {
  const GiftBannerOverlay({super.key, required this.controller});

  final GiftController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final banners = controller.banners;
        if (banners.isEmpty) return const SizedBox.shrink();
        final size = MediaQuery.of(context).size;
        final pillWidth = size.width * 0.40;
        final pillHeight = pillWidth * 0.264;
        // 胶囊垂直居中于屏幕（抖音截图中横幅中心约在屏高 50% 处）。
        final centerBottom = size.height / 2 - pillHeight / 2;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            for (final banner in banners)
              Positioned(
                left: 10,
                bottom: centerBottom +
                    banner.channel * (pillHeight + 6),
                child: _GiftBannerItem(
                  key: ValueKey('giftBanner_${banner.id}'),
                  banner: banner,
                  pillWidth: pillWidth,
                  pillHeight: pillHeight,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _GiftBannerItem extends StatefulWidget {
  const _GiftBannerItem({
    super.key,
    required this.banner,
    required this.pillWidth,
    required this.pillHeight,
  });

  final GiftBannerState banner;
  final double pillWidth;
  final double pillHeight;

  @override
  State<_GiftBannerItem> createState() => _GiftBannerItemState();
}

class _GiftBannerItemState extends State<_GiftBannerItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _background(double w, double h) {
    final tier = widget.banner.backgroundTier;
    return ClipRRect(
      borderRadius: BorderRadius.circular(h / 2),
      child: Image.asset(
        'assets/room/gift_banner_bg_$tier.png',
        width: w,
        height: h,
        fit: BoxFit.fill,
        errorBuilder: (_, _, _) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF5A565E), Color(0xFF8B7E88)],
            ),
            borderRadius: BorderRadius.circular(h / 2),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final banner = widget.banner;
    final w = widget.pillWidth;
    final h = widget.pillHeight;
    final session = context.watch<SessionController>();
    final room = context.watch<RoomController>();
    final accountNickname = (session.user?.nickname ?? '').trim();
    final localNickname = room.state.me.nickname.trim();
    final sender = accountNickname.isNotEmpty
        ? accountNickname
        : (localNickname.isEmpty ? '我' : localNickname);
    final count = banner.count >= 99 ? '99+' : '${banner.count}';

    final avatarSize = h * 0.84;
    final avatarLeft = h * 0.05;
    final textLeft = avatarLeft + avatarSize + h * 0.19;
    final iconSize = h * 0.86;
    final iconRight = h * 0.03;
    final textWidth =
        (w - iconRight - iconSize - h * 0.05 - textLeft).clamp(0.0, w);

    // 1.1.55「6. 礼物托盘」：单价 ≥ 999 钻的大礼物横幅叠加选中的托盘动画
    // （原版 480×100 动画按 240×50 比例叠在横幅胶囊位置，略向左上偏移）。
    final trayDisabled = session.giftTrayDisabled;
    final trayAsset = trayDisabled ? null : giftTrayAsset(room.state.giftTray);
    final showTray = trayAsset != null && banner.unitPrice >= kGiftTrayMinPrice;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_controller.value);
        // 从左边（-1.12 个横幅宽度）滑入到 0。
        final dx = -(1 - t) * w * 1.12;
        final opacity = (t * 2).clamp(0.0, 1.0).toDouble();
        return Transform.translate(
          offset: Offset(dx, 0),
          child: Opacity(opacity: opacity, child: child),
        );
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            key: const Key('giftComboBanner'),
            width: w,
            height: h,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                _background(w, h),
                if (showTray)
                  Positioned(
                    left: -w * 0.07,
                    top: -h * 0.068,
                    width: w * 1.412,
                    height: h * 1.136,
                    child: IgnorePointer(
                      child: Image.asset(
                        trayAsset,
                        key: const Key('giftTrayAnimation'),
                        fit: BoxFit.fill,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                Positioned(
                  left: avatarLeft,
                  top: (h - avatarSize) / 2,
                  width: avatarSize,
                  height: avatarSize,
                  child: AvatarView(
                    path: (session.user?.avatar ?? '').isNotEmpty
                        ? session.user!.avatar
                        : room.state.me.avatarPath,
                    fallbackAsset:
                        'assets/room/mysterious_person_level_7.png',
                    size: avatarSize,
                  ),
                ),
                Positioned(
                  left: textLeft,
                  top: 0,
                  bottom: 0,
                  width: textWidth,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sender,
                        key: const Key('giftBannerNickname'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                          shadows: const [
                            Shadow(color: Colors.black26, blurRadius: 2),
                          ],
                        ),
                      ),
                      const SizedBox(height: 1.5),
                      Text(
                        '送${banner.giftName}',
                        key: const Key('giftBannerGiftName'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color.fromRGBO(255, 255, 255, 0.78),
                          fontSize: 11,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  right: iconRight,
                  top: (h - iconSize) / 2,
                  width: iconSize,
                  height: iconSize,
                  child: GiftIcon(
                    iconKey: banner.iconKey,
                    width: iconSize,
                    height: iconSize,
                    fallbackIconSize: iconSize * 0.75,
                    fallbackColor: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 9),
          // 「x N」在椭圆胶囊外侧右边，白色粗斜体（抖音样式）；
          // 连击时原地放大回弹（x1→x2→x3→x4）。
          Transform(
            alignment: Alignment.center,
            transform: Matrix4.skewX(-0.14),
            child: _PopCount(text: 'x $count'),
          ),
        ],
      ),
    );
  }
}

/// 「x N」连击计数：数字变化时从 1.35 倍放大回弹到 1.0，带淡入。
class _PopCount extends StatefulWidget {
  const _PopCount({required this.text});

  final String text;

  @override
  State<_PopCount> createState() => _PopCountState();
}

class _PopCountState extends State<_PopCount>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1.0,
  );

  @override
  void didUpdateWidget(covariant _PopCount oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeOutBack.transform(
          _controller.value.clamp(0.0, 1.0),
        );
        final scale = 1.0 + 0.35 * (1 - t);
        final opacity = 0.45 + 0.55 * _controller.value.clamp(0.0, 1.0);
        return Opacity(
          opacity: opacity.clamp(0.0, 1.0).toDouble(),
          child: Transform.scale(scale: scale, child: child),
        );
      },
      child: Text(
        widget.text,
        key: const Key('giftBannerCount'),
        style: const TextStyle(
          color: Colors.white,
          fontFamily: 'Roboto',
          fontSize: 19,
          fontWeight: FontWeight.w900,
          height: 1.0,
          shadows: [
            Shadow(color: Colors.black26, blurRadius: 2),
          ],
        ),
      ),
    );
  }
}
