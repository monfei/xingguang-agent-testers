import 'package:flutter/material.dart';
import '../../services/avatar_upload_helper.dart';

import '../../core/theme.dart';
import '../../models/enums.dart';
import '../../models/room_state.dart';
import '../../state/room_controller.dart';
import '../room/avatar_view.dart';
import 'console_widgets.dart';

class Section10Group extends StatefulWidget {
  const Section10Group({super.key, required this.controller});

  final RoomController controller;

  @override
  State<Section10Group> createState() => _Section10GroupState();
}

class _Section10GroupState extends State<Section10Group> {
  late final List<TextEditingController> _nicknames;

  @override
  void initState() {
    super.initState();
    _nicknames = widget.controller.state.group.members
        .map((m) => TextEditingController(text: m.nickname))
        .toList();
  }

  @override
  void dispose() {
    for (final c in _nicknames) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _changeAvatar(int index) async {
    final path = await pickAndCropAvatarPath(context);
    if (path == null) return;
    widget.controller.update((s) {
      final members = List<GroupMember>.from(s.group.members);
      members[index] = members[index].copyWith(avatarPath: path);
      return s.copyWith(group: s.group.copyWith(members: members));
    });
  }

  void _changeNickname(int index, String value) {
    widget.controller.update((s) {
      final members = List<GroupMember>.from(s.group.members);
      members[index] = members[index].copyWith(nickname: value);
      return s.copyWith(group: s.group.copyWith(members: members));
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final group = widget.controller.state.group;
        return ConsoleCard(
          title: '10. 团播-语音厅模式',
          borderColor: const Color(0xFFF0569E),
          children: [
            Row(
              children: [
                Expanded(
                  child: ConsoleSelectButton(
                    key: const Key('teamModeButton'),
                    label: '团播模式',
                    selected: group.mode == GroupMode.team,
                    onTap: () => widget.controller.setGroupMode(GroupMode.team),
                    height: 34,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ConsoleSelectButton(
                    key: const Key('voiceHallButton'),
                    label: '语音厅',
                    selected: group.mode == GroupMode.voiceHall,
                    onTap: () =>
                        widget.controller.setGroupMode(GroupMode.voiceHall),
                    height: 34,
                  ),
                ),
              ],
            ),
            // 对齐原版 1.1.55：未开启团播模式/语音厅时隐藏三位成员头像和昵称。
            if (group.mode != GroupMode.none) ...[
              const SizedBox(height: 10),
              const Text(
                '成员头像、昵称可点击修改',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    Expanded(
                      child: Column(
                        children: [
                          GestureDetector(
                            key: Key('groupAvatar$i'),
                            onTap: () => _changeAvatar(i),
                            child: AvatarView(
                              path: group.members[i].avatarPath,
                              fallbackAsset:
                                  'assets/console/group-streaming-avatars-${i + 1}.png',
                              size: 42,
                              borderRadius: 10,
                              dottedBorder: true,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ConsoleInput(
                            key: Key('groupNickname$i'),
                            controller: _nicknames[i],
                            hint: '昵称',
                            textAlign: TextAlign.center,
                            onChanged: (v) => _changeNickname(i, v),
                          ),
                        ],
                      ),
                    ),
                    if (i < 2) const SizedBox(width: 8),
                  ],
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}
