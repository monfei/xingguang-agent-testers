import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import '../core/app_config.dart';
import 'device_security_service.dart';
import 'web_device_info_backend_stub.dart'
    if (dart.library.js_interop) 'web_device_info_backend_web.dart';

/// 注册时采集设备信息（Android 走原生深度采集，Web 走浏览器指纹），
/// 供服务端按设备指纹做每小时注册限流与风控记录。
class DeviceInfoService {
  DeviceInfoService._();

  static const MethodChannel _channel = MethodChannel(
    'com.liveroom.device_info',
  );

  static Future<Map<String, dynamic>> collect() async {
    final info = <String, dynamic>{};
    try {
      if (kIsWeb) {
        info.addAll(await WebDeviceInfoBackend.instance.collect());
        info['platform'] ??= 'web';
      } else if (Platform.isAndroid) {
        final native = await _channel.invokeMapMethod<String, dynamic>(
          'getDeviceInfo',
        );
        if (native != null) {
          native.forEach((key, value) {
            if (value != null) info[key] = value;
          });
        }
        info['platform'] ??= 'android';
        try {
          await DeviceSecurityService.instance.load();
          final appDeviceId = await DeviceSecurityService.instance
              .ensureDeviceId();
          if (appDeviceId != null && appDeviceId.isNotEmpty) {
            info['deviceId'] ??= appDeviceId;
          }
          final installationId = DeviceSecurityService.instance.installationId;
          if (installationId != null && installationId.isNotEmpty) {
            info['installationId'] ??= installationId;
          }
          final proofType = DeviceSecurityService.instance.proofType;
          if (proofType != null && proofType.isNotEmpty) {
            info['proofType'] ??= proofType;
          }
        } catch (_) {
          // Device security store may be unavailable; native info still applies.
        }
      } else {
        info['platform'] = Platform.operatingSystem;
      }
    } catch (_) {
      // 采集失败不阻塞注册，服务端会回退到 IP 维度限流。
    }
    info.putIfAbsent('platform', () => kIsWeb ? 'web' : 'unknown');
    info['appVersion'] ??= AppConfig.versionName;
    info['appVersionCode'] ??= AppConfig.versionCode;
    return info;
  }
}
