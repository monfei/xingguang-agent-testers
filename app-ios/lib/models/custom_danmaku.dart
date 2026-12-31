/// A single custom danmaku line defined by:
/// `等级@粉丝团@段位@管理@昵称@内容`（isVip 字段复用为璀璨段位开关）.
class CustomDanmaku {
  final int level;
  final int fanClub;
  final bool isVip;
  final bool isAdmin;
  final String nickname;
  final String content;

  const CustomDanmaku({
    required this.level,
    required this.fanClub,
    required this.isVip,
    required this.isAdmin,
    required this.nickname,
    required this.content,
  });

  String toLine() =>
      '$level@$fanClub@${isVip ? 1 : 0}@${isAdmin ? 1 : 0}@$nickname@$content';

  Map<String, dynamic> toJson() => {
        'level': level,
        'fanClub': fanClub,
        'isVip': isVip,
        'isAdmin': isAdmin,
        'nickname': nickname,
        'content': content,
      };

  factory CustomDanmaku.fromJson(Map<String, dynamic> json) => CustomDanmaku(
        level: _intOr(json['level'], 0).clamp(0, 75),
        fanClub: _intOr(json['fanClub'], 0).clamp(0, 20),
        isVip: json['isVip'] == true,
        isAdmin: json['isAdmin'] == true,
        nickname: json['nickname'] is String ? json['nickname'] as String : '',
        content: json['content'] is String ? json['content'] as String : '',
      );

  @override
  bool operator ==(Object other) =>
      other is CustomDanmaku &&
      other.level == level &&
      other.fanClub == fanClub &&
      other.isVip == isVip &&
      other.isAdmin == isAdmin &&
      other.nickname == nickname &&
      other.content == content;

  @override
  int get hashCode =>
      Object.hash(level, fanClub, isVip, isAdmin, nickname, content);
}

class CustomDanmakuParseException implements Exception {
  final int line;
  final String message;

  const CustomDanmakuParseException(this.line, this.message);

  @override
  String toString() => '第 $line 行：$message';
}

int _intOr(Object? value, int fallback) =>
    value is num ? value.toInt() : int.tryParse('${value ?? ''}') ?? fallback;

bool _parseFlag(String raw, int line, String label) {
  final value = int.tryParse(raw.trim());
  if (value == null || (value != 0 && value != 1)) {
    throw CustomDanmakuParseException(line, '$label 只能填 0 或 1');
  }
  return value == 1;
}

/// Parses multiline custom danmaku input. Throws
/// [CustomDanmakuParseException] with the 1-based line number on invalid input.
List<CustomDanmaku> parseCustomDanmaku(String input) {
  final lines = input.split(RegExp(r'\r?\n'));
  final result = <CustomDanmaku>[];
  for (var i = 0; i < lines.length; i++) {
    final raw = lines[i].trim();
    if (raw.isEmpty) continue;
    final lineNo = i + 1;
    if (raw.contains('＠')) {
      throw CustomDanmakuParseException(lineNo, '请使用英文符号 @ 分隔');
    }
    final parts = raw.split('@');
    if (parts.length < 6) {
      throw CustomDanmakuParseException(
          lineNo, '格式应为 等级@粉丝团@段位@管理@昵称@内容');
    }
    final level = int.tryParse(parts[0].trim());
    if (level == null || level < 0 || level > 75) {
      throw CustomDanmakuParseException(lineNo, '等级需为 0-75 的整数');
    }
    final fanClub = int.tryParse(parts[1].trim());
    if (fanClub == null || fanClub < 0 || fanClub > 20) {
      throw CustomDanmakuParseException(lineNo, '粉丝团等级需为 0-20 的整数');
    }
    final isVip = _parseFlag(parts[2], lineNo, '段位');
    final isAdmin = _parseFlag(parts[3], lineNo, '管理');
    final nickname = parts[4].trim();
    if (nickname.isEmpty) {
      throw CustomDanmakuParseException(lineNo, '昵称不能为空');
    }
    final content = parts.sublist(5).join('@').trim();
    if (content.isEmpty) {
      throw CustomDanmakuParseException(lineNo, '内容不能为空');
    }
    result.add(CustomDanmaku(
      level: level,
      fanClub: fanClub,
      isVip: isVip,
      isAdmin: isAdmin,
      nickname: nickname,
      content: content,
    ));
  }
  return result;
}
