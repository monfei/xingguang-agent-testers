import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../state/room_controller.dart';
import '../state/session_controller.dart';
import '../widgets/room/avatar_crop_page.dart';
import 'media_service.dart';

/// 上传已裁剪/压缩的头像字节到账号并同步控制台「我的信息」与榜1头像；
/// 失败抛出 [ApiException]。
Future<String> uploadMyAvatarBytes(
  BuildContext context,
  Uint8List bytes,
) async {
  final session = context.read<SessionController>();
  RoomController? room;
  try {
    room = context.read<RoomController>();
  } catch (_) {
    room = null;
  }
  if (session.token == null) {
    throw const ApiException('UNAUTHORIZED', '请先登录');
  }
  if (bytes.isEmpty) {
    throw const ApiException('INVALID_IMAGE', '图片为空');
  }
  var data = bytes;
  if (data.length > kAvatarMaxBytes) {
    try {
      data = await compressAvatarBytes(data);
    } catch (_) {
      // Keep original bytes if re-compression fails; server limit still checked.
    }
  }
  if (data.length > 1500 * 1024) {
    throw const ApiException('INVALID_IMAGE', '头像压缩失败，请更换图片');
  }
  final url = await session.uploadAvatar(base64Data: base64Encode(data));
  await session.updateProfile(avatar: url);
  try {
    room?.update((s) {
      final viewers = List<String?>.from(s.viewers.avatarPaths);
      if (viewers.isNotEmpty) viewers[0] = url;
      return s.copyWith(
        me: s.me.copyWith(avatarPath: url),
        viewers: s.viewers.copyWith(avatarPaths: viewers),
      );
    });
  } catch (_) {
    // 房间状态同步失败不影响账号头像已保存。
  }
  return url;
}

/// 上传头像到账号并同步控制台「我的信息」；失败抛出 [ApiException]。
/// 不限制原图片大小，自动裁剪/压缩成小文件后上传。
Future<String> uploadMyAvatar(
  BuildContext context,
  String localPath,
) async {
  final session = context.read<SessionController>();
  if (session.token == null) {
    throw const ApiException('UNAUTHORIZED', '请先登录');
  }
  final bytes = await context.read<MediaService>().readBytes(localPath);
  if (bytes.isEmpty) {
    throw const ApiException('INVALID_IMAGE', '图片为空');
  }
  Uint8List compressed;
  try {
    compressed = await compressAvatarBytes(bytes);
  } catch (_) {
    throw const ApiException('INVALID_IMAGE', '图片无法读取，请更换图片');
  }
  if (!context.mounted) {
    throw const ApiException('UNAUTHORIZED', '页面已关闭');
  }
  return uploadMyAvatarBytes(context, compressed);
}

/// 保存账号昵称并同步控制台「我的信息」。
Future<void> saveMyNickname(
  BuildContext context,
  String nickname,
) async {
  final nick = nickname.trim();
  if (nick.isEmpty || nick.length > 24) return;
  SessionController? session;
  RoomController? room;
  try {
    session = context.read<SessionController>();
  } catch (_) {
    session = null;
  }
  try {
    room = context.read<RoomController>();
  } catch (_) {
    room = null;
  }
  try {
    if (session?.token != null) {
      await session!.updateProfile(nickname: nick);
    }
  } catch (_) {
    // 网络失败时保留本地显示，后续可重试。
  }
  try {
    room?.update(
      (s) => s.copyWith(me: s.me.copyWith(nickname: nick)),
    );
  } catch (_) {
    // Ignore.
  }
}
