import 'package:flutter/material.dart';

import '../../data/asset_presets.dart';
import '../../models/enums.dart';
import '../../models/room_state.dart';
import 'avatar_view.dart';
import 'room_user_avatar.dart';

class ContributionPanel extends StatelessWidget {
  const ContributionPanel({super.key, required this.state});

  final RoomState state;

  String _title(AudiencePanelType type) => switch (type) {
        AudiencePanelType.contribution => '贡献榜',
        AudiencePanelType.highLevel => '高等级',
        AudiencePanelType.thousandDiamond => '千钻贡献',
        AudiencePanelType.starGuard => '星守护',
      };

  @override
  Widget build(BuildContext context) {
    final ranks = state.ranks;
    final nicknames = [
      state.me.nickname,
      ranks.rank2Nickname,
      ranks.rank3Nickname,
    ];
    final colors = [
      const Color(0xFFFF5A6E),
      const Color(0xFFFFA24D),
      const Color(0xFFFFD24D),
    ];
    final prefix = ['榜一', '榜二', '榜三'];
    return Container(
      width: 224,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.emoji_events,
                  color: Color(0xFFFFC44D), size: 16),
              const SizedBox(width: 4),
              Text(
                _title(ranks.panelType),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  if (i == 0)
                    RoomUserAvatar(
                      key: const Key('rank1UserAvatar'),
                      avatarPath: state.me.avatarPath,
                      level: state.me.level,
                      size: 36,
                    )
                  else
                    _FramedAvatar(
                      path: state.viewers.avatarPaths[i],
                      fallbackAsset: defaultRankAvatars[i],
                      frameAsset: ranks.entries[i].frameAsset ??
                          defaultAvatarFrames[i],
                    ),
                  const SizedBox(width: 6),
                  Text(prefix[i],
                      style: TextStyle(
                          color: colors[i],
                          fontSize: 11,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Text(
                      nicknames[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                  Text(
                    '${ranks.entries[i].votes}',
                    style: const TextStyle(
                        color: Color(0xFFFFD24D), fontSize: 11),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _FramedAvatar extends StatelessWidget {
  const _FramedAvatar({
    required this.path,
    required this.fallbackAsset,
    required this.frameAsset,
  });

  final String? path;
  final String fallbackAsset;
  final String frameAsset;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 36,
      height: 36,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AvatarView(path: path, fallbackAsset: fallbackAsset, size: 36),
          Image.asset(
            frameAsset,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
