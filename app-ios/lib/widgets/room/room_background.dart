import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../models/enums.dart';
import '../../models/room_state.dart';
import 'cached_wallpaper_image.dart';
import 'pk_overlay.dart';
import 'hint_background.dart';
import 'playlist_background.dart';
import 'video_background.dart';

class RoomBackground extends StatelessWidget {
  const RoomBackground({
    super.key,
    required this.background,
    this.pkMode = PkMode.none,
    this.paused = false,
  });

  final BackgroundState background;

  /// 保留参数兼容调用方；对齐原版 1.1.55 不再裁剪/放大实时画面（pair_crop
  /// 会让采集画面被往上顶、人物变大）。
  final PkMode pkMode;

  /// 点击直播画面暂停/继续动态壁纸或轮播。
  final bool paused;

  @override
  Widget build(BuildContext context) {
    if (background.isPlaylist) {
      return SizedBox.expand(
        child: PlaylistBackground(
          items: background.playlist,
          paused: paused,
        ),
      );
    }
    final path = background.path;
    final isNetwork =
        path != null &&
        (path.startsWith('http://') || path.startsWith('https://'));
    final isWebBlob = kIsWeb && path != null && path.startsWith('blob:');
    if (background.kind == BackgroundKind.video && path != null && path.isNotEmpty) {
      if (!isNetwork && !isWebBlob && kIsWeb) return const HintBackground();
      // 网络视频：直播间采集流保持有声不循环；服务器动态壁纸静音循环。
      final captured = isNetwork && !background.loopMuted;
      final livePk = pkMode == PkMode.liveDouble || pkMode == PkMode.liveQuad;
      return SizedBox.expand(
        child: VideoBackground(
          path: path,
          muted: !isNetwork || background.loopMuted,
          pairTrim: false,
          pkLiveBarBottom: captured && livePk ? pkLiveBarBottom(context) : 0,
          pkFitWidth: captured && pkMode == PkMode.liveQuad,
          paused: paused,
          cacheRemote: isNetwork && background.loopMuted,
        ),
      );
    }
    if (background.kind == BackgroundKind.image && path != null && path.isNotEmpty) {
      if (isNetwork) {
        return CachedWallpaperImage(
          path: path,
          fit: BoxFit.cover,
          placeholder: const HintBackground(),
          errorFallback: const HintBackground(),
        );
      }
      if (isWebBlob) {
        return Image.network(
          path,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
          loadingBuilder: (_, child, progress) =>
              progress == null ? child : const HintBackground(),
          errorBuilder: (_, _, _) => const HintBackground(),
        );
      }
      if (kIsWeb) return const HintBackground();
      return Image.file(
        File(path),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, _, _) => const HintBackground(),
      );
    }
    return const HintBackground();
  }
}
