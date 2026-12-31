import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../widgets/room/avatar_crop_page.dart';
import 'media_service.dart';

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// 选择任意大小的相册图片（不限制上传大小）→ 进入仿抖音头像裁剪页
/// （可拖动/双指缩放选择头像区域）→ 返回压缩后的小 PNG 字节。
Future<Uint8List?> pickAndCropAvatar(BuildContext context) async {
  final media = context.read<MediaService>();
  String? path;
  try {
    path = await media.pickAvatarImage();
  } on MediaException catch (e) {
    if (context.mounted) _snack(context, e.message);
    return null;
  } catch (_) {
    if (context.mounted) _snack(context, '无法打开相册，请检查权限');
    return null;
  }
  if (path == null || path.isEmpty || !context.mounted) return null;
  Uint8List bytes;
  try {
    bytes = await media.readBytes(path);
  } catch (_) {
    if (context.mounted) _snack(context, '图片读取失败，请重新选择');
    return null;
  }
  if (bytes.isEmpty) {
    if (context.mounted) _snack(context, '图片为空');
    return null;
  }
  if (!context.mounted) return null;
  final cropped = await Navigator.of(context, rootNavigator: true)
      .push<Uint8List>(
        MaterialPageRoute<Uint8List>(
          builder: (_) => AvatarCropPage(bytes: bytes),
          fullscreenDialog: true,
        ),
      );
  return cropped;
}

/// 选图裁剪后保存为本地文件（web 为 data URL），用于非账号头像的本地头像位。
Future<String?> pickAndCropAvatarPath(BuildContext context) async {
  final bytes = await pickAndCropAvatar(context);
  if (bytes == null || !context.mounted) return null;
  try {
    return await context.read<MediaService>().saveImageBytes(bytes);
  } catch (_) {
    if (context.mounted) _snack(context, '保存头像失败，请重试');
    return null;
  }
}
