import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/enums.dart';

class IconChannelException implements Exception {
  final String message;

  const IconChannelException(this.message);

  @override
  String toString() => message;
}

class IconChannel {
  const IconChannel();

  static const MethodChannel channel = MethodChannel('com.liveroom.app_icon');

  Future<AppIconVariant> getCurrentAppIcon() async {
    try {
      final value = await channel.invokeMethod<String>('getCurrentAppIcon');
      return value == 'dylogo'
          ? AppIconVariant.dylogo
          : AppIconVariant.defaultIcon;
    } on MissingPluginException {
      return AppIconVariant.defaultIcon;
    } on PlatformException {
      return AppIconVariant.defaultIcon;
    }
  }

  Future<void> setAppIcon(AppIconVariant variant) async {
    if (kIsWeb) {
      throw const IconChannelException('网页版不支持修改图标');
    }
    try {
      await channel.invokeMethod<void>(
        'setAppIcon',
        variant == AppIconVariant.dylogo ? 'dylogo' : 'default',
      );
    } on MissingPluginException {
      throw const IconChannelException('当前设备不支持修改图标');
    } on PlatformException catch (e) {
      throw IconChannelException(e.message ?? '图标切换失败');
    }
  }
}
