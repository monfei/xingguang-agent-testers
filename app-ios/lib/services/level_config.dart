import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// 原版 1.1.55 等级经验阈值表（`assets/config/level_config.json`）。
///
/// `level_exp[l]` 是累计消耗钻石达到该值时对应的等级 l（0~75 级），
/// 用户每送出礼物消耗钻石就累计经验，跨过阈值即升级并弹出
/// 「恭喜 <昵称> 刚刚升级至 Lv.<等级>」系统弹幕。
class LevelConfig {
  LevelConfig._();

  static const int maxLevel = 75;

  static List<int>? _levelExp;
  static Future<List<int>>? _pending;

  static List<int>? get cached => _levelExp;

  static Future<List<int>> load() {
    final cached = _levelExp;
    if (cached != null) return Future.value(cached);
    return _pending ??= _load();
  }

  static Future<List<int>> _load() async {
    try {
      final raw = await rootBundle.loadString(
        'assets/config/level_config.json',
      );
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['level_exp'] is List) {
        final list = (decoded['level_exp'] as List)
            .map((e) => (e as num).toInt())
            .toList(growable: false);
        if (list.length > maxLevel) {
          _levelExp = list;
          return list;
        }
      }
    } catch (_) {
      // Config missing/unreadable: keep level unchanged.
    }
    _pending = null;
    return const <int>[];
  }

  /// 累计消耗 [exp] 钻石对应的等级（0~75）。
  static int levelForExp(List<int> table, int exp) {
    var level = 0;
    final limit = table.length - 1 < maxLevel ? table.length - 1 : maxLevel;
    for (var i = 1; i <= limit; i++) {
      if (exp >= table[i]) {
        level = i;
      } else {
        break;
      }
    }
    return level;
  }

  /// 升到 [level] 级所需的累计经验（阈值表下标）。
  static int expForLevel(List<int> table, int level) {
    if (table.isEmpty || level <= 0) return 0;
    final i = level >= table.length ? table.length - 1 : level;
    return table[i];
  }
}
