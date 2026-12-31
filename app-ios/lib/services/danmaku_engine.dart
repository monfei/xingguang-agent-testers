import 'dart:math';

import '../data/system_danmaku_data.dart';
import '../models/custom_danmaku.dart';

class DanmakuItem {
  final int level;
  final int fanClub;

  /// 璀璨段位徽章（段位 R 图标，本地 RankBadge）。
  final bool isVip;
  final bool isAdmin;

  /// 会员徽章（1.1.55 hasMember → assets/console/member.png）。
  final bool hasMember;

  /// 段位勋章 1-5（黄金/铂金/钻石/星耀/王者；默认 3=钻石）。
  final int rankTier;

  /// 主播弹幕（1.1.55 isHostDanmaku → assets/room/streamer.png）。
  final bool isHost;

  final String nickname;
  final String content;

  /// Own message sent from this device (原版 self=true, 显示金色“我”前缀).
  final bool isSelf;

  /// Gift chat message fields (原版 self && giftName 时渲染礼物气泡).
  final String? giftName;
  final String? giftIcon;
  final int? giftCount;

  /// 系统公告（直播间欢迎/理性消费提示），样式为半透明圆角提示框。
  final bool isNotice;

  const DanmakuItem({
    required this.level,
    required this.fanClub,
    required this.isVip,
    required this.isAdmin,
    required this.nickname,
    required this.content,
    this.hasMember = false,
    this.rankTier = 3,
    this.isHost = false,
    this.isSelf = false,
    this.giftName,
    this.giftIcon,
    this.giftCount,
    this.isNotice = false,
  });

  factory DanmakuItem.fromCustom(CustomDanmaku item) => DanmakuItem(
        level: item.level,
        fanClub: item.fanClub,
        isVip: item.isVip,
        isAdmin: item.isAdmin,
        nickname: item.nickname,
        content: item.content,
      );
}

class DanmakuEngine {
  DanmakuEngine({Random? random}) : _random = random ?? Random();

  final Random _random;

  /// 1.1.55 主播弹幕（isHostDanmaku + streamer.png 徽章）使用的主播昵称，
  /// 由 DanmakuLayer 在每次生成前同步为控制台「主播信息」昵称。
  String hostNickname = '主播';

  static const int baseTravelMs = 6000;

  /// 1.1.55 直播间互动类弹幕内容（点赞/进入/关注/分享）。
  static const List<String> eventContents = ['为主播点赞了', '来了', '关注了主播', '分享了直播'];

  /// 1.1.55 系统弹幕：100 个昵称池 + 16 条短语 + 8 个 emoji（30% 概率发纯 emoji）
  /// + 互动类内容 + 少量主播弹幕（主播徽章）。
  DanmakuItem nextSystem() {
    var nickname = fakeUserNicknames[_random.nextInt(fakeUserNicknames.length)];
    final isHost = _random.nextInt(100) < 4;
    final String content;
    if (isHost) {
      nickname = hostNickname;
      content = fakeDanmakuContents[_random.nextInt(fakeDanmakuContents.length)];
    } else if (_random.nextDouble() < 0.3) {
      final count = 1 + _random.nextInt(3);
      content = List<String>.generate(
        count,
        (_) => fakeDanmakuEmojis[_random.nextInt(fakeDanmakuEmojis.length)],
      ).join();
    } else if (_random.nextInt(100) < 12) {
      content = eventContents[_random.nextInt(eventContents.length)];
    } else {
      content =
          fakeDanmakuContents[_random.nextInt(fakeDanmakuContents.length)];
    }
    return DanmakuItem(
      level: _randomLevel(),
      // 1.1.55：粉丝团 10-16 级随机出现（约一半用户没有）。
      fanClub: _random.nextDouble() < 0.5 ? 10 + _random.nextInt(7) : 0,
      // 段位（璀璨段位）与会员徽章各自随机出现。
      isVip: _random.nextInt(100) < 40,
      hasMember: _random.nextDouble() < 0.5,
      isAdmin: _random.nextInt(30) == 0,
      isHost: isHost,
      nickname: nickname,
      content: content,
    );
  }

  /// 1.1.55 等级分布：95% 1-30，4% 31-45，1% 46-75。
  int _randomLevel() {
    final r = _random.nextDouble();
    if (r < 0.95) return 1 + _random.nextInt(30);
    if (r < 0.99) return 31 + _random.nextInt(15);
    return 46 + _random.nextInt(30);
  }

  /// Time between two generated danmaku; zero when scrolling is paused.
  Duration spawnInterval({required int baseMs, required double speed}) {
    if (speed <= 0) return Duration.zero;
    final ms = (baseMs / speed).round().clamp(150, 30000);
    return Duration(milliseconds: ms);
  }

  /// How long one danmaku takes to travel; zero when scrolling is paused.
  Duration travelDuration(double speed) {
    if (speed <= 0) return Duration.zero;
    final ms = (baseTravelMs / speed).round().clamp(300, 60000);
    return Duration(milliseconds: ms);
  }
}
