import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../models/enums.dart';
import '../../models/room_state.dart';
import '../../services/wallpaper_cache.dart';
import 'cached_wallpaper_image.dart';
import 'hint_background.dart';

/// 轮播壁纸播放器：3-5 个图片/视频依次循环播放。
/// - 切换时淡入，播放结束前淡出；
/// - 静态壁纸每张展示 5 秒（含 0.6 秒淡入/淡出）；
/// - 视频播放一遍后切到下一个，最后一个播完回到第一个；
/// - [paused] 为 true 时暂停当前视频/轮播计时，恢复后继续播放。
class PlaylistBackground extends StatefulWidget {
  const PlaylistBackground({
    super.key,
    required this.items,
    this.paused = false,
  });

  final List<BackgroundMedia> items;
  final bool paused;

  @override
  State<PlaylistBackground> createState() => _PlaylistBackgroundState();
}

class _PlaylistBackgroundState extends State<PlaylistBackground>
    with SingleTickerProviderStateMixin {
  static const Duration fadeDuration = Duration(milliseconds: 600);
  static const Duration imageDuration = Duration(seconds: 5);

  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: fadeDuration,
    value: 0,
  );

  int _index = 0;
  int _generation = 0;
  int _consecutiveFailures = 0;
  VideoPlayerController? _controller;
  Timer? _imageTimer;
  Duration _imageRemaining = imageDuration - fadeDuration;
  DateTime? _imageDeadline;
  bool _failed = false;
  bool _ending = false;
  bool _pendingFadeOut = false;
  bool _pendingAdvance = false;

  @override
  void initState() {
    super.initState();
    _loadCurrent();
  }

  @override
  void didUpdateWidget(covariant PlaylistBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldKey = oldWidget.items
        .map((e) => '${e.kind.name}:${e.path}:${e.loopMuted ? 1 : 0}')
        .join('|');
    final newKey = widget.items
        .map((e) => '${e.kind.name}:${e.path}:${e.loopMuted ? 1 : 0}')
        .join('|');
    if (oldKey != newKey) {
      _index = 0;
      _loadCurrent();
      return;
    }
    if (oldWidget.paused != widget.paused) {
      _applyPaused();
    }
  }

  Future<void> _disposeController() async {
    final old = _controller;
    _controller = null;
    if (old != null) {
      old.removeListener(_onVideoChanged);
      try {
        await old.pause();
        await old.dispose();
      } catch (_) {
        // Controller may already be disposed.
      }
    }
  }

  void _cancelImageTimer() {
    _imageTimer?.cancel();
    _imageTimer = null;
  }

  /// 视频播放控制器：网络视频先完整下载到本地壁纸缓存文件再播放，
  /// 缓存失败时回退在线流播放。
  Future<VideoPlayerController?> _createVideoController(
    BackgroundMedia item,
  ) async {
    final path = item.path;
    if (WallpaperCache.isRemoteUrl(path)) {
      try {
        final cached = await WallpaperCache.obtain(path);
        return VideoPlayerController.file(cached);
      } catch (_) {
        return VideoPlayerController.networkUrl(Uri.parse(path));
      }
    }
    if (kIsWeb) return null;
    return VideoPlayerController.file(File(path));
  }

  Future<void> _loadCurrent() async {
    final generation = ++_generation;
    _fade.stop();
    _fade.value = 0;
    _cancelImageTimer();
    _failed = false;
    _ending = false;
    _pendingFadeOut = false;
    _pendingAdvance = false;
    await _disposeController();
    if (!mounted || generation != _generation) return;

    final items = widget.items;
    if (items.isEmpty) {
      if (mounted) setState(() {});
      return;
    }
    if (_index < 0 || _index >= items.length) _index = 0;
    final item = items[_index];
    if (item.kind != BackgroundKind.video) {
      _consecutiveFailures = 0;
      _imageRemaining = imageDuration - fadeDuration;
      if (_imageRemaining.isNegative) _imageRemaining = Duration.zero;
      if (!mounted || generation != _generation) return;
      setState(() {});
      _fade.forward(from: 0);
      if (widget.paused) {
        _pendingFadeOut = _imageRemaining == Duration.zero;
      } else {
        _scheduleImageFadeOut(_imageRemaining);
      }
      return;
    }

    VideoPlayerController? controller;
    try {
      controller = await _createVideoController(item);
      if (!mounted || generation != _generation) {
        try {
          await controller?.dispose();
        } catch (_) {
          // Ignore disposal errors.
        }
        return;
      }
      if (controller == null) {
        throw StateError('unsupported video');
      }
      await controller.initialize();
      if (!mounted || generation != _generation) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(false);
      await controller.setVolume(0);
      controller.addListener(_onVideoChanged);
      _controller = controller;
      _consecutiveFailures = 0;
      _failed = false;
      setState(() {});
      await controller.play();
      if (widget.paused) await controller.pause();
      if (!mounted || generation != _generation) return;
      _fade.forward(from: 0);
    } catch (_) {
      try {
        await controller?.dispose();
      } catch (_) {
        // Ignore disposal failure of broken controller.
      }
      if (!mounted || generation != _generation) return;
      _failed = true;
      _handleFailure();
    }
  }

  void _scheduleImageFadeOut(Duration delay) {
    _cancelImageTimer();
    final safeDelay = delay.isNegative ? Duration.zero : delay;
    _imageDeadline = DateTime.now().add(safeDelay);
    _imageRemaining = safeDelay;
    _imageTimer = Timer(safeDelay, () {
      _imageTimer = null;
      if (!mounted) return;
      if (widget.paused) {
        _imageRemaining = Duration.zero;
        _pendingFadeOut = true;
        return;
      }
      _beginFadeOut();
    });
  }

  void _onVideoChanged() {
    final controller = _controller;
    if (controller == null || _ending) return;
    final value = controller.value;
    if (value.hasError) {
      _handleFailure();
      return;
    }
    if (!value.isInitialized) return;
    if (value.isCompleted) {
      _beginFadeOut();
      return;
    }
    if (value.duration > Duration.zero) {
      final remaining = value.duration - value.position;
      if (remaining <= fadeDuration) {
        _beginFadeOut();
      }
    }
  }

  void _handleFailure() {
    if (!mounted) return;
    _consecutiveFailures++;
    if (widget.items.length > 1 &&
        _consecutiveFailures < widget.items.length) {
      _index = (_index + 1) % widget.items.length;
      unawaited(_loadCurrent());
      return;
    }
    _failed = true;
    setState(() {});
  }

  Future<void> _beginFadeOut() async {
    if (_ending) return;
    _ending = true;
    _pendingFadeOut = false;
    _cancelImageTimer();
    // 淡出期间视频继续播放到结尾，不冻结在淡出起点。
    try {
      await _fade.animateBack(0, duration: fadeDuration);
    } catch (_) {
      // Animation may be cancelled by dispose/reload.
    }
    if (!mounted) return;
    if (widget.paused) {
      _pendingAdvance = true;
      return;
    }
    _advance();
  }

  void _advance() {
    if (!mounted) return;
    final items = widget.items;
    if (items.isEmpty) return;
    _index = (_index + 1) % items.length;
    unawaited(_loadCurrent());
  }

  void _applyPaused() {
    if (widget.paused) {
      if (_imageTimer != null) {
        final deadline = _imageDeadline;
        final remaining = deadline == null
            ? Duration.zero
            : deadline.difference(DateTime.now());
        _imageRemaining = remaining.isNegative ? Duration.zero : remaining;
        _cancelImageTimer();
      }
      final controller = _controller;
      if (controller != null && controller.value.isInitialized) {
        unawaited(controller.pause());
      }
      return;
    }

    // 恢复播放。
    if (_pendingAdvance) {
      _pendingAdvance = false;
      _advance();
      return;
    }
    final item = widget.items.isEmpty
        ? null
        : widget.items[_index.clamp(0, widget.items.length - 1)];
    if (item == null) return;
    if (item.kind == BackgroundKind.video) {
      final controller = _controller;
      if (controller != null && controller.value.isInitialized) {
        unawaited(controller.play());
      }
    } else if (!_ending) {
      if (_pendingFadeOut || _imageRemaining == Duration.zero) {
        _pendingFadeOut = false;
        _beginFadeOut();
      } else if (_imageTimer == null) {
        _scheduleImageFadeOut(_imageRemaining);
      }
    }
  }

  Widget _buildImage(BackgroundMedia item) {
    return CachedWallpaperImage(
      path: item.path,
      fit: BoxFit.cover,
      placeholder: const HintBackground(),
      errorFallback: const HintBackground(),
    );
  }

  Widget _buildVideo() {
    final controller = _controller;
    if (_failed || controller == null || !controller.value.isInitialized) {
      return const HintBackground();
    }
    final size = controller.value.size;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: VideoPlayer(controller),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _generation++;
    _cancelImageTimer();
    final controller = _controller;
    _controller = null;
    controller?.removeListener(_onVideoChanged);
    controller?.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const HintBackground();
    final item = items[_index.clamp(0, items.length - 1)];
    if (item.kind == BackgroundKind.video) {
      final controller = _controller;
      if (_failed ||
          controller == null ||
          !controller.value.isInitialized) {
        return const HintBackground();
      }
    }
    return FadeTransition(
      key: Key('playlistBackgroundItem_${_index}_${item.path}'),
      opacity: _fade,
      child: SizedBox.expand(
        child: item.kind == BackgroundKind.video
            ? _buildVideo()
            : _buildImage(item),
      ),
    );
  }
}
