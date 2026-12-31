import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 原版会自动读取系统剪贴板并把新的抖音直播分享链接填入
/// 「1. 直播间实时画面 · 方式二」输入框；按用户要求该能力仅 SVIP 可开启。
const String clipboardAutoFillPrefKey = 'clipboard_auto_fill_enabled';

/// Whether the clipboard auto-fill is on. 设置页已移除该开关，默认始终开启。
final ValueNotifier<bool> clipboardAutoFillEnabled = ValueNotifier<bool>(true);

/// 加载时强制开启（兼容老版本曾关闭过的持久化值，避免没有入口可重新打开）。
Future<void> loadClipboardAutoFillPref() async {
  clipboardAutoFillEnabled.value = true;
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(clipboardAutoFillPrefKey) != true) {
      await prefs.setBool(clipboardAutoFillPrefKey, true);
    }
  } catch (_) {
    // Preferences unavailable (tests / unsupported platforms): keep in-memory on.
  }
}

/// Persists the switch value.
Future<void> setClipboardAutoFillEnabled(bool value) async {
  clipboardAutoFillEnabled.value = value;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(clipboardAutoFillPrefKey, value);
  } catch (_) {
    // Keep the in-memory value even if persistence fails.
  }
}

/// Bumped whenever the app returns to the foreground or comes back to a page
/// (route popped); the clipboard host then runs a short read burst instead of
/// polling continuously.
final ValueNotifier<int> clipboardAutoFillReturnTick = ValueNotifier<int>(0);

void notifyClipboardAutoFillReturn() {
  clipboardAutoFillReturnTick.value++;
}

/// A new clipboard text triggers auto-fill only when it is non-empty and
/// different from the previously observed clipboard content.
bool shouldAutoFillClipboard({required String? text, required String? lastSeen}) {
  final trimmed = text?.trim() ?? '';
  if (trimmed.isEmpty) return false;
  return trimmed != (lastSeen?.trim() ?? '');
}

final RegExp _clipboardUrlPattern = RegExp(
  r'https?://[^\s，,]+',
  caseSensitive: false,
);
final RegExp _shareIdPathPattern = RegExp(r'^/[A-Za-z0-9_.-]{2,64}/?$');
final RegExp _secUidPathPattern = RegExp(r'^/user/MS4w[A-Za-z0-9_-]+/?$');

/// Clipboard auto-fill only recognizes the two supported capture formats:
/// 1) live-room share links (分享直播间), 2) anchor profile share cards
/// (主播主页分享名片). Other text/links are ignored instead of auto-opening
/// the console.
bool isRecognizedCaptureLinkText(String? text) {
  final raw = text?.trim() ?? '';
  if (raw.isEmpty) return false;
  for (final match in _clipboardUrlPattern.allMatches(raw)) {
    var candidate = match.group(0)!;
    candidate = candidate.replaceFirst(
      RegExp(r'[)\]}>"' r'”’。，、！!?？]+$'),
      '',
    );
    final uri = Uri.tryParse(candidate);
    if (uri == null) continue;
    final host = uri.host.toLowerCase();
    final path = uri.path;
    if (host == 'v.douyin.com' && path.length > 1) return true;
    if (host == 'live.douyin.com' && _shareIdPathPattern.hasMatch(path)) {
      return true;
    }
    if (host == 'webcast.amemv.com' &&
        path.startsWith('/webcast/reflow/') &&
        path.length > '/webcast/reflow/'.length) {
      return true;
    }
    if (host == 'www.iesdouyin.com' || host == 'iesdouyin.com') {
      if ((path.startsWith('/share/live/') && path.length > '/share/live/'.length) ||
          (path.startsWith('/share/user/') && path.length > '/share/user/'.length)) {
        return true;
      }
    }
    if ((host == 'www.douyin.com' || host == 'douyin.com') &&
        _secUidPathPattern.hasMatch(path)) {
      return true;
    }
  }
  return false;
}
