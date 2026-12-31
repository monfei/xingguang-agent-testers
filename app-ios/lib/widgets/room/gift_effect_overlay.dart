import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../models/gift.dart';
import '../../services/capture_log_service.dart';
import '../../services/gift_controller.dart';
import '../../services/gift_video_cache.dart';
import 'gift_effect_web_stub.dart'
    if (dart.library.js_interop) 'gift_effect_web.dart';

/// Full-screen gift effect layer. Plays the gift's packed alpha effect video
/// through `shaders/gift.frag` (original v1.1.60 rendering). Non-video gifts
/// (e.g. 小心心) never create an effect; the sender banner is rendered by
/// [GiftBannerOverlay] in the room instead.
class GiftEffectOverlay extends StatelessWidget {
  const GiftEffectOverlay({super.key, required this.controller});

  final GiftController controller;

  @override
  Widget build(BuildContext context) {
    final effect = controller.effect;
    if (effect == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: KeyedSubtree(
        key: ValueKey(effect.id),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (effect.videoUrl != null)
              _GiftEffectVideo(
                effect: effect,
                onFinished: () => controller.dismissEffect(effect.id),
              )
            else
              const SizedBox.shrink(),
          ],
        ),
      ),
    );
  }
}

/// Loads and caches the original `shaders/gift.frag` fragment program.
class _GiftShader {
  static Future<ui.FragmentProgram?>? _future;

  static Future<ui.FragmentProgram?> load() {
    return _future ??= () async {
      try {
        return await ui.FragmentProgram.fromAsset('shaders/gift.frag');
      } catch (_) {
        return null;
      }
    }();
  }
}

class _GiftEffectVideo extends StatefulWidget {
  const _GiftEffectVideo({required this.effect, required this.onFinished});

  final GiftEffect effect;
  final VoidCallback onFinished;

  @override
  State<_GiftEffectVideo> createState() => _GiftEffectVideoState();
}

class _GiftEffectVideoState extends State<_GiftEffectVideo> {
  static const Duration _fallbackDuration = Duration(milliseconds: 1200);
  static const Duration _initTimeout = Duration(seconds: 8);
  static const Duration _downloadTimeout = Duration(seconds: 120);
  static const Duration _stallTimeout = Duration(milliseconds: 3500);

  VideoPlayerController? _player;
  ui.ImageFilter? _filter;
  bool _compatMode = false;
  bool _failed = false;
  bool _finished = false;
  int _generation = 0;
  Timer? _fallbackTimer;
  Timer? _watchdogTimer;
  Timer? _maxDurationTimer;

