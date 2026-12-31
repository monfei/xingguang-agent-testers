import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/room_state.dart';
import '../../services/gift_controller.dart';
import '../gift_icon.dart';

class ExhibitOverlay extends StatelessWidget {
  const ExhibitOverlay({super.key, required this.display});

  final DisplayState display;

  @override
  Widget build(BuildContext context) {
    if (display.selectedExhibit) {
      return const _SelectedExhibitOverlay();
    }
    if (display.classicExhibit) {
      return Center(
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Image.asset(
            'assets/console/gift_exhibition.png',
            height: 84,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      );
    }
    if (display.basicExhibit) {
      // 基础展馆满贯动画原版按「透明视频」播放（黑底部分透明）。这里用把黑底
      // 扣成透明的动态 WebP（由 1.1.55 的 basic_exhibit_comprehensive.mp4
      // 生成），避免在壁纸中间出现一块黑色方框。
      return Center(
        child: Image.asset(
          'assets/videos/basic_exhibit_transparent.webp',
          key: const Key('basicExhibitOverlay'),
          width: 260,
          height: 160,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => Image.asset(
            'assets/console/gift_exhibition.png',
            height: 84,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class _SelectedExhibitOverlay extends StatelessWidget {
  const _SelectedExhibitOverlay();

  @override
  Widget build(BuildContext context) {
    final gc = context.watch<GiftController>();
    final items = gc.exhibitionItems;
    if (items.isEmpty) return const SizedBox.shrink();
    final lit = items.where(gc.isExhibitLit).toList(growable: false);
    final complete = lit.length >= items.length;
    return Center(
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x66F5D06A)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              complete
                  ? '甄选展馆 · 已满贯'
                  : '甄选展馆 · 已点亮 ${lit.length}/${items.length}',
              key: const Key('selectedExhibitLabel'),
              style: const TextStyle(
                color: Color(0xFFF5D06A),
                fontSize: 13,
                fontWeight: FontWeight.w700,
                shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
              ),
            ),
            const SizedBox(height: 8),
            if (lit.isEmpty)
              const Text(
                '还没有点亮的展馆礼物',
                style: TextStyle(color: Colors.white70, fontSize: 11),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (final gift in lit.take(8))
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GiftIcon(
                          iconKey: gift.iconKey,
                          width: 36,
                          height: 36,
                          fallbackIconSize: 22,
                          fallbackColor: Colors.white54,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          gift.name,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 9,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            if (lit.length > 8)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '等 ${lit.length} 款',
                  style: const TextStyle(color: Colors.white70, fontSize: 10),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
