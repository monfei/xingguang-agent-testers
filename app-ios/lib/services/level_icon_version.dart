import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'remote_icon_cache.dart';

/// 等级图标版本（对齐原版 `level_icon_version`）：
/// 原版在等级弹窗顶部提供 v1 ~ v10（含 v5-1/v5-2/v5-3）版本切换与「更新」按钮，
/// 默认 v1，选择结果持久化到本地，重启后保持。
class LevelIconVersion {
  LevelIconVersion._();

  static const String prefsKey = 'level_icon_version';
  static const String defaultVersion = 'v1';

  /// 原版版本顺序：v1..v5, v5-1..v5-3, v6..v10。
  static const List<String> versions = [
    'v1',
    'v2',
    'v3',
    'v4',
    'v5',
    'v5-1',
    'v5-2',
    'v5-3',
    'v6',
    'v7',
    'v8',
    'v9',
    'v10',
  ];

  /// 当前生效的等级图标版本，LevelBadge 监听它实时刷新。
  static final ValueNotifier<String> notifier = ValueNotifier<String>(
    defaultVersion,
  );

  static bool isValid(String version) => versions.contains(version);

  /// 从本地读取保存的版本；无记录或非法值回退到 v1。
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(prefsKey);
      if (saved != null && isValid(saved)) {
        notifier.value = saved;
      } else {
        notifier.value = defaultVersion;
      }
    } catch (_) {
      notifier.value = defaultVersion;
    }
  }

  /// 保存所选版本；持久化失败返回 false（内存中的显示仍会生效）。
  static Future<bool> save(String version) async {
    if (!isValid(version)) return false;
    notifier.value = version;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, version);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 原版 1.1.55 服务器上的等级图标相对路径（来自 libapp.so 的
  /// `/img/levelicon/<version>/...` 规则）：
  /// - v2: `v2/1.{level}.webp`
  /// - v3: `v3/1.1.{level}.webp`
  /// - v4/v6/v7/v8/v10: `vX/{level}.webp`
  /// - v5/v5-1/v5-2/v5-3/v9: 只有 35~75（`vX/{level}.webp`），低于 35 用本地图标
  /// - v1: 本地内置（抖音网页版真实图标 assets/danmaku/level），返回 null
  static String? remotePath(String version, int level) {
    if (level < 1 || level > 75) return null;
    switch (version) {
      case 'v2':
        return 'v2/1.$level.webp';
      case 'v3':
        return 'v3/1.1.$level.webp';
      case 'v4':
      case 'v6':
      case 'v7':
      case 'v8':
      case 'v10':
        return '$version/$level.webp';
      case 'v5':
      case 'v5-1':
      case 'v5-2':
      case 'v5-3':
      case 'v9':
        return level >= 35 ? '$version/$level.webp' : null;
      default:
        return null;
    }
  }

  /// 原版各版本的等级图标资源来自已失效的 CDN，本地只有一套图标，
  /// 因此用色相区分各版本；v1 保持原始颜色不变。
  static double hueDegrees(String version) {
    return switch (version) {
      'v2' => 24,
      'v3' => 48,
      'v4' => 72,
      'v5' => 96,
      'v5-1' => -24,
      'v5-2' => -48,
      'v5-3' => -72,
      'v6' => 120,
      'v7' => 144,
      'v8' => 168,
      'v9' => 192,
      'v10' => 40,
      _ => 0,
    };
  }

  /// 对齐原版 aSh(version, level)：各版本等级图标的宽高比。
  /// 低等级（<35）的 v5/v5-x/v9 使用普通 2:1，其余按版本区分。
  static double widthRatio(String version, int level) {
    if (level < 35 && (version.contains('v5') || version == 'v9')) {
      return 2.0;
    }
    return switch (version) {
      'v2' || 'v3' || 'v4' => 3.5625,
      'v5' => 2.1875,
      'v5-1' || 'v5-2' || 'v5-3' || 'v7' || 'v8' => 3.6875,
      'v9' => 3.875,
      'v10' => 2.4,
      _ => 2.0,
    };
  }

  /// 色相旋转颜色矩阵。
  static List<double> hueMatrix(double degrees) {
    final rad = degrees * math.pi / 180;
    final c = math.cos(rad);
    final s = math.sin(rad);
    return <double>[
      0.213 + c * 0.787 - s * 0.213,
      0.715 - c * 0.715 - s * 0.715,
      0.072 - c * 0.072 + s * 0.928,
      0,
      0,
      0.213 - c * 0.213 + s * 0.143,
      0.715 + c * 0.285 + s * 0.140,
      0.072 - c * 0.072 - s * 0.283,
      0,
      0,
      0.213 - c * 0.213 - s * 0.787,
      0.715 - c * 0.715 + s * 0.715,
      0.072 + c * 0.928 + s * 0.072,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ];
  }

  /// 点击「更新」：清理内存中的等级图标图片缓存并重新加载当前版本图标。
  /// 原版会从 CDN 拉取最新图标清单，但该 CDN 已返回 403，本应用图标随包内置，
  /// 这里刷新本地资源缓存；失败时返回 false，由界面提示「更新失败，请重试」。
  static Future<bool> refresh() async {
    try {
      // 短暂展示「更新中」状态，避免按钮点击后无反馈。
      await Future<void>.delayed(const Duration(milliseconds: 300));
      for (var level = 1; level <= 75; level++) {
        unawaited(AssetImage('assets/danmaku/level/level_$level.png').evict());
      }
      // 清理在线等级图标（v2~v10 来自服务器 /img/levelicon）磁盘缓存，
      // 下次显示时重新拉取最新图标（对齐原版「更新」按钮）。
      await RemoteIconCache.clearLevelIcons();
      return true;
    } catch (_) {
      return false;
    }
  }
}
