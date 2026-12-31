import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/core/money_format.dart';

void main() {
  test('formatYuanFromCents formats yuan values', () {
    expect(formatYuanFromCents(0), '¥0');
    expect(formatYuanFromCents(100), '¥1');
    expect(formatYuanFromCents(1250), '¥12.50');
    expect(formatYuanFromCents(-600), '-¥6');
  });

  test('formatWanCount uses 万 for balances of 10000 or more', () {
    expect(formatWanCount(0), '0');
    expect(formatWanCount(9999), '9999');
    expect(formatWanCount(10000), '1万');
    expect(formatWanCount(100000), '10万');
    expect(formatWanCount(105000), '10.5万');
    expect(formatWanCount(123456), '12.3万');
  });
}
