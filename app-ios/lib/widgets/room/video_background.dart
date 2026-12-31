import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../services/capture_log_service.dart';
import '../../services/pair_crop.dart';
import '../../services/wallpaper_cache.dart';
import '../../services/web_live_video_stub.dart'
    if (dart.library.js_interop) '../../services/web_live_video_web.dart';
import 'hint_background.dart';

bool _isRemoteVideoPath(String path) =>
    path.startsWith('http://') ||
    path.startsWith('https://') ||
    (kIsWeb && path.startsWith('blob:'));

/// Video used as the live-room background.
///
/// Local/asset background clips loop muted; captured live streams (network
/// URLs from Douyin capture) play with sound and do not loop, matching the
/// original app's live background behaviour.
class VideoBackground extends StatefulWidget {
  const VideoBackground({
    super.key,
    required this.path,
    this.asset = false,
    this.fit = BoxFit.cover,
    this.fallback,
    this.muted = true,
    this.pairTrim = false,
    this.pkLiveBarBottom = 0,
    this.pkFitWidth = false,
    this.paused = false,
    this.cacheRemote = false,
  });

  final String path;
  final bool asset;
  final BoxFit fit;
  final Widget? fallback;
  final bool muted;

  /// 双人PK模式：按原版 v1.1.71 pair_crop 规则裁掉顶部空白区域。
  final bool pairTrim;

  /// 双人/四人 PK 模式：血条底部位置（dp）。>0 时把采集视频整体下移，
  /// 让画面正好从血条下方开始（对齐 1.1.55：视频不再向上顶到血条后面）。
  final double pkLiveBarBottom;

  /// 四人PK 模式：与抖音一致按屏宽适配（BoxFit.fitWidth），视频更小更靠上，
  /// 画面底部停在弹幕层上方，避免弹幕遮挡四宫格视频。
  final bool pkFitWidth;

  /// 点击直播画面暂停/继续播放。
  final bool paused;

  /// 网络视频是否先完整下载到本地壁纸缓存（服务器壁纸为 true，直播采集流为 false）。
  final bool cacheRemote;

  @override
  State<VideoBackground> createState() => _VideoBackgroundState();
}

class _VideoBackgroundState extends State<VideoBackground> {
  VideoPlayerController? _controller;
  bool _failed = false;
  bool _errorLogged = false;
  bool _wasBuffering = false;
  Timer? _stallWatchdog;
  DateTime? _lastStallLogAt;
  int _generation = 0;

  bool get _isCapturedLiveStream =>
      kIsWeb == false &&
      !widget.asset &&
      _isRemoteVideoPath(widget.path) &&
      !widget.cacheRemote;

  Future<void> _logLive(
    String stage,
    String message, {
    String level = 'error',
    Map<String, dynamic>? detail,
  }) {
    if (!_isCapturedLiveStream) return Future<void>.value();
    return CaptureLogService.instance.log(
      stage,
      message,
      level: level,
      detail: {
        'url': CaptureLogService.safeUrl(widget.path),
        ...?detail,
      },
    );
  }

  void _stopStallWatchdog() {
    _stallWatchdog?.cancel();
    _stallWatchdog = null;
  }

  void _startStallWatchdog() {
    _stopStallWatchdog();
    if (!_isCapturedLiveStream) return;
    var lastPosition = _controller?.value.position ?? Duration.zero;
    var lastAdvance = DateTime.now();
    _stallWatchdog = Timer.periodic(const Duration(seconds: 1), (_) {
      final controller = _controller;
      if (!mounted || controller == null || widget.paused) return;
      final value = controller.value;
      if (!value.isInitialized || value.hasError) return;
      final position = value.position;
      if (position != lastPosition) {
        lastPosition = position;
        lastAdvance = DateTime.now();
        return;
      }
      final stalledFor = DateTime.now().difference(lastAdvance);
      if (stalledFor < const Duration(seconds: 6)) return;
      final now = DateTime.now();
      if (_lastStallLogAt != null &&
          now.difference(_lastStallLogAt!) < const Duration(seconds: 15)) {
        return;
      }
      _lastStallLogAt = now;
      unawaited(_logLive(
        'stream_stall',
        '直播画面停顿（播放位置未前进）',
        level: 'warn',
        detail: {
          'positionMs': position.inMilliseconds,
          'isBuffering': value.isBuffering,
          'stalledMs': stalledFor.inMilliseconds,
        },
      ));
    });
  }

