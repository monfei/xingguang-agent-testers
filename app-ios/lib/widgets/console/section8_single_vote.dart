import 'package:flutter/material.dart';
import '../../services/avatar_upload_helper.dart';

import '../../models/enums.dart';
import '../../state/room_controller.dart';
import '../room/avatar_view.dart';
import 'console_widgets.dart';

class Section8SingleVote extends StatefulWidget {
  const Section8SingleVote({super.key, required this.controller});

  final RoomController controller;

  @override
  State<Section8SingleVote> createState() => _Section8SingleVoteState();
}

class _Section8SingleVoteState extends State<Section8SingleVote> {
  late final TextEditingController _nickname;
  late final TextEditingController _current;
  late final TextEditingController _target;

  @override
  void initState() {
    super.initState();
    final vote = widget.controller.state.singleVote;
    _nickname = TextEditingController(text: vote.nickname);
    _current = TextEditingController(text: '${vote.current}');
    _target = TextEditingController(text: '${vote.target}');
  }

  @override
  void dispose() {
    _nickname.dispose();
    _current.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _changeAvatar() async {
    final path = await pickAndCropAvatarPath(context);
    if (path == null) return;
    widget.controller.update(
      (s) => s.copyWith(singleVote: s.singleVote.copyWith(avatarPath: path)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final state = widget.controller.state;
        final enabled = state.pkMode == PkMode.singleVote;
        return ConsoleCard(
          title: '8. 单人拉票血条',
          borderColor: const Color(0xFFF0569E),
          children: [
            ConsoleSelectButton(
              key: const Key('singleVoteToggle'),
              label: enabled ? '已开启' : '开启',
              selected: enabled,
              onTap: widget.controller.toggleSingleVote,
              height: 34,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                GestureDetector(
                  onTap: _changeAvatar,
                  child: AvatarView(
                    path: state.singleVote.avatarPath,
                    fallbackAsset: 'assets/console/dg.jpeg',
                    size: 50,
                    dottedBorder: true,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ConsoleInput(
                    controller: _nickname,
                    hint: '昵称',
                    label: '昵称',
                    onChanged: (v) => widget.controller.update(
                      (s) => s.copyWith(
                        singleVote: s.singleVote.copyWith(nickname: v),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const ConsoleInlineLabel('当前', width: 44),
                Expanded(
                  child: ConsoleInput(
                    controller: _current,
                    keyboardType: TextInputType.number,
                    onChanged: (v) {
                      final value = int.tryParse(v.trim());
                      if (value == null) return;
                      widget.controller.update(
                        (s) => s.copyWith(
                          singleVote: s.singleVote.copyWith(current: value),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const ConsoleInlineLabel('目标', width: 44),
                Expanded(
                  child: ConsoleInput(
                    controller: _target,
                    keyboardType: TextInputType.number,
                    onChanged: (v) {
                      final value = int.tryParse(v.trim());
                      if (value == null) return;
                      widget.controller.update(
                        (s) => s.copyWith(
                          singleVote: s.singleVote.copyWith(target: value),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
