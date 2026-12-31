import 'package:flutter/material.dart';
import '../../services/avatar_upload_helper.dart';

import '../../state/room_controller.dart';
import '../room/avatar_view.dart';
import '../room/fan_badge_picker.dart';
import 'console_widgets.dart';

class Section3Anchor extends StatefulWidget {
  const Section3Anchor({super.key, required this.controller});

  final RoomController controller;

  @override
  State<Section3Anchor> createState() => _Section3AnchorState();
}

class _Section3AnchorState extends State<Section3Anchor> {
  late final TextEditingController _nickname;
  late final TextEditingController _likes;

  @override
  void initState() {
    super.initState();
    final anchor = widget.controller.state.anchor;
    _nickname = TextEditingController(text: anchor.nickname);
    _likes = TextEditingController(text: '${anchor.likes}');
  }

  @override
  void dispose() {
    _nickname.dispose();
    _likes.dispose();
    super.dispose();
  }

  Future<void> _changeAvatar(BuildContext context) async {
    final path = await pickAndCropAvatarPath(context);
    if (path == null) return;
    widget.controller.update(
      (s) => s.copyWith(anchor: s.anchor.copyWith(avatarPath: path)),
    );
  }

  Future<void> _pickFanLevel(BuildContext context) async {
    final anchor = widget.controller.state.anchor;
    final picked = await showFanBadgePicker(
      context,
      level: anchor.fanClubLevel,
      version: anchor.fanBadgeVersion,
    );
    if (picked == null || !context.mounted) return;
    widget.controller.setFanBadge(
      level: picked.level,
      version: picked.version,
    );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已切换到 V${picked.version} 版本 Lv.${picked.level}'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final anchor = widget.controller.state.anchor;
        return ConsoleCard(
          title: '3. 主播信息-点击头像可替换',
          borderColor: const Color(0xFF3EC5E8),
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: () => _changeAvatar(context),
                  child: AvatarView(
                    path: anchor.avatarPath,
                    fallbackAsset: 'assets/room/host_avatar.png',
                    size: 56,
                    borderRadius: 14,
                    dottedBorder: true,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ConsoleInput(
                    controller: _nickname,
                    hint: '昵称',
                    onChanged: (v) => widget.controller.update(
                      (s) => s.copyWith(anchor: s.anchor.copyWith(nickname: v)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const ConsoleInlineLabel('点赞', width: 44),
                Expanded(
                  child: ConsoleInput(
                    controller: _likes,
                    hint: '本场点赞',
                    keyboardType: TextInputType.number,
                    onChanged: (v) {
                      final likes = int.tryParse(v.trim());
                      if (likes == null) return;
                      widget.controller.update(
                        (s) =>
                            s.copyWith(anchor: s.anchor.copyWith(likes: likes)),
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ConsoleActionButton(
              label:
                  anchor.fanClubLevel <= 0
                      ? '点击更改粉丝团等级（当前 不显示）'
                      : '点击更改粉丝团等级（当前 V${anchor.fanBadgeVersion} · Lv.${anchor.fanClubLevel}）',
              background: const Color(0xFF141C3B),
              borderColor: const Color(0xFF2A3768),
              bold: false,
              onTap: () => _pickFanLevel(context),
            ),
          ],
        );
      },
    );
  }
}