  void _onControllerValue() {
    final controller = _controller;
    if (!mounted || controller == null) return;
    final value = controller.value;
    if (value.isBuffering && !_wasBuffering) {
      _wasBuffering = true;
      unawaited(_logLive(
        'stream_buffering',
        '直播画面缓冲中',
        level: 'warn',
        detail: {'positionMs': value.position.inMilliseconds},
      ));
    } else if (!value.isBuffering && _wasBuffering) {
      _wasBuffering = false;
    }
    if (value.hasError && !_errorLogged) {
      _errorLogged = true;
      unawaited(_logLive(
        'stream_play_error',
        value.errorDescription ?? '直播画面播放出错',
        detail: {
          'positionMs': value.position.inMilliseconds,
          'isBuffering': value.isBuffering,
        },
      ));
    }
  }

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didUpdateWidget(covariant VideoBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path ||
        oldWidget.asset != widget.asset ||
        oldWidget.muted != widget.muted ||
        oldWidget.pairTrim != widget.pairTrim) {
      _failed = false;
      _init();
    } else if (oldWidget.paused != widget.paused) {
      _applyPaused();
    }
  }

  Future<void> _applyPaused() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      if (widget.paused) {
        await controller.pause();
      } else {
        await controller.play();
      }
    } catch (_) {
      // Playback control failures are non-fatal.
    }
  }

  Future<void> _disposeOldController(VideoPlayerController old) async {
    try {
      await old.pause().timeout(const Duration(seconds: 1));
    } catch (_) {
      // Ignore pause errors/timeouts of the old controller.
    }
    try {
      await old.dispose().timeout(const Duration(seconds: 2));
    } catch (_) {
      // Controller may already be disposed or stuck; never block new playback.
    }
  }

  Future<void> _disposeController() async {
    _stopStallWatchdog();
    final old = _controller;
    _controller = null;
    if (old != null) {
      try {
        old.removeListener(_onControllerValue);
      } catch (_) {
        // Already removed/disposed.
      }
      // 不阻塞新直播流初始化：旧画面卡住时 pause/dispose 可能很久，曾在首次
      // 采集时把新流初始化卡住，表现为“采集两次第二次才出视频”。
      unawaited(_disposeOldController(old));
    }
  }

  Future<void> _init() async {
    final generation = ++_generation;
    _stopStallWatchdog();
    _errorLogged = false;
    _wasBuffering = false;
    await _disposeController();
    if (!mounted || generation != _generation) return;

    final path = widget.path;
    final isNetwork = !widget.asset && _isRemoteVideoPath(path);
    if (kIsWeb && !widget.asset && isWebLiveStreamUrl(path)) {
      // HLS/FLV live streams are played by the web platform-view player.
      return;
    }
    if (kIsWeb && !widget.asset && !isNetwork) {
      setState(() => _failed = true);
      return;
    }

    final started = DateTime.now();
    unawaited(_logLive(
      'stream_play_start',
      '开始播放直播画面',
      level: 'info',
      detail: {
        'muted': widget.muted,
        'pairTrim': widget.pairTrim,
      },
    ));
    VideoPlayerController? controller;
    try {
      if (widget.asset) {
        controller = VideoPlayerController.asset(path);
      } else if (isNetwork) {
        File? cached;
        if (widget.cacheRemote) {
          try {
            cached = await WallpaperCache.obtain(path);
          } catch (_) {
            cached = null;
          }
          if (!mounted || generation != _generation) return;
        }
        controller = cached != null
            ? VideoPlayerController.file(
                cached,
                videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
              )
            : VideoPlayerController.networkUrl(
                Uri.parse(path),
                videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
              );
      } else {
        controller = VideoPlayerController.file(File(path));
      }
      await controller.initialize().timeout(const Duration(seconds: 20));
      if (!mounted || generation != _generation) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(widget.muted);
      await controller.setVolume(widget.muted ? 0 : 1);
      await controller.play();
      if (widget.paused) await controller.pause();
      if (!mounted || generation != _generation) {
        await controller.dispose();
        return;
      }
      _controller = controller;
      controller.addListener(_onControllerValue);
      final size = controller.value.size;
      unawaited(_logLive(
        'stream_playing',
        '直播画面已开始播放',
        level: 'info',
        detail: {
          'elapsedMs': DateTime.now().difference(started).inMilliseconds,
          'width': size.width.round(),
          'height': size.height.round(),
        },
      ));
      _startStallWatchdog();
      setState(() {});
    } catch (e) {
      unawaited(_logLive(
        'stream_play_failed',
        e is TimeoutException ? '直播画面加载超时' : '直播画面播放失败',
        detail: {
          'elapsedMs': DateTime.now().difference(started).inMilliseconds,
          'error': e.toString(),
          'timeout': e is TimeoutException,
        },
      ));
      try {
        controller?.removeListener(_onControllerValue);
        await controller?.dispose();
      } catch (_) {
        // Ignore disposal errors of a failed controller.
      }
      if (mounted && generation == _generation) {
        setState(() => _failed = true);
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    _stopStallWatchdog();
    final controller = _controller;
    _controller = null;
    controller?.removeListener(_onControllerValue);
    controller?.dispose();
    super.dispose();
  }

  /// 游戏直播（横屏流）整幅等比显示，对齐抖音游戏直播间：
  /// 画面铺满屏宽、在屏幕上方（顶部约屏高 17.7%）显示，上下深色留白、不裁切。
  Widget _buildLandscapeLive(
    BuildContext context,
    VideoPlayerController controller,
    Size size,
    double aspect,
  ) {
    final media = MediaQuery.sizeOf(context);
    final bandHeight = media.width / aspect;
    final top = media.height * 0.1774;
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xFF161822)),
        Positioned(
          left: 0,
          right: 0,
          top: top,
          height: bandHeight,
          child: ClipRect(
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: VideoPlayer(controller),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb && !widget.asset && isWebLiveStreamUrl(widget.path)) {
      return buildWebLiveVideo(
        url: widget.path,
        muted: widget.muted,
        paused: widget.paused,
        pairTrim: widget.pairTrim,
      );
    }
    final controller = _controller;
    if (_failed || controller == null || !controller.value.isInitialized) {
      return widget.fallback ?? const HintBackground();
    }
    final size = controller.value.size;
    // 游戏/横屏直播（对齐抖音实测）：横屏采集流整幅画面按原比例铺满屏宽，
    // 显示在屏幕上方（顶部约屏高 17.7%，主播信息下方），上下以深色底留白、不裁切；
    // 竖屏直播仍按原 cover 铺满全屏。
    final liveAspect = size.height > 0 ? size.width / size.height : 0.0;
    if (_isCapturedLiveStream && liveAspect > 1.05) {
      return _buildLandscapeLive(context, controller, size, liveAspect);
    }
    final content = ClipRect(
      child: FittedBox(
        fit: widget.fit,
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: VideoPlayer(controller),
        ),
      ),
    );
    final trim = widget.pairTrim
        ? pairCropTopFraction(size.width, size.height)
        : 0.0;
    if (widget.pkLiveBarBottom > 0) {
      // 抖音双人/四人 PK 采集流本身带顶部深色空白带（实测约占画面高度 18.92%，
      // 与 1.1.55 的 pair_crop 采样顶部空白带结果一致），BoxFit.cover 竖向铺满后
      // 画面内容顶部位于 屏高 * 0.1892。把视频整体下移，使内容顶部正好贴住血条下沿。
      const double pkStreamContentTopFraction = 0.1892;
      // 血条下沿与视频内容顶部之间多压 3dp（重叠在血条下方，血条在上层绘制），
      // 避免亚像素取整在血条与视频之间露出 1~2px 的深色背景缝（看起来像黑边）。
      const double pkVideoBarOverlap = 3.0;
      if (widget.pkFitWidth) {
        // 四人PK（对齐抖音）：9:16 采集流顶部约 18.92% 为深色空白带，中间约
        // 49.5% 为 2x2 四宫格画面带，底部为深色留白。按屏宽适配（不放大裁切）
        // 后四宫格高度约为 cover 方式的 80%，顶部贴住血条下沿，底部落在弹幕层
        // 上方；原始深色空白带与直播间 PK 底色一致，作为弹幕区域背景。
        final aspect = size.width / size.height;
        if ((aspect - 9 / 16).abs() < 0.03) {
          final mediaWidth = MediaQuery.sizeOf(context).width;
          final displayedRawHeight = mediaWidth / aspect;
          final rawTop = widget.pkLiveBarBottom -
              pkVideoBarOverlap -
              displayedRawHeight * pkStreamContentTopFraction;
          final fitWidth = ClipRect(
            child: FittedBox(
              fit: BoxFit.fitWidth,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: VideoPlayer(controller),
              ),
            ),
          );
          return ClipRect(
            child: Transform.translate(
              offset: Offset(0, rawTop),
              child: fitWidth,
            ),
          );
        }
      }
      final mediaHeight = MediaQuery.sizeOf(context).height;
      final bakedTop = mediaHeight * pkStreamContentTopFraction;
      final shift =
          math.max(0.0, widget.pkLiveBarBottom - pkVideoBarOverlap - bakedTop);
      if (shift > 0) {
        return ClipRect(
          child: Transform.translate(
            offset: Offset(0, shift),
            child: content,
          ),
        );
      }
    }
    if (trim <= 0 || trim >= 1) return content;
    // 裁掉顶部 trim 比例：内容放大 1/(1-trim) 并底部对齐，顶部被 ClipRect 裁掉。
    return ClipRect(
      child: Transform.scale(
        scale: 1 / (1 - trim),
        alignment: Alignment.bottomCenter,
        child: content,
      ),
    );
  }
}
