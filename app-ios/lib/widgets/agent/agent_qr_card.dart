import 'package:flutter/material.dart';

import '../../core/app_config.dart';

/// 代理页「我的微信码」卡片：上传/展示/放大预览微信二维码。
class AgentQrCard extends StatelessWidget {
  const AgentQrCard({
    super.key,
    required this.qrUrl,
    required this.uploading,
    required this.onUpload,
  });

  final String qrUrl;
  final bool uploading;
  final VoidCallback onUpload;

  static const Color _textPrimary = Color(0xFF16161F);
  static const Color _textSecondary = Color(0xFF8A8A99);
  static const Color _border = Color(0xFFECECF2);
  static const Color _pageBg = Color(0xFFF6F6FA);
  static const Color _accent = Color(0xFF6C4DF6);

  static String resolveQrUrl(String url) =>
      url.startsWith('http') ? url : '${AppConfig.apiBaseUrl}$url';

  void _showPreview(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('agentWechatQrPreviewDialog'),
        backgroundColor: Colors.white,
        title: const Text(
          '我的微信码',
          style: TextStyle(
            color: _textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: SizedBox(
          width: 280,
          child: Image.network(
            resolveQrUrl(qrUrl),
            key: const Key('agentWechatQrPreviewImage'),
            width: 260,
            height: 260,
            fit: BoxFit.contain,
            loadingBuilder: (_, child, progress) => progress == null
                ? child
                : Container(
                    width: 260,
                    height: 260,
                    color: _pageBg,
                    alignment: Alignment.center,
                    child: const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _accent,
                      ),
                    ),
                  ),
            errorBuilder: (_, _, _) => Container(
              width: 260,
              height: 260,
              color: _pageBg,
              alignment: Alignment.center,
              child: const Icon(Icons.broken_image_outlined, color: _textSecondary),
            ),
          ),
        ),
        actions: [
          TextButton(
            key: const Key('agentWechatQrPreviewCloseButton'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Widget _imagePlaceholder() => Container(
        width: 180,
        height: 180,
        color: _pageBg,
        alignment: Alignment.center,
        child: const Icon(Icons.broken_image_outlined, color: _textSecondary),
      );

  @override
  Widget build(BuildContext context) {
    final hasQr = qrUrl.isNotEmpty;
    return Container(
      key: const Key('agentWechatQrCard'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.qr_code_2, color: _accent, size: 18),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  '我的微信码',
                  style: TextStyle(
                    color: _textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                key: const Key('agentWechatQrUploadButton'),
                onPressed: uploading ? null : onUpload,
                child: uploading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        hasQr ? '更换' : '上传',
                        style: const TextStyle(color: _accent, fontSize: 12),
                      ),
              ),
            ],
          ),
          if (!hasQr)
            GestureDetector(
              key: const Key('agentWechatQrPlaceholder'),
              behavior: HitTestBehavior.opaque,
              onTap: uploading ? null : onUpload,
              child: Container(
                height: 120,
                decoration: BoxDecoration(
                  color: _pageBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _border),
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.add_photo_alternate_outlined,
                      color: _accent,
                      size: 28,
                    ),
                    SizedBox(height: 6),
                    Text(
                      '点击上传微信码',
                      style: TextStyle(color: _textPrimary, fontSize: 13),
                    ),
                    SizedBox(height: 4),
                    Text(
                      '上传您的微信二维码，用户联系您时可在聊天页扫码添加',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _textSecondary, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
            )
          else
            Column(
              children: [
                GestureDetector(
                  key: const Key('agentWechatQrPreviewButton'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _showPreview(context),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      resolveQrUrl(qrUrl),
                      key: const Key('agentWechatQrImage'),
                      width: 180,
                      height: 180,
                      fit: BoxFit.contain,
                      loadingBuilder: (_, child, progress) => progress == null
                          ? child
                          : Container(
                              width: 180,
                              height: 180,
                              color: _pageBg,
                              alignment: Alignment.center,
                              child: const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: _accent,
                                ),
                              ),
                            ),
                      errorBuilder: (_, _, _) => _imagePlaceholder(),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  '点击图片可放大 · 用户通过您的邀请码注册后，联系您时可看到此微信码',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _textSecondary, fontSize: 10.5),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
