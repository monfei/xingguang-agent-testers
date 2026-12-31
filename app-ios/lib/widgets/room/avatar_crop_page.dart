import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// 头像裁剪/压缩结果最大字节数（PNG 超过则继续降低输出分辨率）。
const int kAvatarMaxBytes = 800 * 1024;
const int kAvatarOutputSize = 512;

Future<ui.Image> decodeAvatarImage(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  return frame.image;
}

/// 把 [image] 的 [srcRect] 区域绘制成正方形 PNG，自动压缩到较小体积。
Future<Uint8List> renderAvatarCropPng(ui.Image image, Rect srcRect) async {
  const sizes = [kAvatarOutputSize, 384, 256, 192];
  Uint8List? smallest;
  for (final side in sizes) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final dst = Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble());
    canvas.drawImageRect(
      image,
      srcRect,
      dst,
      Paint()
        ..filterQuality = FilterQuality.high
        ..isAntiAlias = true,
    );
    final picture = recorder.endRecording();
    final output = await picture.toImage(side, side);
    picture.dispose();
    final data = await output.toByteData(format: ui.ImageByteFormat.png);
    output.dispose();
    if (data == null) continue;
    final bytes = data.buffer.asUint8List();
    if (smallest == null || bytes.length < smallest.length) {
      smallest = bytes;
    }
    if (bytes.length <= kAvatarMaxBytes) return bytes;
  }
  if (smallest != null) return smallest;
  throw StateError('头像压缩失败');
}

/// 不裁剪时自动取中心正方形并压缩（用于已有图片路径的兜底压缩）。
Future<Uint8List> compressAvatarBytes(Uint8List bytes) async {
  final image = await decodeAvatarImage(bytes);
  try {
    final side = math.min(image.width, image.height).toDouble();
    final src = Rect.fromLTWH(
      (image.width - side) / 2,
      (image.height - side) / 2,
      side,
      side,
    );
    return await renderAvatarCropPng(image, src);
  } finally {
    image.dispose();
  }
}

/// 仿抖音头像「裁剪」页：圆形裁剪框，可单指拖动、双指缩放图片选择头像区域，
/// 保存时自动压缩为小的正方形 PNG 字节。
class AvatarCropPage extends StatefulWidget {
  const AvatarCropPage({super.key, required this.bytes});

  final Uint8List bytes;

  @override
  State<AvatarCropPage> createState() => _AvatarCropPageState();
}

class _AvatarCropPageState extends State<AvatarCropPage> {
  ui.Image? _image;
  String? _error;
  bool _saving = false;
  bool _inited = false;
  double _baseScale = 1;
  double _scale = 1;
  double _offsetX = 0;
  double _offsetY = 0;
  double _startScale = 1;
  double _startOffsetX = 0;
  double _startOffsetY = 0;
  Offset _startFocal = Offset.zero;

  @override
  void initState() {
    super.initState();
    unawaited(_decode());
  }

  Future<void> _decode() async {
    try {
      final image = await decodeAvatarImage(widget.bytes);
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() => _image = image);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '图片无法读取，请重新选择');
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  void _initForCrop(double cropSize) {
    final image = _image!;
    _inited = true;
    _baseScale =
        cropSize / math.min(image.width, image.height).toDouble();
    _scale = _baseScale;
    _offsetX = (cropSize - image.width * _scale) / 2;
    _offsetY = (cropSize - image.height * _scale) / 2;
  }

  void _clampOffset(double scale, double cropSize) {
    final image = _image!;
    final w = image.width * scale;
    final h = image.height * scale;
    _offsetX = _offsetX.clamp(cropSize - w, 0.0);
    _offsetY = _offsetY.clamp(cropSize - h, 0.0);
  }

  void _onScaleStart(ScaleStartDetails details, double cropSize) {
    _startScale = _scale;
    _startOffsetX = _offsetX;
    _startOffsetY = _offsetY;
    _startFocal = details.localFocalPoint;
  }

  void _onScaleUpdate(ScaleUpdateDetails details, double cropSize) {
    final minScale = _baseScale;
    final maxScale = _baseScale * 6;
    final nextScale = (_startScale * details.scale).clamp(minScale, maxScale);
    final worldX = (_startFocal.dx - _startOffsetX) / _startScale;
    final worldY = (_startFocal.dy - _startOffsetY) / _startScale;
    _scale = nextScale;
    _offsetX = details.localFocalPoint.dx - worldX * nextScale;
    _offsetY = details.localFocalPoint.dy - worldY * nextScale;
    _clampOffset(nextScale, cropSize);
    setState(() {});
  }

  Future<void> _save(double cropSize) async {
    final image = _image;
    if (image == null || _saving) return;
    setState(() => _saving = true);
    try {
      final src = Rect.fromLTWH(
        -_offsetX / _scale,
        -_offsetY / _scale,
        cropSize / _scale,
        cropSize / _scale,
      );
      final png = await renderAvatarCropPng(image, src);
      if (!mounted) return;
      Navigator.of(context).pop<Uint8List>(png);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('裁剪失败，请重试')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final cropSize = math.min(screen.width - 44, screen.height * 0.44);
    return Scaffold(
      key: const Key('avatarCropPage'),
      backgroundColor: const Color(0xFF111114),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 12),
            const Text(
              '裁剪',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            Expanded(
              child: Center(
                child: _error != null
                    ? Text(
                        _error!,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      )
                    : _image == null
                    ? const CircularProgressIndicator(strokeWidth: 2)
                    : Builder(
                        builder: (context) {
                          if (!_inited) _initForCrop(cropSize);
                          final image = _image!;
                          return SizedBox(
                            key: const Key('avatarCropViewport'),
                            width: cropSize,
                            height: cropSize,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onScaleStart: (d) =>
                                  _onScaleStart(d, cropSize),
                              onScaleUpdate: (d) =>
                                  _onScaleUpdate(d, cropSize),
                              child: ClipOval(
                                child: Stack(
                                  clipBehavior: Clip.hardEdge,
                                  children: [
                                    Positioned(
                                      left: _offsetX,
                                      top: _offsetY,
                                      width: image.width * _scale,
                                      height: image.height * _scale,
                                      child: RawImage(
                                        image: image,
                                        fit: BoxFit.fill,
                                        filterQuality: FilterQuality.medium,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
            const Text(
              '双指缩放，拖动图片选择头像区域',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        key: const Key('avatarCropCancelButton'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2A2A30),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('取消'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        key: const Key('avatarCropSaveButton'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFF2E55),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _image == null || _saving
                            ? null
                            : () => _save(cropSize),
                        child: Text(_saving ? '保存中…' : '保存'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
