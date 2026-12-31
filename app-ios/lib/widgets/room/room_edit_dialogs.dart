import 'fan_badge_picker.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api_client.dart';
import '../../services/avatar_upload_helper.dart';
import '../../services/profile_edit_helper.dart';
import '../../models/room_state.dart';
import '../../state/room_controller.dart';
import 'avatar_view.dart';

const List<String> _viewerFallbacks = [
  'assets/console/viewer_1.png',
  'assets/console/viewer_2.png',
  'assets/room/viewer_3.png',
];

InputDecoration _fieldDecoration(String hint) => InputDecoration(
  hintText: hint,
  hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
  isDense: true,
  filled: true,
  fillColor: const Color(0xFF14151E),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: const BorderSide(color: Color(0xFF34364A)),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: const BorderSide(color: Color(0xFF7C5CFF)),
  ),
);

/// 点击主播头像：与「主播信息」点击头像一致，直接选图替换。
Future<void> editAnchorAvatar(
  BuildContext context,
  RoomController controller,
) async {
  final path = await pickAndCropAvatarPath(context);
  if (path == null) return;
  controller.update(
    (s) => s.copyWith(anchor: s.anchor.copyWith(avatarPath: path)),
  );
}

/// 点击主播昵称/点赞区域：编辑主播昵称与点赞数（同一区域，一起设置）。
Future<void> showAnchorInfoDialog(
  BuildContext context,
  RoomController controller,
) async {
  final anchor = controller.state.anchor;
  final nicknameCtrl = TextEditingController(text: anchor.nickname);
  final likesCtrl = TextEditingController(text: '${anchor.likes}');
  String? avatarPath = anchor.avatarPath;
  int fanFanLevel = anchor.fanClubLevel;
  int fanFanVersion = anchor.fanBadgeVersion;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('主播信息', style: TextStyle(fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              key: const Key('anchorInfoAvatar'),
              onTap: () async {
                final picked = await pickAndCropAvatarPath(dialogContext);
                if (picked == null) return;
                setDialogState(() => avatarPath = picked);
              },
              child: AvatarView(
                path: avatarPath,
                fallbackAsset: 'assets/room/host_avatar.png',
                size: 56,
                border: Border.all(color: const Color(0xFF4DA3FF), width: 1.4),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              '点击头像可替换',
              style: TextStyle(color: Colors.white38, fontSize: 10),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('anchorInfoNicknameField'),
              controller: nicknameCtrl,
              maxLength: 24,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: _fieldDecoration('主播昵称').copyWith(
                counterText: '',
                labelText: '昵称',
                labelStyle: const TextStyle(
                  color: Colors.white54,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('anchorInfoLikesField'),
              controller: likesCtrl,
              keyboardType: TextInputType.number,
              maxLength: 9,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: _fieldDecoration('本场点赞').copyWith(
                counterText: '',
                labelText: '本场点赞',
                labelStyle: const TextStyle(
                  color: Colors.white54,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Text(
                  '粉丝团',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const Spacer(),
                Text(
                  fanFanLevel <= 0
                      ? '不显示'
                      : 'V$fanFanVersion · Lv.$fanFanLevel',
                  key: const Key('anchorInfoFanBadgeLabel'),
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(width: 8),
                TextButton(
                  key: const Key('anchorInfoFanBadgeButton'),
                  onPressed: () async {
                    final picked = await showFanBadgePicker(
                      dialogContext,
                      level: fanFanLevel,
                      version: fanFanVersion,
                    );
                    if (picked == null) return;
                    setDialogState(() {
                      fanFanLevel = picked.level;
                      fanFanVersion = picked.version;
                    });
                  },
                  child: const Text('设置'),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            key: const Key('anchorInfoSaveButton'),
            onPressed: () {
              final nick = nicknameCtrl.text.trim();
              final likes = int.tryParse(likesCtrl.text.trim());
              controller.update(
                (s) => s.copyWith(
                  anchor: s.anchor.copyWith(
                    avatarPath: avatarPath,
                    nickname: nick.isEmpty ? s.anchor.nickname : nick,
                    likes: likes ?? s.anchor.likes,
                  ),
                ),
              );
              controller.setFanBadge(
                level: fanFanLevel,
                version: fanFanVersion,
              );
              Navigator.of(dialogContext).pop();
            },
            child: const Text('保存'),
          ),
        ],
      ),
    ),
  );
}

/// 点击观众头像：与「观众席」点击头像一致，替换对应位置的头像。
Future<void> editViewerAvatar(
  BuildContext context,
  RoomController controller,
  int index,
) async {
  final path = await pickAndCropAvatarPath(context);
  if (path == null) return;
  controller.update((s) {
    final list = List<String?>.from(s.viewers.avatarPaths);
    if (index >= 0 && index < list.length) list[index] = path;
    return s.copyWith(viewers: s.viewers.copyWith(avatarPaths: list));
  });
}

/// 点击在线人数：编辑在线人数。
Future<void> showOnlineCountDialog(
  BuildContext context,
  RoomController controller,
) async {
  final ctrl = TextEditingController(
    text: '${controller.state.viewers.onlineCount}',
  );
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: const Color(0xFF1E1D33),
      title: const Text('在线人数', style: TextStyle(fontSize: 16)),
      content: TextField(
        key: const Key('onlineCountInput'),
        controller: ctrl,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(6),
        ],
        style: const TextStyle(color: Colors.white, fontSize: 14),
        decoration: _fieldDecoration('请输入在线人数'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          key: const Key('onlineCountSaveButton'),
          onPressed: () {
            final count = int.tryParse(ctrl.text.trim());
            if (count != null && count >= 0) {
              final clamped = count.clamp(0, ViewersState.maxOnlineCount);
              controller.update(
                (s) => s.copyWith(
                  viewers: s.viewers.copyWith(onlineCount: clamped),
                ),
              );
            }
            Navigator.of(dialogContext).pop();
          },
          child: const Text('保存'),
        ),
      ],
    ),
  );
}

/// 点击顶部观众头像：以弹窗形式显示控制台「观众席」卡片，
/// 点击其中三个头像分别设置三个观众头像，并可同步修改在线人数。
Future<void> showViewerSeatsDialog(
  BuildContext context,
  RoomController controller,
) async {
  final onlineCtrl = TextEditingController(
    text: '${controller.state.viewers.onlineCount}',
  );
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) {
        final viewers = controller.state.viewers;
        return AlertDialog(
          backgroundColor: const Color(0xFF1E1D33),
          title: const Text('观众席（在线人数）', style: TextStyle(fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const SizedBox(
                    width: 64,
                    child: Text(
                      '在线人数',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      key: const Key('viewerSeatsOnlineField'),
                      controller: onlineCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: _fieldDecoration('在线人数'),
                      onChanged: (v) {
                        final raw = int.tryParse(v.trim());
                        if (raw == null) return;
                        final count = raw.clamp(0, ViewersState.maxOnlineCount);
                        if (count != raw) {
                          onlineCtrl.text = '$count';
                          onlineCtrl.selection = TextSelection.collapsed(
                            offset: onlineCtrl.text.length,
                          );
                        }
                        controller.update(
                          (s) => s.copyWith(
                            viewers: s.viewers.copyWith(onlineCount: count),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                '点击头像分别替换三个观众头像',
                style: TextStyle(color: Colors.white38, fontSize: 10),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    GestureDetector(
                      key: Key('viewerSeatAvatar_$i'),
                      onTap: () async {
                        final path = await pickAndCropAvatarPath(dialogContext);
                        if (path == null) return;
                        controller.update((s) {
                          final list = List<String?>.from(
                            s.viewers.avatarPaths,
                          );
                          list[i] = path;
                          return s.copyWith(
                            viewers: s.viewers.copyWith(avatarPaths: list),
                          );
                        });
                        setDialogState(() {});
                      },
                      child: AvatarView(
                        path: viewers.avatarPaths[i],
                        fallbackAsset: viewerFallbackAsset(i),
                        size: 56,
                        border: Border.all(
                          color: const Color(0xFF4DA3FF),
                          width: 1.4,
                        ),
                      ),
                    ),
                    if (i < 2) const SizedBox(width: 14),
                  ],
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              key: const Key('viewerSeatsCloseButton'),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('关闭'),
            ),
          ],
        );
      },
    ),
  );
}

/// 点击说点什么前面的头像：编辑我的头像与用户名（相当于控制台「我的信息」）。
Future<void> showMyInfoDialog(
  BuildContext context,
  RoomController controller,
) async {
  final me = controller.state.me;
  final nicknameCtrl = TextEditingController(text: me.nickname);
  String? avatarPath = me.avatarPath;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('我的信息', style: TextStyle(fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              key: const Key('myInfoAvatar'),
              onTap: () async {
                final bytes = await pickAndCropAvatar(dialogContext);
                if (bytes == null || !dialogContext.mounted) return;
                try {
                  final url = await uploadMyAvatarBytes(dialogContext, bytes);
                  if (dialogContext.mounted) {
                    setDialogState(() => avatarPath = url);
                  }
                } on ApiException catch (e) {
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.maybeOf(dialogContext)
                        ?.showSnackBar(SnackBar(content: Text(e.message)));
                  }
                } catch (_) {
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.maybeOf(dialogContext)?.showSnackBar(
                      const SnackBar(content: Text('头像上传失败，请稍后重试')),
                    );
                  }
                }
              },
              child: AvatarView(
                path: avatarPath,
                fallbackAsset: 'assets/room/mysterious_person.png',
                size: 56,
                border: Border.all(color: const Color(0xFF4DA3FF), width: 1.4),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              '点击头像可替换',
              style: TextStyle(color: Colors.white38, fontSize: 10),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('myInfoNicknameField'),
              controller: nicknameCtrl,
              maxLength: 24,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: _fieldDecoration('用户名').copyWith(
                counterText: '',
                labelText: '用户名',
                labelStyle: const TextStyle(
                  color: Colors.white54,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '显示头像',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
                Switch(
                  key: const Key('myInfoShowAvatarSwitch'),
                  value: controller.state.showInputAvatar,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: (value) {
                    controller.update(
                      (s) => s.copyWith(showInputAvatar: value),
                    );
                    setDialogState(() {});
                  },
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            key: const Key('myInfoSaveButton'),
            onPressed: () {
              final nick = nicknameCtrl.text.trim();
              controller.update(
                (s) => s.copyWith(
                  me: s.me.copyWith(
                    avatarPath: avatarPath,
                    nickname: nick.isEmpty ? s.me.nickname : nick,
                  ),
                ),
              );
              final savedNick = nick.isEmpty
                  ? controller.state.me.nickname
                  : nick;
              if (savedNick.isNotEmpty) {
                // 同步修改账号昵称（个人中心与我的信息保持同一个昵称）。
                unawaited(saveMyNickname(context, savedNick));
              }
              Navigator.of(dialogContext).pop();
            },
            child: const Text('保存'),
          ),
        ],
      ),
    ),
  );
}

/// 观众席默认头像（供其他组件复用）。
String viewerFallbackAsset(int index) => _viewerFallbacks[index % 3];