  void _log(String message, {String level = 'error', Object? error}) {
    unawaited(
      CaptureLogService.instance.log(
        'gift_effect_error',
        message,
        level: level,
        detail: {
          'gift': widget.effect.giftName,
          'shaderSupported': ui.ImageFilter.isShaderFilterSupported,
          if (error != null) 'error': '$error',
        },
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (kIsWeb) {
      final url = widget.effect.videoUrl;
      if (url == null || url.isEmpty) _scheduleFallbackFinish();
      return;
    }
    final generation = ++_generation;
    final url = widget.effect.videoUrl;
    if (url == null || url.isEmpty) {
      _log('礼物特效缺少视频地址');
      _scheduleFallbackFinish();
      return;
    }
    File file;
    try {
      // 一次性完整下载到本地缓存后再播放；已缓存则直接秒播，避免边下边播卡顿。
      file = await GiftVideoCache.obtain(url).timeout(_downloadTimeout);
    } catch (e) {
      _log('礼物特效视频获取失败', error: e);
      if (mounted && generation == _generation) {
        _failed = true;
        _scheduleFallbackFinish();
        setState(() {});
      }
      return;
    }
    if (!mounted || generation != _generation) return;
    VideoPlayerController? player;
    try {
      // mixWithOthers: 与采集直播间的主画面同时播放声音，避免特效播放时
      // 抢占音频焦点导致直播画面被系统暂停/停顿。
      player = VideoPlayerController.file(
        file,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await player.initialize().timeout(_initTimeout);
      if (!mounted || generation != _generation) {
        await player.dispose();
        return;
      }
      await player.setLooping(false);
      await player.setVolume(1);
      player.addListener(_onPlayerChanged);
      await player.play();
    } catch (e) {
      _log('礼物特效视频初始化失败', error: e);
      try {
        await player?.dispose();
      } catch (_) {
        // Ignore disposal failures.
      }
      if (mounted && generation == _generation) {
        _failed = true;
        _scheduleFallbackFinish();
        setState(() {});
      }
      return;
    }
    if (!mounted || generation != _generation) {
      await player.dispose();
      return;
    }
    // 左右拼接帧需要 gift.frag 做透明通道合成；ImageFilter.shader 仅 Impeller
    // 支持，Skia/旧系统设备上改走兼容模式（裁剪右半颜色画面 + 顶部渐隐）。
    ui.ImageFilter? filter;
    var compat = !ui.ImageFilter.isShaderFilterSupported;
    if (!compat) {
      final program = await _GiftShader.load();
      if (!mounted || generation != _generation) {
        await player.dispose();
        return;
      }
      if (program == null) {
        compat = true;
      } else {
        try {
          filter = ui.ImageFilter.shader(program.fragmentShader());
        } catch (e) {
          _log('礼物特效着色器创建失败，改用兼容模式', level: 'warn', error: e);
          compat = true;
        }
      }
    }
    if (compat) {
      _log('礼物特效着色器不可用，使用兼容模式播放', level: 'warn');
    }
    _player = player;
    _filter = filter;
    _compatMode = compat;
    if (mounted) setState(() {});
    _startWatchdogs(player.value.duration);
  }

  void _scheduleFallbackFinish() {
    _fallbackTimer?.cancel();
    _fallbackTimer = Timer(_fallbackDuration, _finish);
  }

  /// 播放看门狗：缓冲卡住（位置长时间不动）或超过视频时长仍未结束时自动收尾，
  /// 避免特效层一直停在最后一帧/黑屏并卡死后续礼物特效队列。
  void _startWatchdogs(Duration duration) {
    _stopWatchdogs();
    final maxMs = duration.inMilliseconds > 0
        ? duration.inMilliseconds + 3000
        : 6000;
    _maxDurationTimer = Timer(
      Duration(milliseconds: maxMs.clamp(4000, 15000)),
      () {
        _log('礼物特效超过视频时长仍未结束，自动收尾', level: 'warn');
        _finish();
      },
    );
    var lastPosition = _player?.value.position ?? Duration.zero;
    var lastAdvanceAt = DateTime.now();
    _watchdogTimer = Timer.periodic(const Duration(milliseconds: 400), (_) {
      final player = _player;
      if (player == null || _finished || _failed) return;
      final value = player.value;
      if (!value.isInitialized) return;
      final position = value.position;
      if (position > lastPosition + const Duration(milliseconds: 20)) {
        lastPosition = position;
        lastAdvanceAt = DateTime.now();
        return;
      }
      if (DateTime.now().difference(lastAdvanceAt) >= _stallTimeout) {
        _log('礼物特效画面停滞，提前收尾', level: 'warn');
        _finish();
      }
    });
  }

  void _stopWatchdogs() {
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
    _maxDurationTimer?.cancel();
    _maxDurationTimer = null;
  }

  void _failToFallback() {
    if (_failed || _finished) return;
    _fallbackTimer?.cancel();
    _stopWatchdogs();
    final player = _player;
    _player = null;
    _filter = null;
    _compatMode = false;
    player?.removeListener(_onPlayerChanged);
    player?.dispose();
    _failed = true;
    _scheduleFallbackFinish();
    if (mounted) setState(() {});
  }

  void _onPlayerChanged() {
    final player = _player;
    if (player == null || _finished || _failed) return;
    final value = player.value;
    if (value.hasError) {
      _log(
        '礼物特效播放出错',
        error: value.errorDescription ?? 'unknown',
      );
      _failToFallback();
      return;
    }
    if (value.isInitialized &&
        value.duration > Duration.zero &&
        value.position >= value.duration) {
      _finish();
    }
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    _stopWatchdogs();
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    widget.onFinished();
  }

  @override
  void dispose() {
    _generation++;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    _stopWatchdogs();
    final player = _player;
    _player = null;
    _filter = null;
    _compatMode = false;
    player?.removeListener(_onPlayerChanged);
    player?.dispose();
    super.dispose();
  }

  /// Skia / 不支持 ImageFilter.shader 的设备兼容渲染：裁剪右半颜色画面，
  /// 顶部用静态渐隐近似透明遮罩（大多数特效顶部为透明渐入）。
  Widget _buildCompat(VideoPlayerController player, Size size) {
    final contentWidth = size.width > 0 ? size.width / 2 : size.width;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0x00FFFFFF),
              Color(0x00FFFFFF),
              Color(0xFFFFFFFF),
              Color(0xFFFFFFFF),
            ],
            stops: [0.0, 0.16, 0.42, 1.0],
          ).createShader(bounds),
          child: SizedBox(
            width: contentWidth,
            height: size.height,
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.centerRight,
                minWidth: size.width,
                maxWidth: size.width,
                minHeight: size.height,
                maxHeight: size.height,
                child: VideoPlayer(player),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      final url = widget.effect.videoUrl;
      if (url == null || url.isEmpty) return const SizedBox.shrink();
      return buildWebGiftEffect(url: url, onFinished: _finish);
    }
    final player = _player;
    final filter = _filter;
    if (_failed) return const SizedBox.shrink();
    if (player == null || !player.value.isInitialized) {
      // 特效视频仍在后台下载/初始化时不显示“礼物特效加载中…”提示和转圈。
      return const SizedBox.shrink();
    }
    final size = player.value.size;
    if (_compatMode || filter == null) {
      return _buildCompat(player, size);
    }
    // The packed frame is twice as wide as the visible effect: left half is
    // the alpha matte, right half is the color.
    final contentWidth = size.width > 0 ? size.width / 2 : size.width;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: contentWidth,
          height: size.height,
          child: ImageFiltered(
            imageFilter: filter,
            child: VideoPlayer(player),
          ),
        ),
      ),
    );
  }
}
