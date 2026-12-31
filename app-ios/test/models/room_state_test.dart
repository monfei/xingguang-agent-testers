import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/custom_danmaku.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/models/room_state.dart';

void main() {
  test('old v1 saved default onlineCount 4000 migrates to 100000', () {
    final legacy = RoomState.fromJson({
      'version': 1,
      'viewers': {'onlineCount': 4000, 'avatarPaths': [null, null, null]},
    });
    expect(legacy.viewers.onlineCount, 100000);
    final custom = RoomState.fromJson({
      'version': 1,
      'viewers': {'onlineCount': 12345, 'avatarPaths': [null, null, null]},
    });
    expect(custom.viewers.onlineCount, 12345);
    final current = RoomState.fromJson({
      'version': 2,
      'viewers': {'onlineCount': 4000, 'avatarPaths': [null, null, null]},
    });
    expect(current.viewers.onlineCount, 4000);
  });
  group('RoomState', () {
    test('initial values match the original app defaults', () {
      final s = RoomState.initial();
      expect(s.anchor.nickname, '极光之恋博主');
      expect(s.anchor.likes, 9999);
      expect(s.anchor.fanClubLevel, 20);
      expect(s.viewers.onlineCount, 100000);
      expect(s.viewers.avatarPaths.length, 3);
      expect(s.me.nickname, '极光之恋');
      expect(s.ranks.rank2Nickname, '神秘人 · 泽');
      expect(s.ranks.rank3Nickname, '神秘人74521');
      expect(s.ranks.entries.length, 3);
      expect(s.singleVote.current, 0);
      expect(s.singleVote.target, 30000);
      expect(s.teamPk.left.nickname, '琪琪宝贝');
      expect(s.teamPk.right.nickname, '龙儿🐉');
      expect(s.group.members.map((m) => m.nickname).toList(),
          ['琪琪宝贝', '龙儿🐉', '琦琦宝']);
      expect(s.display.danmakuSpeed, 1.0);
      expect(s.display.danmakuIntervalMs, 3000);
      expect(s.giftTray, GiftTrayStyle.apexKing);
      expect(s.pkMode, PkMode.none);
      expect(s.group.mode, GroupMode.none);
      expect(s.customDanmaku, isNull);
      expect(s.iconVariant, AppIconVariant.defaultIcon);
    });

    test('onlineCount is capped at 100000', () {
      expect(ViewersState(onlineCount: 150000).onlineCount, 100000);
      expect(ViewersState(onlineCount: -5).onlineCount, 0);
      final restored = ViewersState.fromJson({'onlineCount': 999999});
      expect(restored.onlineCount, 100000);
      final copied = ViewersState().copyWith(onlineCount: 120000);
      expect(copied.onlineCount, 100000);
    });

    test('toJson/fromJson roundtrip preserves state', () {
      final original = RoomState.initial().copyWith(
        background: const BackgroundState(
            kind: BackgroundKind.image, path: '/tmp/bg.png'),
        anchor: RoomState.initial().anchor.copyWith(
            nickname: '测试主播', likes: 123, avatarPath: '/tmp/a.png'),
        viewers: ViewersState(onlineCount: 888, avatarPaths: ['v1', null, 'v3']),
        customDanmaku: const [
          CustomDanmaku(
              level: 5,
              fanClub: 2,
              isVip: true,
              isAdmin: false,
              nickname: '小A',
              content: '测试'),
        ],
        pkMode: PkMode.singleVote,
        display: const DisplayState(
            classicExhibit: true, danmakuSpeed: 2.5, luckyBag: true),
        iconVariant: AppIconVariant.dylogo,
      );
      final json = jsonDecode(jsonEncode(original.toJson()));
      final restored = RoomState.fromJson(json as Map<String, dynamic>);
      expect(jsonEncode(restored.toJson()), jsonEncode(original.toJson()));
      expect(restored.customDanmaku!.single.content, '测试');
      expect(restored.display.danmakuSpeed, 2.5);
      expect(restored.iconVariant, AppIconVariant.dylogo);
    });

    test('fromJson tolerates missing or malformed fields', () {
      final s = RoomState.fromJson({
        'background': 'bad',
        'anchor': {'likes': 'oops'},
        'viewers': {'avatarPaths': ['only-one']},
        'display': {'danmakuSpeed': 99, 'danmakuIntervalMs': 10},
      });
      expect(s.background.kind, BackgroundKind.defaultHint);
      expect(s.anchor.likes, 9999);
      expect(s.viewers.avatarPaths.length, 3);
      expect(s.viewers.avatarPaths[0], 'only-one');
      expect(s.display.danmakuSpeed, 4.0);
      expect(s.display.danmakuIntervalMs, 2000);
    });

    test('playlist background roundtrips and exposes pause capability', () {
      const bg = BackgroundState(
        kind: BackgroundKind.image,
        path: 'https://example.test/a.jpg',
        playlist: [
          BackgroundMedia(
            kind: BackgroundKind.image,
            path: 'https://example.test/a.jpg',
          ),
          BackgroundMedia(
            kind: BackgroundKind.video,
            path: 'https://example.test/b.webm',
            loopMuted: true,
          ),
          BackgroundMedia(
            kind: BackgroundKind.video,
            path: 'https://example.test/c.webm',
            loopMuted: true,
          ),
        ],
      );
      expect(bg.isPlaylist, isTrue);
      expect(bg.canPause, isTrue);
      final restored = BackgroundState.fromJson(
        jsonDecode(jsonEncode(bg.toJson())) as Map<String, dynamic>,
      );
      expect(restored.isPlaylist, isTrue);
      expect(restored.playlist.length, 3);
      expect(restored.playlist[1].kind, BackgroundKind.video);
      expect(restored.playlist[1].path, 'https://example.test/b.webm');
      expect(restored.playlist[1].loopMuted, isTrue);
      expect(restored.toJson()['playlist'], bg.toJson()['playlist']);

      // 单张动态壁纸循环播放可暂停；直播采集流不在此列。
      expect(
        const BackgroundState(
          kind: BackgroundKind.video,
          path: 'https://example.test/wp.webm',
          loopMuted: true,
        ).canPause,
        isTrue,
      );
      expect(
        const BackgroundState(
          kind: BackgroundKind.video,
          path: 'D:/videos/local.mp4',
        ).canPause,
        isTrue,
      );
      expect(
        const BackgroundState(
          kind: BackgroundKind.video,
          path: 'https://example.test/live/stream.flv',
        ).canPause,
        isFalse,
      );
      expect(
        const BackgroundState(
          kind: BackgroundKind.image,
          path: 'https://example.test/a.jpg',
        ).canPause,
        isFalse,
      );
    });

    test('fromJson tolerates wrong-typed nested values without throwing', () {
      final s = RoomState.fromJson({
        'background': {'kind': 1, 'path': 42},
        'viewers': {'avatarPaths': [123, null, true]},
        'customDanmaku': [
          {'level': 'x', 'fanClub': 99, 'isVip': 'yes', 'nickname': 5}
        ],
        'display': {'danmakuSpeed': 0, 'autoGift': true},
      });
      expect(s.background.kind, BackgroundKind.defaultHint);
      expect(s.background.path, isNull);
      expect(s.viewers.avatarPaths, [null, null, null]);
      expect(s.customDanmaku!.single.level, 0);
      expect(s.customDanmaku!.single.fanClub, 20);
      expect(s.customDanmaku!.single.isVip, isFalse);
      expect(s.customDanmaku!.single.nickname, '');
      expect(s.display.danmakuSpeed, 0.0);
      expect(s.display.autoGift, isFalse);
    });
  });
}
