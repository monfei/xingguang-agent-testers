import 'package:flutter/material.dart';

import '../../models/enums.dart';
import '../../models/room_state.dart';
import 'avatar_view.dart';

/// 团播模式 / 语音厅成员展示（对齐 1.1.55：无整块黑色面板，
/// 三名成员横向排列，头像 + 半透明昵称胶囊）。
class GroupOverlay extends StatelessWidget {
  const GroupOverlay({super.key, required this.state});

  final RoomState state;

  @override
  Widget build(BuildContext context) {
    final mode = state.group.mode;
    if (mode == GroupMode.none) return const SizedBox.shrink();
    final isVoice = mode == GroupMode.voiceHall;
    return Row(
      key: Key(isVoice ? 'voiceHallOverlay' : 'teamGroupOverlay'),
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < state.group.members.length; i++)
          _MemberSeat(member: state.group.members[i], isVoice: isVoice),
      ],
    );
  }
}

class _MemberSeat extends StatelessWidget {
  const _MemberSeat({required this.member, required this.isVoice});

  final GroupMember member;
  final bool isVoice;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            AvatarView(
              path: member.avatarPath,
              fallbackAsset: 'assets/console/group-streaming-avatars-1.png',
              size: 42,
              borderRadius: 10,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.85),
                width: 1.2,
              ),
            ),
            if (isVoice)
              Positioned(
                right: -4,
                bottom: -4,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: const BoxDecoration(
                    color: Color(0xFF4DA3FF),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.mic,
                    size: 11,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          constraints: const BoxConstraints(maxWidth: 86),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.36),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            member.nickname,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 11),
          ),
        ),
      ],
    );
  }
}
