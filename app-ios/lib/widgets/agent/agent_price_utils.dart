/// 代理价格输入工具：元（可带最多两位小数）↔ 分。
/// 返回 null 表示空输入（清除自设价）；返回 -1 表示格式非法。
int? parseYuanInputToCents(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(text)) return -1;
  final parts = text.split('.');
  final yuan = int.tryParse(parts[0]);
  if (yuan == null) return -1;
  var cents = 0;
  if (parts.length > 1) {
    final frac = parts[1].padRight(2, '0');
    cents = int.tryParse(frac) ?? 0;
  }
  final total = yuan * 100 + cents;
  if (total == 0) return null;
  if (total < 0 || total > 100000000) return -1;
  return total;
}

String centsToYuanInput(int cents) {
  if (cents <= 0) return '';
  final yuan = cents ~/ 100;
  final rem = cents % 100;
  if (rem == 0) return '$yuan';
  return '$yuan.${rem.toString().padLeft(2, '0')}';
}
