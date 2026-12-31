import 'package:flutter/material.dart';

import '../../core/app_config.dart';
import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../services/app_update_service.dart';

/// 设置页底部/顶部的小卡片：显示当前软件版本号，并提供「检查更新」按钮。
class AppUpdateCard extends StatefulWidget {
  const AppUpdateCard({super.key});

  @override
  State<AppUpdateCard> createState() => _AppUpdateCardState();
}

class _AppUpdateCardState extends State<AppUpdateCard> {
  bool _checking = false;

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      const service = AppUpdateService();
      final update = await service.checkForUpdate();
      if (!mounted) return;
      if (update == null) {
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('当前已是最新版本（v${AppConfig.versionName}）')),
          );
        return;
      }
      await _showUpdateDialog(service, update, messenger);
    } on ApiException catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger?.showSnackBar(const SnackBar(content: Text('检查更新失败，请稍后重试')));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _showUpdateDialog(
    AppUpdateService service,
    AppUpdateInfo update,
    ScaffoldMessengerState? messenger,
  ) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: !update.forceUpdate,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: Text(update.title.isEmpty ? '发现新版本' : update.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '最新版本 ${update.version} (${update.build})',
              key: const Key('settingsUpdateVersionLabel'),
              style: const TextStyle(color: Color(0xFFF5D06A), fontSize: 13),
            ),
            if (update.content.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                update.content,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ],
        ),
        actions: [
          if (!update.forceUpdate)
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('暂不更新'),
            ),
          TextButton(
            key: const Key('settingsUpdateNowButton'),
            onPressed: () async {
              if (dialogContext.mounted) Navigator.of(dialogContext).pop();
              final ok = await service.openDownloadPage(update.downloadUrl);
              if (ok) {
                messenger?.showSnackBar(
                  const SnackBar(content: Text('已打开浏览器，请下载安装新版本')),
                );
              } else {
                messenger?.showSnackBar(
                  SnackBar(
                    content: Text(
                      '无法打开下载页，请复制链接到浏览器打开：${update.downloadUrl}',
                    ),
                  ),
                );
              }
            },
            child: const Text('立即更新'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('settingsVersionCard'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1B2B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2B2B45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.system_update_alt,
              color: Color(0xFF9A9AB5), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  AppConfig.versionLabel,
                  key: const Key('settingsVersionText'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  '软件版本与更新',
                  style: TextStyle(color: Color(0xFF9A9AB5), fontSize: 10),
                ),
              ],
            ),
          ),
          GestureDetector(
            key: const Key('settingsCheckUpdateButton'),
            behavior: HitTestBehavior.opaque,
            onTap: _checking ? null : _check,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.accentBlue.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.accentBlue.withValues(alpha: 0.7),
                ),
              ),
              child: Text(
                _checking ? '检查中…' : '检查更新',
                style: const TextStyle(
                  color: Color(0xFF7FC4FF),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
