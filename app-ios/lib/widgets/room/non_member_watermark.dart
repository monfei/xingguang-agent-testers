import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/session_controller.dart';

/// 直播间水印：放在画面最上层，默认开启；服务端策略关闭或该会员所属代理
/// 开启「会员去水印」且本账号为会员时免水印。
class NonMemberWatermarkOverlay extends StatelessWidget {
  const NonMemberWatermarkOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    if (!session.watermarkEnabled ||
        session.watermarkExempt ||
        session.watermarkText.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    final text = session.watermarkText;
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          if (width <= 0 || height <= 0) return const SizedBox.shrink();
          final scale = (width / 390).clamp(0.85, 1.7);
          final fontSize = 19 * scale;
          final rows = (height / (130 * scale)).ceil().clamp(4, 14);
          final rowHeight = height / rows;
          final children = <Widget>[];
          for (var row = 0; row < rows; row++) {
            final offset = row.isOdd ? width * 0.22 : -18 * scale;
            children.add(Positioned(
              left: offset,
              top: row * rowHeight + 18 * scale,
              child: Transform.rotate(
                angle: -0.42,
                child: Text(
                  text,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: fontSize,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFFE9B949).withValues(alpha: 0.55),
                    shadows: const [Shadow(color: Colors.white, blurRadius: 2)],
                  ),
                ),
              ),
            ));
          }
          return ClipRect(child: Stack(children: children));
        },
      ),
    );
  }
}
