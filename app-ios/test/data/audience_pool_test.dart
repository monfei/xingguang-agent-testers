import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/data/audience_pool.dart';

void main() {
  group('generateSimulatedAudience (1.1.55)', () {
    final pool = List<String>.generate(304, (i) => '观众$i');

    test('generates 100 viewers with 1.1.55 pools and distributions', () {
      final viewers = generateSimulatedAudience(pool, random: Random(7));
      expect(viewers.length, kSimulatedAudienceCount);
      expect(kSimulatedAudienceCount, 100);
      expect(kSimulatedHighLevelCount, 19);
      expect(kSimulatedMemberCount, 6);
      expect(kSimulatedFanClubCount, 29);
      expect(kSimulatedStarGuardCount, 4);

      var high = 0;
      var normal = 0;
      var members = 0;
      var fans = 0;
      var guards = 0;
      for (var i = 0; i < viewers.length; i++) {
        final v = viewers[i];
        expect(v.nickname, startsWith('观众'));
        expect(v.fallbackAvatar, 'assets/botavatar/avatars/1 (${i + 1}).jpeg');
        if (v.payLevel >= 41 && v.payLevel <= 75) {
          high++;
        } else if (v.payLevel >= 10 && v.payLevel <= 30) {
          normal++;
        } else {
          fail('unexpected level ${v.payLevel}');
        }
        if (v.isMember) members++;
        if (v.fansLevel >= 10 && v.fansLevel <= 20) fans++;
        if (v.isStarGuard) guards++;
        expect(v.seatIndex, -1);
      }
      expect(high, 19);
      expect(normal, 81);
      expect(members, 6);
      expect(fans, 29);
      expect(guards, 4);
      // 每个生成的观众分数可用于 千钻贡献 分栏（门槛 1000）。
      expect(
        viewers.where((v) => v.score >= kThousandDiamondThreshold).length,
        greaterThan(0),
      );
    });

    test('handles a short nickname pool without crashing', () {
      final viewers = generateSimulatedAudience(['只有一个人'], random: Random(1));
      expect(viewers.length, 100);
      expect(viewers.every((v) => v.nickname == '只有一个人'), isTrue);
    });
  });
}
