import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/core/money_format.dart';

void main() {
  test('formatYuanFromCents formats yuan values', () {
    expect(formatYuanFromCents(0), '¥0');
    expect(formatYuanFromCents(100), '¥1');
    expect(formatYuanFromCents(1250), '¥12.50');
    expect(formatYuanFromCents(-600), '-¥6');
  });

  test('formatWanCount only uses 万 at 10000000 (千万) and above', () {
    expect(formatWanCount(0), '0');
    expect(formatWanCount(9999), '9999');
    // 千万以内直接显示阿拉伯数字，不再缩写为「万」。
    expect(formatWanCount(10000), '10000');
    expect(formatWanCount(100000), '100000');
    expect(formatWanCount(105000), '105000');
    expect(formatWanCount(123456), '123456');
    expect(formatWanCount(9999999), '9999999');
    // 千万及以上才用「万」：23000000 → 2300万。
    expect(formatWanCount(10000000), '1000万');
    expect(formatWanCount(10500000), '1050万');
    expect(formatWanCount(23000000), '2300万');
    expect(formatWanCount(23050000), '2305万');
    expect(formatWanCount(12345678), '1234.6万');
  });
}
