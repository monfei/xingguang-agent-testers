import 'package:flutter/services.dart';

/// 调用原生通知栏显示新客服消息提醒（失败时静默忽略，不影响聊天）。
class ChatNotify {
  ChatNotify._();

  static const MethodChannel _channel = MethodChannel('xingguang/chat_notify');

  static Future<void> show({
    required String title,
    required String body,
    int? id,
  }) async {
    try {
      await _channel.invokeMethod('notify', {
        'title': title,
        'body': body,
        'id': id ?? DateTime.now().millisecondsSinceEpoch.remainder(1 << 31),
      });
    } catch (_) {
      // 测试环境或未实现通道时忽略。
    }
  }
}
