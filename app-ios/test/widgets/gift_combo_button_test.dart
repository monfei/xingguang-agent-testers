import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/widgets/room/gift_combo_button.dart';

void main() {
  test('room combo ring matches original 27-dash arc with top gap', () {
    final full = GiftComboButton.roomDashStarts(1);
    expect(full.length, 27);
    expect(full.first, 0);
    expect(full.last, closeTo(5.46, 0.001));
    expect(GiftComboButton.roomDashStarts(0), isEmpty);

    // 弧起点在原版角度 -71.67°（12 点右侧 18.33°），满进度最大扫过
    // 323.33°，终点在 12 点左侧 18.33°，顶部固定缺口 36.67° 居中于 12 点。
    final startDeg = GiftComboButton.roomArcStartRad * 180 / math.pi;
    final endDeg =
        (GiftComboButton.roomArcStartRad + GiftComboButton.roomArcMaxSweepRad) *
            180 /
            math.pi;
    expect(startDeg, closeTo(-71.6667, 0.01));
    expect(endDeg, closeTo(251.6667, 0.01));
    // 12 点位于 canvas -90° / 270°，缺口关于 12 点对称（±18.33°）。
    expect(270 - 18.3333, closeTo(251.6667, 0.01));
    expect(-90 + 18.3333, closeTo(-71.6667, 0.01));

    // 与礼物托盘内圆环同向：剩余一半时保留后半段虚线弧（14 段），
    // 弧末端固定，从 12 点右侧开始沿顺时针方向熄灭（缺口顺时针扩大）。
    final half = GiftComboButton.roomDashStarts(0.5);
    expect(half.length, 14);
    expect(half.first, closeTo(2.73, 0.001));
    expect(half.last, closeTo(5.46, 0.001));
    // 刚过满进度一点时，最靠近 12 点右侧的第一段先消失。
    final almostFull = GiftComboButton.roomDashStarts(0.95);
    expect(almostFull.length, 26);
    expect(almostFull.first, closeTo(0.21, 0.001));
  });
}
