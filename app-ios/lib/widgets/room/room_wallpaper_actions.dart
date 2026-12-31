import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/enums.dart';
import '../../models/room_state.dart';
import '../../services/media_service.dart';
import '../../services/wallpaper_service.dart';
import '../../state/room_controller.dart';
import '../../state/session_controller.dart';
import '../console/console_widgets.dart';
import '../console/wallpaper_picker.dart';

/// 直播间壁纸设置程序（同一份 UI，两个入口）：
/// 1) 控制台「1. 直播间壁纸」卡片内嵌；
/// 2) 直播间点击默认壁纸 → 弹窗确认「更改壁纸」→ 底部弹层内嵌。
///
/// 功能：从服务器下载（壁纸库单张/3-5 张轮播）、从相册选择（图片/视频）、
/// 恢复默认背景。仅 SVIP 会员可设置壁纸。
class RoomWallpaperActions extends StatelessWidget {
  const RoomWallpaperActions({super.key, required this.controller});

  final RoomController controller;

  /// 切换/恢复壁纸时同时清除主播当前造型标签（如“予你红妆”），
  /// 避免换壁纸后画面上仍残留旧的造型图标。
  void _applyBackground(RoomState Function(RoomState)? build) {
    controller.update((s) {
      final next = build == null
          ? s.copyWith(background: const BackgroundState())
          : build(s);
      return next.copyWith(
        anchor: next.anchor.copyWith(outfitName: null, outfitAsset: null),
      );
    });
  }

  bool _requireSvipForWallpaper(BuildContext context) {
    final isSvip = context.read<SessionController>().isSvipActive;
    if (!isSvip) {
      showConsoleSnack(context, '仅 SVIP 会员可设置壁纸，请先开通 SVIP');
      return false;
    }
    return true;
  }

  void _resetBackground(BuildContext context) {
    _applyBackground(null);
    showConsoleSnack(context, '已恢复默认背景');
  }

  /// 原版“方式一：从相册中选择视频或图片”：同一个入口可选视频或图片。
  Future<void> _pickMedia(BuildContext context) async {
    if (!_requireSvipForWallpaper(context)) return;
    try {
      final media = context.read<MediaService>();
      final path = await media.pickMedia();
      if (path == null) return;
      final isVideo = media.pickedMediaIsVideo(path);
      _applyBackground(
        (s) => s.copyWith(
          background: BackgroundState(
            kind: isVideo ? BackgroundKind.video : BackgroundKind.image,
            path: path,
          ),
        ),
      );
      if (context.mounted) {
        showConsoleSnack(context, isVideo ? '背景视频已替换' : '背景图片已替换');
      }
    } on MediaException catch (e) {
      if (context.mounted) showConsoleSnack(context, e.message);
    }
  }

  /// 从服务器壁纸库选择壁纸：单张设为壁纸，或 3-5 个设为轮播壁纸。
  Future<void> _pickServerWallpaper(BuildContext context) async {
    if (!_requireSvipForWallpaper(context)) return;
    final result = await showWallpaperPicker(context);
    if (result == null || result.items.isEmpty || !context.mounted) return;
    final selectedItems = result.items;
    final media = [
      for (final item in selectedItems)
        BackgroundMedia(
          kind: item.isVideo ? BackgroundKind.video : BackgroundKind.image,
          path: item.url,
          loopMuted: item.isVideo,
        ),
    ];
    final first = media.first;
    _applyBackground(
      (s) => s.copyWith(
        background: BackgroundState(
          kind: first.kind,
          path: first.path,
          loopMuted: first.loopMuted,
          playlist: result.isPlaylist ? media : const [],
        ),
      ),
    );
    final token = context.read<SessionController>().token;
    if (token != null && token.isNotEmpty) {
      final service = context.read<WallpaperService>();
      for (final item in selectedItems) {
        // 后台统计每张壁纸的使用人数，失败不影响壁纸设置。
        unawaited(service.recordUse(item.id, token: token).catchError((_) {}));
      }
    }
    if (context.mounted) {
      showConsoleSnack(
        context,
        result.isPlaylist
            ? '已设为轮播壁纸（${selectedItems.length}个）'
            : '已设为壁纸：${selectedItems.first.name}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: ConsoleActionButton(
                key: const Key('serverWallpaperButton'),
                label: '从服务器下载',
                icon: const Icon(
                  Icons.cloud_download_outlined,
                  color: Color(0xFFB79CFF),
                  size: 20,
                ),
                background: AppColors.cardInner,
                borderColor: const Color(0xFF2A3768),
                height: 50,
                onTap: () => _pickServerWallpaper(context),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ConsoleActionButton(
                key: const Key('pickMediaButton'),
                label: '从相册选择',
                icon: const Icon(
                  Icons.photo_library_outlined,
                  color: Color(0xFF4DA3FF),
                  size: 20,
                ),
                background: AppColors.cardInner,
                borderColor: const Color(0xFF2A3768),
                height: 50,
                onTap: () => _pickMedia(context),
              ),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: const Key('resetBackgroundButton'),
            onPressed: () => _resetBackground(context),
            child: const Text(
              '恢复默认背景',
              style: TextStyle(color: Color(0xFF6FB4FF), fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }
}

/// 直播间点击壁纸后的入口：弹出底部弹层，内嵌与「控制台 1. 直播间壁纸」
/// 完全相同的壁纸设置程序（同一份 [RoomWallpaperActions]）。
Future<void> showRoomWallpaperSheet(
  BuildContext context, {
  required RoomController controller,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black54,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Container(
        key: const Key('roomWallpaperSheet'),
        margin: const EdgeInsets.symmetric(horizontal: 10),
        padding: EdgeInsets.fromLTRB(
          14,
          12,
          14,
          10 + MediaQuery.paddingOf(sheetContext).bottom,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFF11142A),
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Text(
                  '直播间壁纸',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  key: const Key('roomWallpaperSheetClose'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(sheetContext).maybePop(),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.close, color: Colors.white70, size: 20),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            RoomWallpaperActions(controller: controller),
          ],
        ),
      ),
    ),
  );
}
