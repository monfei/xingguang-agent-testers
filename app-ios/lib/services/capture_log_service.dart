import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client.dart';
import '../core/app_config.dart';

/// Client-side diagnostic logger for live-room capture.
///
/// Entries are persisted to SharedPreferences (pending queue + short history)
/// and uploaded to `/api/v2/capture/logs` with the current session token so the
/// server/admin can retrieve them by phone or user id. Failures never surface
/// to the user and never block the capture flow.
class CaptureLogService {
  CaptureLogService._();

  static final CaptureLogService instance = CaptureLogService._();

  static const String _pendingKey = 'capture_logs_pending_v1';
  static const String _historyKey = 'capture_logs_history_v1';
  static const int _maxPending = 100;
  static const int _maxHistory = 200;
  static const int _maxBatch = 20;
  static const int _maxMessage = 800;
  static const int _maxInput = 1000;

  ApiClient? _api;
  String? _token;
  Future<void>? _flushFuture;
  bool _flushAgain = false;
  Future<void> _writeChain = Future<void>.value();
  int _idSeq = 0;
  Map<String, dynamic> _captureContext = <String, dynamic>{};

  /// 诊断日志上传开关：默认关闭（日志只保留本地，不自动上传服务器）。
  /// 只有用 --dart-define=CAPTURE_LOG_UPLOAD=true 构建的调试包，或测试中
  /// 调用 [debugSetUploadEnabled] 时才允许上传 /api/v2/capture/logs。
  static const bool _uploadByDefault = bool.fromEnvironment('CAPTURE_LOG_UPLOAD');
  bool _uploadEnabled = _uploadByDefault;
  bool get uploadEnabled => _uploadEnabled;

  @visibleForTesting
  void debugSetUploadEnabled(bool enabled) {
    _uploadEnabled = enabled;
  }

  ApiClient get _client => _api ??= ApiClient(baseUrl: AppConfig.apiBaseUrl);

  /// Test hook: replace the API client and skip real network calls.
  @visibleForTesting
  void debugConfigure({ApiClient? api}) {
    _api = api;
  }

