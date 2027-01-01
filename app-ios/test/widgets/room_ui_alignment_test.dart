import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/captured_room.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/models/room_state.dart';
import 'package:xingguangzhilian/services/danmaku_engine.dart';
import 'package:xingguangzhilian/services/realtime_danmaku_service.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/widgets/gift_icon.dart';
import 'package:xingguangzhilian/widgets/console/section1_screen.dart';
import 'package:xingguangzhilian/widgets/room/avatar_view.dart';
import 'package:xingguangzhilian/widgets/room/bottom_bar.dart';
import 'package:xingguangzhilian/widgets/room/danmaku_layer.dart';
import 'package:xingguangzhilian/widgets/room/top_overlay.dart';

import '../helpers/test_harness.dart';

Finder findAsset(String assetName) => find.byWidgetPredicate(
  (w) =>
      w is Image &&
      w.image is AssetImage &&
      (w.image as AssetImage).assetName == assetName,
);

class _FixedDanmakuEngine extends DanmakuEngine {
  _FixedDanmakuEngine(this.item);

  final DanmakuItem item;

  @override
  DanmakuItem nextSystem() => item;
}

void main() {
  test('CapturedRoom parses original and current parse field names', () {
    final room = CapturedRoom.fromParseData('link', {
      'room': {
        'roomId': '123456',
        'anchor_name': '抖音主播',
        'anchor_avatar': 'https://example.test/a.png',
        'play_url': 'https://example.test/live.flv',
        'host_likes': '12000',
        'viewer_count': 25000,
        'viewer_avatars': [
          'https://example.test/v1.png',
          '',
          'https://example.test/v3.png',
        ],
      },
    });
    expect(room.nickname, '抖音主播');
    expect(room.avatarUrl, 'https://example.test/a.png');
    expect(room.streamUrl, 'https://example.test/live.flv');
    expect(room.likes, 12000);
    expect(room.userCount, 25000);
    expect(room.viewerAvatars, [
      'https://example.test/v1.png',
      null,
      'https://example.test/v3.png',
    ]);
  });

  test('CapturedRoom parses HLS/FLV candidates and selects web stream', () {
    final room = CapturedRoom.fromParseData('link', {
      'room': {
        'roomId': '123456',
        'streamUrl': 'https://example.test/default.m3u8',
        'hlsUrl': 'https://example.test/hls.m3u8',
        'flvUrl': 'https://example.test/flv.flv',
      },
    });
    expect(room.hlsUrl, 'https://example.test/hls.m3u8');
    expect(room.flvUrl, 'https://example.test/flv.flv');
    expect(room.streamUrl, 'https://example.test/default.m3u8');
    expect(room.webStreamUrl(preferHls: true), 'https://example.test/hls.m3u8');
    expect(room.webStreamUrl(preferHls: false), 'https://example.test/flv.flv');

    final snakeOnly = CapturedRoom.fromParseData('link', {
      'room': {
        'hls_url': 'https://example.test/a.m3u8',
        'flv_url': 'https://example.test/a.flv',
      },
    });
    expect(snakeOnly.hlsUrl, 'https://example.test/a.m3u8');
    expect(snakeOnly.flvUrl, 'https://example.test/a.flv');
    expect(
      snakeOnly.webStreamUrl(preferHls: false),
      'https://example.test/a.flv',
    );

    final hlsOnly = CapturedRoom.fromParseData('link', {
      'room': {
        'streamUrl': 'https://example.test/only.m3u8',
        'hlsUrl': 'https://example.test/only-hls.m3u8',
      },
    });
    expect(
      hlsOnly.webStreamUrl(preferHls: false),
      'https://example.test/only-hls.m3u8',
    );

    final legacy = CapturedRoom.fromParseData('link', {
      'room': {'play_url': 'https://example.test/live.flv'},
    });
    expect(
      legacy.webStreamUrl(preferHls: false),
      'https://example.test/live.flv',
    );
    expect(
      legacy.webStreamUrl(preferHls: true),
      'https://example.test/live.flv',
    );

    // iOS AVPlayer cannot play FLV: prefer HLS when available; Android keeps
    // the original streamUrl-first order.
    final flvFirst = CapturedRoom.fromParseData('link', {
      'room': {
        'streamUrl': 'https://example.test/first.flv',
        'hlsUrl': 'https://example.test/backup.m3u8',
        'flvUrl': 'https://example.test/first.flv',
      },
    });
    expect(
      flvFirst.nativeStreamUrl(isIOS: true),
      'https://example.test/backup.m3u8',
    );
    expect(
      flvFirst.nativeStreamUrl(isIOS: false),
      'https://example.test/first.flv',
    );
    expect(
      legacy.nativeStreamUrl(isIOS: true),
      'https://example.test/live.flv',
    );
  });

  test('applyCapturedRoom updates anchor avatar/likes and viewers', () {
    final controller = RoomController(
      MemoryRoomStore(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    controller.applyCapturedRoom(
      const CapturedRoom(
        input: 'link',
        roomId: '42',
        nickname: '采集主播',
        avatarUrl: 'https://example.test/avatar.png',
        streamUrl: 'https://example.test/live.m3u8',
        likes: 12000,
        userCount: 25000,
      ),
    );
    final s = controller.state;
    expect(s.capturedRoomId, '42');
    expect(s.anchor.nickname, '采集主播');
    expect(s.anchor.avatarPath, 'https://example.test/avatar.png');
    expect(s.anchor.likes, 12000);
    expect(s.viewers.onlineCount, 25000);
    expect(s.background.path, 'https://example.test/live.m3u8');

    // Missing likes falls back to 0；missing viewer count 保持当前在线人数
    // （默认 100000，不再被采集重置成 0/“—”）。
    controller.applyCapturedRoom(
      const CapturedRoom(input: 'link', roomId: '43', nickname: '无数据主播'),
    );
    expect(controller.state.anchor.likes, 0);
    expect(controller.state.viewers.onlineCount, 25000);
    final fresh = RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(fresh.dispose);
    expect(fresh.state.viewers.onlineCount, 100000);
    fresh.applyCapturedRoom(
      const CapturedRoom(input: 'link', roomId: '44', nickname: '无数据主播'),
    );
    expect(fresh.state.viewers.onlineCount, 100000);
  });

  test('formats likes and viewer counts like the original', () {
    expect(TopOverlay.formatLikes(9999), '9999本场点赞');
    expect(TopOverlay.formatLikes(10000), '1万本场点赞');
    expect(TopOverlay.formatLikes(12000), '1.2万本场点赞');
    expect(TopOverlay.formatViewerCount(null), '—');
    expect(TopOverlay.formatViewerCount(0), '—');
    expect(TopOverlay.formatViewerCount(4000), '4000');
    expect(TopOverlay.formatViewerCount(10000), '1万');
    // 一万以上整数万（无小数点，四舍五入），10 万及以上显示 10万+。
    expect(TopOverlay.formatViewerCount(25000), '3万');
    expect(TopOverlay.formatViewerCount(54874), '5万');
    expect(TopOverlay.formatViewerCount(99999), '10万+');
    expect(TopOverlay.formatViewerCount(100000), '10万+');
    expect(TopOverlay.formatViewerCount(250000), '10万+');
  });

  testWidgets('top overlay: Douyin layout with viewer avatars top-right', (
    tester,
  ) async {
    configurePhoneView(tester);
    final controller = RoomController(
      MemoryRoomStore(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      buildTestApp(
        controller: controller,
        home: Scaffold(
          body: TopOverlay(
            state: RoomState.initial().copyWith(
              anchor: const AnchorState(
                nickname: '星光主播',
                likes: 12000,
                fanClubLevel: 18,
                fanBadgeVersion: 2,
              ),
              viewers: ViewersState(onlineCount: 25000),
            ),
            onClose: () {},
            onOnlineTap: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('星光主播'), findsOneWidget);
    expect(find.text('1.2万本场点赞'), findsOneWidget);
    expect(findAsset('assets/fan_lv/v2/18.png'), findsOneWidget);
    // New anchor pill only shows the fan badge (no extra member icon).
    expect(findAsset('assets/console/member.png'), findsNothing);
    expect(find.text('3万'), findsOneWidget);
    // Viewer avatars sit in the top-right cluster like Douyin.
    expect(
      findAsset('assets/room/mysterious_person_level_7.png'),
      findsOneWidget,
    );
    expect(findAsset('assets/room/viewer_2.png'), findsOneWidget);
    expect(findAsset('assets/room/mysterious_person.png'), findsOneWidget);
    expect(find.text('小时榜'), findsOneWidget);
    expect(find.text('直播广场'), findsOneWidget);

    await tester.tap(find.text('小时榜'));
    await tester.pump();
    expect(find.text('人气榜'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'bottom bar: flat image icons (30px) and translucent input pill',
    (tester) async {
      configurePhoneView(tester);
      final controller = RoomController(
        MemoryRoomStore(),
        debounce: Duration.zero,
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        buildTestApp(
          controller: controller,
          home: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(8),
              child: BottomBar(aiEntryMode: AiEntryMode.smiley),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('chatInput')), findsOneWidget);
      expect(find.text('说点什么…'), findsOneWidget);
      expect(findAsset('assets/room/qa03.png'), findsOneWidget);
      expect(findAsset('assets/room/gift_heart_70.webp'), findsOneWidget);
      expect(findAsset('assets/room/qa04.png'), findsOneWidget);
      expect(findAsset('assets/room/smiley.png'), findsOneWidget);
      final input = tester.widget<Container>(
        find.byKey(const Key('chatInput')),
      );
      final decoration = input.decoration as BoxDecoration;
      expect(decoration.color, const Color.fromRGBO(36, 39, 55, 0.286));
      expect(decoration.borderRadius, BorderRadius.circular(24));
      final gift = tester.widget<Image>(findAsset('assets/room/qa03.png'));
      expect(gift.width, 40);
      // 原版式：头像在输入胶囊外左侧，胶囊占满剩余宽度，表情在胶囊内右侧。
      expect(find.byKey(const Key('inputAvatarButton')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('chatInput')),
          matching: find.byKey(const Key('inputAvatarButton')),
        ),
        findsNothing,
      );
      final pillSize = tester.getSize(find.byKey(const Key('chatInput')));
      // 图标按抖音放大到 40dp 后，输入胶囊仍占满剩余宽度（360dp 测试屏约 150dp）。
      expect(pillSize.width, greaterThan(140));
      // 礼物图标按原版 60.79 放大 40/35 后用 40 圆形裁剪，与爱心/分享圆形等大（对齐抖音）。
      final giftImg = tester.widget<Image>(
        findAsset('assets/room/gift_heart_70.webp'),
      );
      expect(giftImg.width, closeTo(69.47, 0.01));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('console can reset a picked background to the default hint', (
    tester,
  ) async {
    configurePhoneView(tester);
    final controller = RoomController(
      MemoryRoomStore(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    controller.update(
      (s) => s.copyWith(
        background: const BackgroundState(
          kind: BackgroundKind.image,
          path: '/tmp/old_screenshot.png',
        ),
      ),
    );
    await tester.pumpWidget(
      buildTestApp(
        controller: controller,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Section1Screen(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('resetBackgroundButton')));
    await tester.tap(find.byKey(const Key('resetBackgroundButton')));
    await tester.pump();
    expect(controller.state.background.kind, BackgroundKind.defaultHint);
    expect(controller.state.background.path, isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  test('parseDanmakuItem maps self and gift chat fields', () {
    final item = parseDanmakuItem({
      'level': 20,
      'fanLevel': 8,
      'hasMember': true,
      'isAdmin': false,
      'nickname': '测试用户',
      'content': '',
      'self': true,
      'giftName': '小心心',
      'giftIcon': 'exhibition/小心心.png',
      'giftCount': 3,
    });
    expect(item.isSelf, isTrue);
    expect(item.level, 20);
    expect(item.fanClub, 8);
    expect(item.isVip, isTrue);
    expect(item.content, '送出小心心');
    expect(item.giftName, '小心心');
    expect(item.giftIcon, 'exhibition/小心心.png');
    expect(item.giftCount, 3);
  });

  testWidgets('chat feed renders original style bubbles, tags and gift rows', (
    tester,
  ) async {
    configurePhoneView(tester);
    final controller = RoomController(
      MemoryRoomStore(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      buildTestApp(
        controller: controller,
        home: Scaffold(
          body: SizedBox(
            height: 240,
            width: 390,
            child: DanmakuLayer(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();
    controller.sendMyDanmaku('你好');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    // 用户自己的弹幕昵称前不再显示「我」字前缀。
    expect(find.textContaining('我  ', findRichText: true), findsNothing);
    expect(find.textContaining('极光之恋：', findRichText: true), findsOneWidget);
    expect(find.textContaining('你好', findRichText: true), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('danmaku area height is 9 rows tall instead of fixed 240', (
    tester,
  ) async {
    configurePhoneView(tester);
    final controller = RoomController(
      MemoryRoomStore(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    double? height;
    await tester.pumpWidget(
      buildTestApp(
        controller: controller,
        home: Builder(
          builder: (context) {
            height = DanmakuLayer.heightFor(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pump();
    final expectedRow = math.max(15 * math.min(390, 430) / 390, 13 * 1.23) + 6;
    expect(height, closeTo(expectedRow * DanmakuLayer.visibleRows, 0.01));
    expect(height, isNot(240));
    await tester.pumpWidget(const SizedBox());
  });

  test(
    'system danmaku presets always have level, with random rank/fan badges',
    () {
      final engine = DanmakuEngine(random: math.Random(7));
      var withFan = 0;
      var withMember = 0;
      var withoutFan = 0;
      var withoutMember = 0;
      for (var i = 0; i < 200; i++) {
        final item = engine.nextSystem();
        // 等级必有；粉丝团和会员段位随机出现，允许没有开通的用户。
        expect(item.level, inInclusiveRange(1, 75));
        expect(item.fanClub, inInclusiveRange(0, 20));
        if (item.fanClub > 0) {
          withFan++;
        } else {
          withoutFan++;
        }
        if (item.isVip) {
          withMember++;
        } else {
          withoutMember++;
        }
      }
      expect(withFan, greaterThan(0));
      expect(withoutFan, greaterThan(0));
      expect(withMember, greaterThan(0));
      expect(withoutMember, greaterThan(0));
    },
  );

  testWidgets(
    'chat bubbles render level, rank and fan badges in Douyin order',
    (tester) async {
      configurePhoneView(tester);
      final controller = RoomController(
        MemoryRoomStore(),
        debounce: Duration.zero,
      );
      addTearDown(controller.dispose);
      // 调慢刷屏间隔，31 秒内只生成一条预设弹幕，便于断言徽章顺序。
      controller.update(
        (s) => s.copyWith(display: s.display.copyWith(danmakuSpeed: 0.1)),
      );
      const item = DanmakuItem(
        level: 26,
        fanClub: 10,
        isVip: true,
        isAdmin: false,
        nickname: '独行侠',
        content: '已关注',
      );
      await tester.pumpWidget(
        buildTestApp(
          controller: controller,
          home: Scaffold(
            body: SizedBox(
              height: 240,
              width: 390,
              child: DanmakuLayer(
                controller: controller,
                engine: _FixedDanmakuEngine(item),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 31));
      await tester.pump();
      expect(find.byType(LevelBadge), findsOneWidget);
      expect(findAsset('assets/danmaku/level/level_26.png'), findsOneWidget);
      expect(find.byType(RankBadge), findsOneWidget);
      expect(findAsset('assets/danmaku/tier_diamond.png'), findsOneWidget);
      expect(findAsset('assets/console/member.png'), findsNothing);
      expect(findAsset('assets/fanlevel/10.png'), findsOneWidget);
      expect(find.textContaining('独行侠: ', findRichText: true), findsOneWidget);
      // 等级徽章紧跟气泡左侧（不再有原 CDN 失败留下的空白占位）。
      final fanFinder = findAsset('assets/fanlevel/10.png');
      final row = find
          .ancestor(of: fanFinder, matching: find.byType(Row))
          .first;
      final levelBadge = tester.getRect(
        find.descendant(of: row, matching: find.byType(LevelBadge)),
      );
      final rank = tester.getRect(find.byType(RankBadge));
      final fan = tester.getRect(fanFinder);
      // 顺序对齐抖音：荣誉等级 → 璀璨段位 → 粉丝团 → 管理。
      expect(rank.left, greaterThanOrEqualTo(levelBadge.right));
      expect(fan.left, greaterThanOrEqualTo(rank.right));
      // 抖音字体：13px、常规 w400、行高 1.23、字间距 0.05、昵称 #96EDFF。
      final rich = tester.widget<RichText>(
        find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText().contains('独行侠'),
        ),
      );
      final root = rich.text as TextSpan;
      expect(root.style?.fontSize, 13);
      expect(root.style?.fontWeight, FontWeight.w400);
      expect(root.style?.height, closeTo(1.23, 0.001));
      expect(root.style?.letterSpacing, 0.05);
      bool hasCyan(InlineSpan span) {
        if (span is! TextSpan) return false;
        if (span.style?.color == const Color(0xFF96EDFF)) return true;
        for (final child in span.children ?? const <InlineSpan>[]) {
          if (hasCyan(child)) return true;
        }
        return false;
      }

      expect(hasCyan(root), isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('own danmaku renders fan/rank/admin badges from my info', (
    tester,
  ) async {
    configurePhoneView(tester);
    final controller = RoomController(
      MemoryRoomStore(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    controller.update(
      (s) => s.copyWith(
        me: s.me.copyWith(
          level: 12,
          fanLevel: 7,
          isMember: true,
          isAdmin: true,
        ),
      ),
    );
    await tester.pumpWidget(
      buildTestApp(
        controller: controller,
        home: Scaffold(
          body: SizedBox(
            height: 240,
            width: 390,
            child: DanmakuLayer(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();
    controller.sendMyDanmaku('测试自己的徽章');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(LevelBadge), findsWidgets);
    expect(find.byType(RankBadge), findsOneWidget);
    expect(findAsset('assets/fanlevel/7.png'), findsOneWidget);
    expect(findAsset('assets/console/admin.png'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('chat [emoji] tokens render as chat71 images', (tester) async {
    configurePhoneView(tester);
    final controller = RoomController(
      MemoryRoomStore(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      buildTestApp(
        controller: controller,
        home: Scaffold(
          body: SizedBox(
            height: 240,
            width: 390,
            child: DanmakuLayer(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    controller.sendMyDanmaku('你好[调皮]');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('[调皮]', findRichText: true), findsNothing);
    expect(find.textContaining('你好', findRichText: true), findsOneWidget);
    final images = tester.widgetList<Image>(find.byType(Image));
    expect(
      images.any(
        (img) =>
            img.image is AssetImage &&
            (img.image as AssetImage).assetName == 'assets/chat71/11.png',
      ),
      isTrue,
    );
    await tester.pumpWidget(const SizedBox());
  });

  test('AvatarView prefers existing local absolute path over server path', () {
    // Android 本机头像路径以 /data/... 开头，不能当成服务端 /api 相对路径。
    final local = AvatarView.resolveProvider(
      '/data/user/0/com.xingguangzhilian.live/app_flutter/media/avatar.jpg',
      web: false,
      fileExists: (path) => path.startsWith('/data/'),
    );
    expect(local, isA<FileImage>());

    final relative = AvatarView.resolveProvider(
      '/api/chat/uploads/abc.png',
      web: false,
      fileExists: (_) => false,
    );
    expect(relative, isA<NetworkImage>());
    expect(
      (relative as NetworkImage).url,
      endsWith('/api/chat/uploads/abc.png'),
    );
    expect(
      AvatarView.resolveProvider(
        '/api/chat/uploads/abc.png',
        web: true,
        fileExists: (_) => false,
      ),
      isA<NetworkImage>(),
    );
  });

  testWidgets('avatar view loads captured network avatars', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: AvatarView(
            path: 'https://example.test/anchor.png',
            fallbackAsset: 'assets/room/host_avatar.png',
            size: 32,
          ),
        ),
      ),
    );
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<NetworkImage>());
    expect(
      (image.image as NetworkImage).url,
      'https://example.test/anchor.png',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('danmaku layer uses a top gradient fade mask', (tester) async {
    final mask = find.byKey(const Key('danmakuFadeMask'));
    configurePhoneView(tester);
    final controller = RoomController(
      MemoryRoomStore(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      buildTestApp(
        controller: controller,
        home: Scaffold(
          body: SizedBox(
            height: 240,
            width: 390,
            child: DanmakuLayer(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(mask, findsOneWidget);
    final shaderMask = tester.widget<ShaderMask>(mask);
    expect(shaderMask.blendMode, BlendMode.dstIn);
    final gradient = DanmakuLayer.topFadeGradient;
    expect(gradient.colors.first.a, 0);
    expect(gradient.colors.last.a, 1);
    expect(gradient.colors[1].a, inExclusiveRange(0, 1));
    expect(gradient.stops, [0.0, 0.06, 0.20, 1.0]);
    expect(find.byType(ListView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });
}
