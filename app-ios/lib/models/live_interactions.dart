// 原版 v1.1.71 `models/live_interactions.dart` 的本地实现：
// 直播间观众席（在线观众）面板使用的成员与近期互动数据模型。

enum LiveInteractionKind { like, enter, follow }

class LiveInteraction {
  const LiveInteraction({
    required this.kind,
    required this.nickname,
    this.avatarPath,
  });

  final LiveInteractionKind kind;
  final String nickname;
  final String? avatarPath;

  String get actionText => switch (kind) {
        LiveInteractionKind.like => '为主播点赞了',
        LiveInteractionKind.enter => '来了',
        LiveInteractionKind.follow => '关注了主播',
      };

  /// 从实时弹幕内容中识别互动事件（等价于原版 WebcastLikeMessage /
  /// WebcastMemberMessage / WebcastSocialMessage 的映射）；普通聊天返回 null。
  static LiveInteraction? tryParse(
    String nickname,
    String content, {
    String? avatarPath,
  }) {
    final text = content.trim();
    if (text.isEmpty) return null;
    if (text.contains('关注了主播') || text == '关注') {
      return LiveInteraction(
        kind: LiveInteractionKind.follow,
        nickname: nickname,
        avatarPath: avatarPath,
      );
    }
    if (text.contains('为主播点赞') || text == '点赞了' || text == '点赞') {
      return LiveInteraction(
        kind: LiveInteractionKind.like,
        nickname: nickname,
        avatarPath: avatarPath,
      );
    }
    if (text == '来了' || text == '来啦' || (text.endsWith('来了') && text.length <= 6)) {
      return LiveInteraction(
        kind: LiveInteractionKind.enter,
        nickname: nickname,
        avatarPath: avatarPath,
      );
    }
    return null;
  }
}

class AudienceMember {
  const AudienceMember({
    required this.rank,
    required this.seatIndex,
    required this.nickname,
    required this.score,
    this.avatarPath,
    this.fallbackAvatar = 'assets/room/smr.png',
    this.frameAsset,
    this.payLevel = 0,
    this.fansLevel = 0,
    this.isMember = false,
    this.isAdmin = false,
    this.isStarGuard = false,
    this.isSelf = false,
  });

  final int rank;
  final int seatIndex;
  final String nickname;
  final int score;
  final String? avatarPath;
  final String fallbackAvatar;
  final String? frameAsset;
  final int payLevel;
  final int fansLevel;
  final bool isMember;
  final bool isAdmin;
  final bool isStarGuard;
  final bool isSelf;
}
