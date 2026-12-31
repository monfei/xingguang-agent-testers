/// 服务端时间（SQLite UTC `YYYY-MM-DD HH:MM:SS` 或 ISO 字符串）转本地日期。
String formatLocalDate(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return '';
  final normalized =
      RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$').hasMatch(text)
          ? '${text.replaceFirst(' ', 'T')}Z'
          : text;
  final parsed = DateTime.tryParse(normalized);
  if (parsed == null) return text.split(' ').first;
  final local = parsed.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${local.year.toString().padLeft(4, '0')}-${two(local.month)}-${two(local.day)}';
}
