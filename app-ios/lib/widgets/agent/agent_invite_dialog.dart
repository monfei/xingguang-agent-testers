import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/app_config.dart';

/// 代理专属邀请二维码与分享文案弹窗。
Future<void> showAgentInviteDialog(
  BuildContext context, {
  required String inviteCode,
}) async {
  const primary = Color(0xFF16161F);
  const secondary = Color(0xFF8A8A99);
  const accent = Color(0xFF6C4DF6);
  final link = '${AppConfig.apiBaseUrl}/?invite=$inviteCode';
  final shareText =
      '【极光之恋】注册请填写邀请码：$inviteCode，开通SVIP更优惠！下载：${AppConfig.apiBaseUrl}';

  void snack(String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: Colors.white,
      title: const Text(
        '邀请二维码',
        style: TextStyle(color: primary, fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFECECF2)),
              ),
              child: QrImageView(
                key: const Key('agentInviteQr'),
                data: link,
                size: 190,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 10),
            SelectableText(
              '邀请码：$inviteCode',
              style: const TextStyle(
                color: primary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              '好友注册时填写邀请码即可绑定为您客户',
              textAlign: TextAlign.center,
              style: TextStyle(color: secondary, fontSize: 11),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('agentInviteCopyCodeButton'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: inviteCode));
            snack('邀请码已复制');
          },
          child: const Text('复制邀请码', style: TextStyle(color: accent)),
        ),
        TextButton(
          key: const Key('agentInviteCopyShareButton'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: shareText));
            snack('分享文案已复制');
          },
          child: const Text('复制分享文案', style: TextStyle(color: accent)),
        ),
        TextButton(
          key: const Key('agentInviteCloseButton'),
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('关闭', style: TextStyle(color: secondary)),
        ),
      ],
    ),
  );
}
