import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

class MediaException implements Exception {
  final String message;

  const MediaException(this.message);

  @override
  String toString() => message;
}

/// Whether a picked gallery file is a video. On web picked paths are `blob:`
/// URLs without extensions, so the original file name / MIME type is used.
bool isVideoPickedFile({
  required String path,
  String? name,
  String? mimeType,
}) {
  if (mimeType != null && mimeType.toLowerCase().startsWith('video/')) {
    return true;
  }
  if (isVideoMediaPath(path)) return true;
  return name != null && name.isNotEmpty && isVideoMediaPath(name);
}

/// 原版“从相册中选择视频或图片”按扩展名区分素材类型。
bool isVideoMediaPath(String path) {
  final lower = path.toLowerCase();
  const videoExts = [
    '.mp4',
    '.mov',
    '.m4v',
    '.webm',
    '.mkv',
    '.3gp',
    '.avi',
    '.flv',
    '.ts',
    '.mpeg',
    '.mpg',
  ];
  return videoExts.any(lower.endsWith);
}

class MediaService {
  MediaService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// On web the picker returns a `blob:` URL; keep the selected bytes in
  /// memory so avatar/chat uploads can read them without dart:io File access.
  final Map<String, Uint8List> _webBytes = {};
  String? _lastPickedName;
  String? _lastPickedMime;

  /// 相册中选择视频或图片（原版“方式一：从相册中选择视频或图片”）。
  Future<String?> pickMedia() async {
    final XFile? file;
    try {
      file = await _picker.pickMedia();
    } catch (_) {
      throw const MediaException('无法打开相册，请检查权限');
    }
    if (file == null) return null;
    _lastPickedName = file.name;
    _lastPickedMime = file.mimeType;
    return _persist(file, 'mp4', cacheWebBytes: false);
  }

  /// Classifies the path returned by the most recent [pickMedia] call.
  bool pickedMediaIsVideo(String path) => isVideoPickedFile(
        path: path,
        name: _lastPickedName,
        mimeType: _lastPickedMime,
      );

  Future<String?> pickImage() async {
    final XFile? file;
    try {
      file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1440,
        imageQuality: 92,
      );
    } catch (_) {
      throw const MediaException('无法打开相册，请检查权限');
    }
    if (file == null) return null;
    return _persist(file, 'png');
  }

  /// 头像选图：不限制原图大小/压缩质量，后续在裁剪页自动压缩成小文件。
  Future<String?> pickAvatarImage() async {
    final XFile? file;
    try {
      file = await _picker.pickImage(source: ImageSource.gallery);
    } catch (_) {
      throw const MediaException('无法打开相册，请检查权限');
    }
    if (file == null) return null;
    _lastPickedName = file.name;
    _lastPickedMime = file.mimeType;
    return _persist(file, 'png');
  }

  /// 保存裁剪/压缩后的头像字节：native 写入本地文件，web 返回 data URL。
  Future<String> saveImageBytes(Uint8List bytes, {String ext = 'png'}) async {
    if (kIsWeb) {
      return 'data:image/$ext;base64,${base64Encode(bytes)}';
    }
    final dir = await getApplicationDocumentsDirectory();
    final mediaDir = Directory('${dir.path}${Platform.pathSeparator}media');
    await mediaDir.create(recursive: true);
    final target =
        '${mediaDir.path}${Platform.pathSeparator}avatar_${DateTime.now().microsecondsSinceEpoch}.$ext';
    await File(target).writeAsBytes(bytes, flush: true);
    return target;
  }

  Future<String?> pickVideo() async {
    final XFile? file;
    try {
      file = await _picker.pickVideo(source: ImageSource.gallery);
    } catch (_) {
      throw const MediaException('无法打开相册，请检查权限');
    }
    if (file == null) return null;
    return _persist(file, 'mp4', cacheWebBytes: false);
  }

  /// Reads the bytes of a previously picked media path (native file or web
  /// blob URL).
  Future<Uint8List> readBytes(String path) async {
    if (kIsWeb) {
      final cached = _webBytes[path];
      if (cached != null) return cached;
      try {
        final response = await http
            .get(Uri.parse(path))
            .timeout(const Duration(seconds: 15));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw const MediaException('读取素材失败');
        }
        return response.bodyBytes;
      } on MediaException {
        rethrow;
      } catch (_) {
        throw const MediaException('读取素材失败');
      }
    }
    return File(path).readAsBytes();
  }

  Future<String?> _persist(
    XFile file,
    String defaultExt, {
    bool cacheWebBytes = true,
  }) async {
    if (kIsWeb) {
      if (cacheWebBytes) {
        try {
          final bytes = await file.readAsBytes();
          if (_webBytes.length >= 4) {
            _webBytes.remove(_webBytes.keys.first);
          }
          _webBytes[file.path] = bytes;
        } catch (_) {
          throw const MediaException('读取素材失败');
        }
      }
      return file.path;
    }
    try {
      final dir = await getApplicationDocumentsDirectory();
      final mediaDir = Directory('${dir.path}${Platform.pathSeparator}media');
      await mediaDir.create(recursive: true);
      final dot = file.path.lastIndexOf('.');
      final suffix = dot >= 0 && dot < file.path.length - 1
          ? file.path.substring(dot)
          : '.$defaultExt';
      final target =
          '${mediaDir.path}${Platform.pathSeparator}media_${DateTime.now().microsecondsSinceEpoch}$suffix';
      await File(file.path).copy(target);
      return target;
    } catch (_) {
      throw const MediaException('保存素材失败');
    }
  }
}
