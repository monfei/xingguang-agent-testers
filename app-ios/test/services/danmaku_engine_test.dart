import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/custom_danmaku.dart';
import 'package:xingguangzhilian/data/system_danmaku_data.dart';
import 'package:xingguangzhilian/services/danmaku_engine.dart';

void main() {
  group('DanmakuEngine', () {
    final engine = DanmakuEngine(random: Random(42));

    test('spawn interval scales inversely with speed', () {
      expect(engine.spawnInterval(baseMs: 3000, speed: 1.0),
          const Duration(milliseconds: 3000));
      expect(engine.spawnInterval(baseMs: 3000, speed: 2.0),
          const Duration(milliseconds: 1500));
      expect(engine.spawnInterval(baseMs: 3000, speed: 0.5),
          const Duration(milliseconds: 6000));
      expect(engine.spawnInterval(baseMs: 3000, speed: 0),
          Duration.zero);
    });

    test('travel duration scales inversely with speed', () {
      expect(engine.travelDuration(1.0), const Duration(milliseconds: 6000));
      expect(engine.travelDuration(2.0), const Duration(milliseconds: 3000));
      expect(engine.travelDuration(0.5), const Duration(milliseconds: 12000));
      expect(engine.travelDuration(0), Duration.zero);
    });

    test('nextSystem always produces valid field ranges', () {
      for (var i = 0; i < 300; i++) {
        final item = engine.nextSystem();
        expect(item.level, inInclusiveRange(0, 75));
        expect(item.fanClub, inInclusiveRange(0, 20));
        expect(item.nickname, isNotEmpty);
        expect(item.content, isNotEmpty);
      }
    });

    test('1.1.55 pools: 100 nicknames, 16 phrases, 8 emojis, robot gifts', () {
      expect(fakeUserNicknames.length, 100);
      expect(fakeDanmakuContents.length, 16);
      expect(fakeDanmakuEmojis.length, 8);
      expect(robotGiftNames, ['小心心', '玫瑰', '抖音', '人气票']);
    });

    test('nextSystem covers emoji content, interactions and host messages', () {
      final e = DanmakuEngine(random: Random(3))..hostNickname = '主播小红';
      var emojiOnly = 0;
      var events = 0;
      var host = 0;
      var members = 0;
      for (var i = 0; i < 800; i++) {
        final item = e.nextSystem();
        if (fakeDanmakuEmojis.any((m) => item.content.contains(m))) {
          emojiOnly++;
        }
        if (DanmakuEngine.eventContents.contains(item.content)) events++;
        if (item.isHost) {
          host++;
          expect(item.nickname, '主播小红');
        }
        if (item.hasMember) members++;
        expect(item.level, inInclusiveRange(1, 75));
      }
      expect(emojiOnly, greaterThan(0));
      expect(events, greaterThan(0));
      expect(host, greaterThan(0));
      expect(members, greaterThan(0));
      expect(members, lessThan(800));
    });

    test('fromCustom maps all fields', () {
      const custom = CustomDanmaku(
        level: 75,
        fanClub: 20,
        isVip: true,
        isAdmin: true,
        nickname: '极光之恋',
        content: '你好啊',
      );
      final item = DanmakuItem.fromCustom(custom);
      expect(item.level, 75);
      expect(item.fanClub, 20);
      expect(item.isVip, isTrue);
      expect(item.isAdmin, isTrue);
      expect(item.nickname, '极光之恋');
      expect(item.content, '你好啊');
    });
  });
}
