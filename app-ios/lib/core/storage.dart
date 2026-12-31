import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/room_state.dart';
import '../models/user.dart';
import '../state/room_controller.dart';

/// Encrypted key-value storage backed by Android Keystore (AES-GCM) through
/// the `com.liveroom.secure_store` MethodChannel. Falls back to
/// SharedPreferences on platforms without the native channel (web/tests).
class SecureStore {
  static const MethodChannel _channel =
      MethodChannel('com.liveroom.secure_store');

  static Future<String?> read(String key) async {
    try {
      return await _channel.invokeMethod<String>('get', {'key': key});
    } on MissingPluginException {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key);
    } on PlatformException {
      return null;
    }
  }

  static Future<void> write(String key, String value) async {
    try {
      await _channel.invokeMethod<void>('put', {'key': key, 'value': value});
    } on MissingPluginException {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    } on PlatformException {
      // Do not crash auth flows when the keystore is unavailable.
    }
  }

  static Future<void> remove(String key) async {
    try {
      await _channel.invokeMethod<void>('remove', {'key': key});
    } on MissingPluginException {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } on PlatformException {
      // Ignore removal failures.
    }
  }
}

class AppStorage {
  static const _kToken = 'sec_token';
  static const _kUser = 'sec_user';
  static const _kRememberEnabled = 'sec_remember_enabled';
  static const _kRememberPhone = 'sec_remember_phone';
  static const _kRememberPassword = 'sec_remember_password';

  /// Removes credentials written in plaintext by older builds.
  Future<void> purgeLegacyPlaintext() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in const [
      'auth_token',
      'auth_user',
      'remember_password',
      'remember_phone',
      'remember_enabled',
    ]) {
      await prefs.remove(key);
    }
  }

  Future<String?> readToken() => SecureStore.read(_kToken);

  Future<User?> readUser() async {
    final raw = await SecureStore.read(_kUser);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return User.fromJson(decoded);
    } catch (_) {
      // Corrupt cached user is treated as missing.
    }
    return null;
  }

  Future<void> saveSession(String token, User user) async {
    await SecureStore.write(_kToken, token);
    await SecureStore.write(_kUser, jsonEncode(user.toJson()));
  }

  Future<void> clearSession() async {
    await SecureStore.remove(_kToken);
    await SecureStore.remove(_kUser);
    // Also drop any remembered password when logging out.
    await SecureStore.remove(_kRememberPassword);
    await SecureStore.write(_kRememberEnabled, '0');
  }

  Future<void> saveRememberedCredentials(
      {required bool enabled, String? phone, String? password}) async {
    await SecureStore.write(_kRememberEnabled, enabled ? '1' : '0');
    if (enabled) {
      await SecureStore.write(_kRememberPhone, phone ?? '');
      await SecureStore.write(_kRememberPassword, password ?? '');
    } else {
      await SecureStore.remove(_kRememberPhone);
      await SecureStore.remove(_kRememberPassword);
    }
  }

  Future<({bool enabled, String phone, String password})>
      readRememberedCredentials() async {
    final enabled = await SecureStore.read(_kRememberEnabled) == '1';
    return (
      enabled: enabled,
      phone: enabled ? (await SecureStore.read(_kRememberPhone) ?? '') : '',
      password:
          enabled ? (await SecureStore.read(_kRememberPassword) ?? '') : '',
    );
  }
}

const String _kRoomStateKey = 'room_state_v1';

class SharedPrefsRoomStateStore implements RoomStateStore {
  @override
  Future<RoomState?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kRoomStateKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return RoomState.fromJson(decoded);
    } catch (_) {
      // Corrupt persisted state falls back to defaults.
    }
    return null;
  }

  @override
  Future<void> save(RoomState state) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kRoomStateKey, jsonEncode(state.toJson()));
  }
}
