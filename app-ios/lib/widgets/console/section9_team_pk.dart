import 'package:flutter/material.dart';
import '../../services/avatar_upload_helper.dart';

import '../../core/theme.dart';
import '../../state/room_controller.dart';
import '../room/avatar_view.dart';
import 'console_widgets.dart';

class Section9TeamPk extends StatefulWidget {
  const Section9TeamPk({super.key, required this.controller});

  final RoomController controller;

  @override
  State<Section9TeamPk> createState() => _Section9TeamPkState();
}

class _Section9TeamPkState extends State<Section9TeamPk> {
  late final TextEditingController _left;
  late final TextEditingController _right;

  @override
  void initState() {
    super.initState();
    final pk = widget.controller.state.teamPk;
    _left = TextEditingController(text: pk.left.nickname);
    _right = TextEditingController(text: pk.right.nickname);
  }

  @override
  void dispose() {
    _left.dispose();
    _right.dispose();
    super.dispose();
  }

  Future<void> _changeAvatar({required bool left}) async {
    final path = await pickAndCropAvatarPath(context);
    if (path == null) return;
    widget.controller.update(
      (s) => s.copyWith(
        teamPk: left
            ? s.teamPk.copyWith(left: s.teamPk.left.copyWith(avatarPath: path))
            : s.teamPk.copyWith(
                right: s.teamPk.right.copyWith(avatarPath: path),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final pk = widget.controller.state.teamPk;
        final enabled = widget.controller.state.dualPkEnabled;
        return ConsoleCard(
          title: '9. 团播双人pk血条',
          subtitle: '头像和昵称可自定义',
          borderColor: const Color(0xFF3EC5E8),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: () => _changeAvatar(left: true),
                        child: AvatarView(
                          path: pk.left.avatarPath,
                          fallbackAsset:
                              'assets/console/group-streaming-avatars-1.png',
                          size: 42,
                          borderRadius: 10,
                          dottedBorder: true,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ConsoleInput(
                        controller: _left,
                        hint: '昵称',
                        textAlign: TextAlign.center,
                        onChanged: (v) => widget.controller.update(
                          (s) => s.copyWith(
                            teamPk: s.teamPk.copyWith(
                              left: s.teamPk.left.copyWith(nickname: v),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: () => _changeAvatar(left: false),
                        child: AvatarView(
                          path: pk.right.avatarPath,
                          fallbackAsset:
                              'assets/console/group-streaming-avatars-2.png',
                          size: 42,
                          borderRadius: 10,
                          dottedBorder: true,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ConsoleInput(
                        controller: _right,
                        hint: '昵称',
                        textAlign: TextAlign.center,
                        onChanged: (v) => widget.controller.update(
                          (s) => s.copyWith(
                            teamPk: s.teamPk.copyWith(
                              right: s.teamPk.right.copyWith(nickname: v),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ConsoleSelectButton(
              key: const Key('teamPkToggle'),
              label: enabled ? '已开启' : '开启',
              selected: enabled,
              onTap: widget.controller.toggleDualPk,
              height: 39,
            ),
            const SizedBox(height: 10),
            ConsoleActionButton(
              key: const Key('clearTeamPkButton'),
              label: '清空血条',
              background: AppColors.cardInner,
              borderColor: const Color(0xFF2A3768),
              bold: false,
              height: 39,
              onTap: widget.controller.clearTeamPkScores,
            ),
          ],
        );
      },
    );
  }
}
