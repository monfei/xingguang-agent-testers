import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/widgets/room/top_overlay.dart';

void main() {
  test('fluctuating viewer count stays near base and keeps changing', () {
    final random = math.Random(7);
    var current = 54874;
    final seen = <int>{current};
    for (var i = 0; i < 200; i++) {
      final next = TopOverlay.nextFluctuatedViewerCount(54874, current, random);
      expect(next, greaterThanOrEqualTo(1));
      // 限制在基准值 ±8% 范围内。
      expect((next - 54874).abs(), lessThanOrEqualTo(4390 + 1));
      seen.add(next);
      current = next;
    }
    expect(seen.length, greaterThan(10));

    // 小数值/边界：base<=0 原样返回；base=1 时结果不小于 1。
    expect(TopOverlay.nextFluctuatedViewerCount(0, 0, random), 0);
    for (var i = 0; i < 50; i++) {
      final next = TopOverlay.nextFluctuatedViewerCount(1, 1, random);
      expect(next, greaterThanOrEqualTo(1));
    }
  });
}
