String formatYuanFromCents(int cents) {
  final negative = cents < 0;
  final abs = cents.abs();
  final value = abs % 100 == 0
      ? (abs ~/ 100).toString()
      : (abs / 100).toStringAsFixed(2);
  return '${negative ? '-' : ''}¥$value';
}

/// 钻石/点赞等大数量显示：满 1 万后以「万」为单位（100000 → 10万，105000 → 10.5万）。
String formatWanCount(int value) {
  if (value < 10000) return '$value';
  if (value % 10000 == 0) return '${value ~/ 10000}万';
  var text = (value / 10000).toStringAsFixed(1);
  if (text.endsWith('.0')) {
    text = text.substring(0, text.length - 2);
  }
  return '$text万';
}
