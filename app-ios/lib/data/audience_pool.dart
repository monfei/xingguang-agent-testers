import 'dart:math';

import '../models/live_interactions.dart';

/// 对齐 1.1.55：在线观众面板的本地模拟观众生成。
///
/// 1.1.55 的在线观众页（非“全部观众”tab，而是贡献榜/高等级/千钻贡献/星守护
/// 4 个分栏）会本地随机生成约 100 个观众：
/// - 昵称：304 个昵称池随机取 100 个（assets/config/audience_nicknames.json）；
/// - 头像：botavatar/avatars/1 (1..100).jpeg；
/// - 等级：19 个高等级（41-75 级），其余 80 个为 10-30 级；
/// - 粉丝团 / 会员 / 星守护：随机少量（对齐原版生成逻辑）。
const int kSimulatedAudienceCount = 100;
const int kSimulatedHighLevelCount = 19;
const int kHighLevelThreshold = 40;
const int kThousandDiamondThreshold = 1000;
const int kSimulatedMemberCount = 6;
const int kSimulatedFanClubCount = 29;
const int kSimulatedStarGuardCount = 4;

/// 生成 1.1.55 风格的模拟观众列表。
List<AudienceMember> generateSimulatedAudience(
  List<String> nicknamePool, {
  Random? random,
}) {
  final rng = random ?? Random();
  final names = List<String>.from(nicknamePool)..shuffle(rng);
  final total = kSimulatedAudienceCount;

  // 6 个会员（1.1.55 生成 Set<int>(6)）。
  final memberIndexes = <int>{};
  while (memberIndexes.length < kSimulatedMemberCount) {
    memberIndexes.add(rng.nextInt(total));
  }

  // 4 个星守护（1.1.55 生成 Set<int>(4)）。
  final starGuardIndexes = <int>{};
  while (starGuardIndexes.length < kSimulatedStarGuardCount) {
    starGuardIndexes.add(rng.nextInt(total));
  }

  // 29 个粉丝团等级 10-20（1.1.55 生成 Map<int,int>(29) 值域 10..20）。
  final fanIndexes = <int>{};
  while (fanIndexes.length < kSimulatedFanClubCount) {
    fanIndexes.add(rng.nextInt(total));
  }

  final viewers = <AudienceMember>[];
  for (var i = 0; i < total; i++) {
    final isHigh = i < kSimulatedHighLevelCount;
    final level = isHigh ? 41 + rng.nextInt(35) : 10 + rng.nextInt(21);
    final fanLevel = fanIndexes.contains(i) ? 10 + rng.nextInt(11) : 0;
    // 贡献值：高等级和部分普通观众达到千钻贡献门槛。
    final score = isHigh || rng.nextInt(5) == 0
        ? kThousandDiamondThreshold + rng.nextInt(9000)
        : rng.nextInt(kThousandDiamondThreshold);
    viewers.add(
      AudienceMember(
        rank: i + 1,
        seatIndex: -1,
        nickname: names.isNotEmpty ? names[i % names.length] : '神秘人',
        score: score,
        fallbackAvatar: 'assets/botavatar/avatars/1 (${i + 1}).jpeg',
        payLevel: level,
        fansLevel: fanLevel,
        isMember: memberIndexes.contains(i),
        isAdmin: false,
        isStarGuard: starGuardIndexes.contains(i),
      ),
    );
  }
  return viewers;
}
