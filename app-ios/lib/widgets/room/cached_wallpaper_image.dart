import 'dart:io';

import 'package:flutter/material.dart';

import '../../services/wallpaper_cache.dart';

/// 带本地磁盘缓存的壁纸图片：服务器图片首次完整下载到缓存文件后显示，
/// 之后（包括重启软件/重新进入直播间）直接读取本地文件；缓存失败时回退在线加载。
class CachedWallpaperImage extends StatefulWidget {
  const CachedWallpaperImage({
    super.key,
    required this.path,
    this.fit = BoxFit.cover,
    this.width = double.infinity,
    this.height = double.infinity,
    this.gaplessPlayback = true,
    this.placeholder,
    this.errorFallback,
  });

  final String path;
  final BoxFit fit;
  final double width;
  final double height;
  final bool gaplessPlayback;

  /// 首次下载缓存期间的占位；不传时显示深色底。
  final Widget? placeholder;

  /// 加载/解码失败时的兜底；不传时显示深色底。
  final Widget? errorFallback;

  @override
  State<CachedWallpaperImage> createState() => _CachedWallpaperImageState();
}

class _CachedWallpaperImageState extends State<CachedWallpaperImage> {
  File? _file;
  bool _done = false;
  int _generation = 0;

  bool get _isRemote => WallpaperCache.isRemoteUrl(widget.path);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant CachedWallpaperImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _file = null;
      _done = false;
      _load();
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    if (!_isRemote) {
      _file = File(widget.path);
      _done = true;
      return;
    }
    File? file;
    try {
      file = await WallpaperCache.obtain(widget.path);
    } catch (_) {
      file = null;
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _file = file;
      _done = true;
    });
  }

  Widget _placeholder() =>
      widget.placeholder ??
      const ColoredBox(color: Color(0xFF12131F));

  Widget _error() =>
      widget.errorFallback ?? const ColoredBox(color: Color(0xFF12131F));

  @override
  Widget build(BuildContext context) {
    if (!_isRemote) {
      return Image.file(
        File(widget.path),
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
        gaplessPlayback: widget.gaplessPlayback,
        errorBuilder: (_, _, _) => _error(),
      );
    }
    if (!_done) return _placeholder();
    final file = _file;
    if (file != null) {
      return Image.file(
        file,
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
        gaplessPlayback: widget.gaplessPlayback,
        errorBuilder: (_, _, _) => _error(),
      );
    }
    // 磁盘缓存失败：退回在线加载，保证仍能显示壁纸。
    return Image.network(
      widget.path,
      fit: widget.fit,
      width: widget.width,
      height: widget.height,
      gaplessPlayback: widget.gaplessPlayback,
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : _placeholder(),
      errorBuilder: (_, _, _) => _error(),
    );
  }
}