  String get platform {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.windows:
        return 'windows';
      case TargetPlatform.macOS:
        return 'macos';
      case TargetPlatform.linux:
        return 'linux';
      case TargetPlatform.fuchsia:
        return 'fuchsia';
    }
  }

  String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_idSeq++}';

  void setToken(String? token) {
    final next = (token == null || token.isEmpty) ? null : token;
    final previous = _token;
    if (next == null) {
      _token = null;
      _captureContext = <String, dynamic>{};
      unawaited(_clearPending());
      return;
    }
    if (previous != null && previous != next) {
      _captureContext = <String, dynamic>{};
      unawaited(_clearPending());
    }
    _token = next;
    unawaited(flush());
  }

  Future<void> _clearPending() {
    return _enqueueWrite((prefs) async {
      final ok = await prefs.setString(_pendingKey, '[]');
      if (!ok) throw StateError('failed to clear capture logs');
    });
  }

  /// Current capture context (link / room ids) attached to every log entry.
  void setCaptureContext({
    String? input,
    String? roomId,
    String? webRid,
    String? nickname,
  }) {
    final next = <String, dynamic>{};
    if (input != null && input.isNotEmpty) next['input'] = _truncate(input, _maxInput);
    if (roomId != null && roomId.isNotEmpty) next['roomId'] = roomId;
    if (webRid != null && webRid.isNotEmpty) next['webRid'] = webRid;
    if (nickname != null && nickname.isNotEmpty) next['nickname'] = nickname;
    _captureContext = next;
  }

  void clearCaptureContext() {
    _captureContext = <String, dynamic>{};
  }

  /// Strip query/fragment (stream signatures, tokens) before logging a URL.
  static String safeUrl(String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return '';
    try {
      final uri = Uri.parse(raw);
      if (uri.hasScheme && uri.host.isNotEmpty) {
        final path = uri.path.length > 180 ? uri.path.substring(0, 180) : uri.path;
        return '${uri.scheme}://${uri.host}$path';
      }
    } catch (_) {
      // Fall through to truncated raw value.
    }
    return raw.length > 220 ? raw.substring(0, 220) : raw;
  }

  Future<void> log(
    String stage,
    String message, {
    String level = 'error',
    String? input,
    Map<String, dynamic>? detail,
    bool upload = true,
  }) async {
    final entry = <String, dynamic>{
      'id': _newId(),
      'stage': stage,
      'level': level,
      'message': _truncate(message, _maxMessage),
      'platform': platform,
      'appVersion': '${AppConfig.versionName} (${AppConfig.versionCode})',
      'clientTime': DateTime.now().toUtc().toIso8601String(),
      if (_captureContext.isNotEmpty) 'context': _captureContext,
      if (detail != null && detail.isNotEmpty) 'detail': _sanitizeDetail(detail),
    };
    final resolvedInput = (input != null && input.isNotEmpty)
        ? input
        : (_captureContext['input'] as String? ?? '');
    if (resolvedInput.isNotEmpty) {
      entry['input'] = _truncate(resolvedInput, _maxInput);
    }
    debugPrint('[capture-log] $stage: $message');
    final shouldUpload = upload && _uploadEnabled;
    await _enqueueWrite((prefs) async {
      final history = _decodeList(prefs.getString(_historyKey));
      history.add(entry);
      if (history.length > _maxHistory) {
        history.removeRange(0, history.length - _maxHistory);
      }
      await prefs.setString(_historyKey, jsonEncode(history));
      if (!shouldUpload) return;
      final pending = _decodeList(prefs.getString(_pendingKey));
      pending.add(entry);
      if (pending.length > _maxPending) {
        pending.removeRange(0, pending.length - _maxPending);
      }
      await prefs.setString(_pendingKey, jsonEncode(pending));
    });
    if (shouldUpload) unawaited(flush());
  }

  Future<void> flush() {
    if (_token == null || !_uploadEnabled) return Future<void>.value();
    final existing = _flushFuture;
    if (existing != null) {
      _flushAgain = true;
      return existing;
    }
    late final Future<void> future;
    future = _doFlush().whenComplete(() {
      if (identical(_flushFuture, future)) _flushFuture = null;
      if (_flushAgain) {
        _flushAgain = false;
        unawaited(flush());
      }
    });
    _flushFuture = future;
    return future;
  }

  Future<void> _doFlush() async {
    final token = _token;
    if (token == null || !_uploadEnabled) return;
    try {
      for (var round = 0; round < 50; round++) {
        if (_token != token) break;
        var pending = <Map<String, dynamic>>[];
        final readOk = await _enqueueWrite((prefs) async {
          pending = _decodeList(prefs.getString(_pendingKey));
          var changed = false;
          for (var i = 0; i < pending.length; i++) {
            final id = pending[i]['id'];
            if (id is! String || id.isEmpty) {
              pending[i] = <String, dynamic>{...pending[i], 'id': _newId()};
              changed = true;
            }
          }
          if (changed) {
            final ok = await prefs.setString(_pendingKey, jsonEncode(pending));
            if (!ok) throw StateError('failed to normalize capture logs');
          }
        });
        if (!readOk || pending.isEmpty) break;
        if (_token != token) break;
        final batch = pending.take(_maxBatch).toList();
        try {
          await _client.post(
            '/api/v2/capture/logs',
            token: token,
            body: {'logs': batch},
          );
        } catch (_) {
          // Keep entries for the next flush (offline/network failure).
          break;
        }
        if (_token != token) break;
        final ids = batch
            .map((e) => e['id'])
            .whereType<String>()
            .toSet();
        var removedAny = false;
        final writeOk = await _enqueueWrite((prefs) async {
          final current = _decodeList(prefs.getString(_pendingKey));
          final rest =
              current.where((e) => !ids.contains(e['id'])).toList();
          if (rest.length == current.length) return;
          final ok = await prefs.setString(_pendingKey, jsonEncode(rest));
          if (!ok) throw StateError('failed to persist capture logs');
          removedAny = true;
        });
        if (!writeOk || !removedAny) break;
      }
    } catch (_) {
      // Logging must never throw.
    }
  }

  Future<bool> _enqueueWrite(
    Future<void> Function(SharedPreferences prefs) action,
  ) {
    final next = _writeChain.then<bool>((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await action(prefs);
        return true;
      } catch (_) {
        // Preferences unavailable (tests/unsupported platforms).
        return false;
      }
    });
    _writeChain = next.then((_) {});
    return next;
  }

  static List<Map<String, dynamic>> _decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <Map<String, dynamic>>[];
      return [
        for (final item in decoded)
          if (item is Map) item.cast<String, dynamic>(),
      ];
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  static String _truncate(String value, int max) =>
      value.length > max ? '${value.substring(0, max - 1)}…' : value;

  static Map<String, dynamic> _sanitizeDetail(Map<String, dynamic> detail) {
    final out = <String, dynamic>{};
    for (final entry in detail.entries) {
      final value = entry.value;
      if (value == null) continue;
      if (value is String) {
        out[entry.key] = _truncate(value, 500);
      } else if (value is num || value is bool) {
        out[entry.key] = value;
      } else if (value is List) {
        out[entry.key] = value
            .take(20)
            .map((e) => _truncate('$e', 200))
            .toList();
      } else if (value is Map) {
        out[entry.key] = _truncate(jsonEncode(value), 600);
      } else {
        out[entry.key] = _truncate('$value', 300);
      }
    }
    return out;
  }
}
