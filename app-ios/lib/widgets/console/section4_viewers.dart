import 'package:flutter/material.dart';
import '../../services/avatar_upload_helper.dart';
import 'package:flutter/services.dart';

import '../../models/room_state.dart';

import '../../state/room_controller.dart';
import '../room/avatar_view.dart';
import 'console_widgets.dart';

class Section4Viewers extends StatefulWidget {
  const Section4Viewers({super.key, required this.controller});

  final RoomController controller;

  @override
  State<Section4Viewers> createState() => _Section4ViewersState();
}

class _Section4ViewersState extends State<Section4Viewers> {
  late final TextEditingController _online;

  @override
  void initState() {
    super.initState();
    _online = TextEditingController(
      text: '${widget.controller.state.viewers.onlineCount}',
    );
  }

  @override
  void dispose() {
    _online.dispose();
    super.dispose();
  }

  Future<void> _changeAvatar(int index) async {
    final path = await pickAndCropAvatarPath(context);
    if (path == null) return;
    widget.controller.update((s) {
      final list = List<String?>.from(s.viewers.avatarPaths);
      list[index] = path;
      return s.copyWith(viewers: s.viewers.copyWith(avatarPaths: list));
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final viewers = widget.controller.state.viewers;
        return ConsoleCard(
          title: '4. 观众席（在线人数）',
          borderColor: const Color(0xFFF0569E),
          children: [
            Row(
              children: [
                const ConsoleInlineLabel('在线人数', width: 72),
                Expanded(
                  child: ConsoleInput(
                    key: const Key('onlineCountField'),
                    controller: _online,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    onChanged: (v) {
                      final raw = int.tryParse(v.trim());
                      if (raw == null) return;
                      final count = raw.clamp(0, ViewersState.maxOnlineCount);
                      if (count != raw) {
                        _online.text = '$count';
                        _online.selection = TextSelection.collapsed(
                          offset: _online.text.length,
                        );
                      }
                      widget.controller.update(
                        (s) => s.copyWith(
                          viewers: s.viewers.copyWith(onlineCount: count),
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
                for (var i = 0; i < 3; i++) ...[
                  GestureDetector(
                    key: Key('viewerAvatar$i'),
                    onTap: () => _changeAvatar(i),
                    child: AvatarView(
                      path: viewers.avatarPaths[i],
                      fallbackAsset: const [
                        'assets/console/viewer_1.png',
                        'assets/console/viewer_2.png',
                        'assets/room/viewer_3.png',
                      ][i % 3],
                      size: 48,
                      borderRadius: 13,
                      dottedBorder: true,
                    ),
                  ),
                  if (i < 2) const SizedBox(width: 12),
                ],
              ],
            ),
          ],
        );
      },
    );
  }
}
