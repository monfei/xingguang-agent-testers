String formatYuanFromCents(int cents) {
  final negative = cents < 0;
  final abs = cents.abs();
  final value = abs % 100 == 0
      ? (abs ~/ 100).toString()
      : (abs / 100).toStringAsFixed(2);
  return '${negative ? '-' : ''}¥$value';
}

/// 钻石等大数量显示：只有「千万」及以上才以「万」为单位
/// （23000000 → 2300万，10500000 → 1050万，12345678 → 1234.6万）；
/// 千万以内直接显示阿拉伯数字（100000 → 100000）。
String formatWanCount(int value) {
  if (value < 10000000) return '$value';
  if (value % 10000 == 0) return '${value ~/ 10000}万';
  var text = (value / 10000).toStringAsFixed(1);
  if (text.endsWith('.0')) {
    text = text.substring(0, text.length - 2);
  }
  return '$text万';
}
