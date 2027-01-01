import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'capture_log_service.dart';

/// 闪退上报辅助：
/// - Android 原生未捕获异常由 MainActivity 的 Thread.UncaughtExceptionHandler
///   写入应用私有目录文件（pending_native_crash.json），下次启动登录拿到 token
///   后在这里读取并通过 [CaptureLogService] 上报（stage=native_crash）。
/// - Dart / Flutter 层异常由 main.dart 的全局捕获直接写 client_error 日志。
class CrashReportService {
  CrashReportService._();

  static final CrashReportService instance = CrashReportService._();

  static const MethodChannel _channel = MethodChannel('com.liveroom.crash_log');

  bool _reporting = false;
  bool _reportedThisProcess = false;

  /// 读取并上报上次原生闪退记录（每个进程只成功上报一次；失败允许重试）。
  Future<void> reportPendingNativeCrash() async {
    if (_reportedThisProcess || _reporting) return;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _reporting = true;
    try {
      final raw = await _channel.invokeMethod<String>('getPendingCrash');
      if (raw == null || raw.trim().isEmpty) {
        _reportedThisProcess = true;
        return;
      }
      Map<String, dynamic> data = <String, dynamic>{};
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) data = decoded.cast<String, dynamic>();
      } catch (_) {
        data = <String, dynamic>{'stack': raw};
      }
      final stack = '${data['stack'] ?? ''}';
      final exception = '${data['exception'] ?? ''}'.trim();
      final thread = '${data['thread'] ?? ''}';
      final message = exception.isNotEmpty
          ? exception
          : (thread.isNotEmpty ? '原生闪退（线程 $thread）' : '原生闪退');
      await CaptureLogService.instance.log(
        'native_crash',
        message.length > 300 ? message.substring(0, 300) : message,
        level: 'error',
        detail: {
          'thread': thread,
          'time': data['time'],
          'model': data['model'],
          'sdk': data['sdk'],
          'versionName': data['versionName'],
          'versionCode': data['versionCode'],
          'stack': stack.length > 1500 ? stack.substring(0, 1500) : stack,
        },
      );
      _reportedThisProcess = true;
    } catch (_) {
      // 渠道不可用（旧版原生 / 测试环境）或读取失败：下次再试。
    } finally {
      _reporting = false;
    }
  }
}
