import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/custom_danmaku.dart';

void main() {
  group('parseCustomDanmaku', () {
    test('parses valid multiline input and skips blank lines', () {
      const input =
          '75@0@0@1@极光之恋@你好啊\n\n15@20@1@0@秋刀鱼@哈哈哈\n0@0@0@0@匿名用户@路过';
      final items = parseCustomDanmaku(input);
      expect(items.length, 3);
      expect(items[0].level, 75);
      expect(items[0].isAdmin, isTrue);
      expect(items[0].nickname, '极光之恋');
      expect(items[0].content, '你好啊');
      expect(items[1].fanClub, 20);
      expect(items[1].isVip, isTrue);
      expect(items[2].level, 0);
    });

    test('keeps @ inside the content field', () {
      final items = parseCustomDanmaku('1@2@0@0@昵称@a@b@c');
      expect(items.single.content, 'a@b@c');
    });

    test('reports 1-based line number for invalid level', () {
      expect(
        () => parseCustomDanmaku('1@0@0@0@a@b\n76@0@0@0@a@b'),
        throwsA(isA<CustomDanmakuParseException>()
            .having((e) => e.line, 'line', 2)
            .having((e) => e.message, 'message', contains('等级'))),
      );
    });

    test('rejects fanClub outside 0-20', () {
      expect(
        () => parseCustomDanmaku('1@21@0@0@a@b'),
        throwsA(isA<CustomDanmakuParseException>()
            .having((e) => e.message, 'message', contains('粉丝团'))),
      );
    });

    test('rejects non 0/1 vip flag', () {
      expect(
        () => parseCustomDanmaku('1@0@2@0@a@b'),
        throwsA(isA<CustomDanmakuParseException>()
            .having((e) => e.message, 'message', contains('段位'))),
      );
    });

    test('rejects missing fields', () {
      expect(() => parseCustomDanmaku('1@2@3@4@5'),
          throwsA(isA<CustomDanmakuParseException>()));
    });

    test('accepts full-width at sign from Chinese keyboards', () {
      final items = parseCustomDanmaku('1＠2＠1＠0＠a＠b');
      expect(items, hasLength(1));
      expect(items.single.nickname, 'a');
      expect(items.single.content, 'b');
    });

    test('rejects empty nickname or content', () {
      expect(() => parseCustomDanmaku('1@0@0@0@@b'),
          throwsA(isA<CustomDanmakuParseException>()));
      expect(() => parseCustomDanmaku('1@0@0@0@a@ '),
          throwsA(isA<CustomDanmakuParseException>()));
    });

    test('toLine roundtrips through the parser', () {
      const item = CustomDanmaku(
        level: 34,
        fanClub: 12,
        isVip: true,
        isAdmin: true,
        nickname: '土豪大哥',
        content: '这是很长的内容',
      );
      final parsed = parseCustomDanmaku(item.toLine()).single;
      expect(parsed, item);
    });
  });
}
