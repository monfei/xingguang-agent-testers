import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/models/room_state.dart';
import 'package:xingguangzhilian/services/wallpaper_service.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/widgets/console/section1_screen.dart';

import '../helpers/gift_fakes.dart';
import '../helpers/test_harness.dart';

class FakeWallpaperService extends WallpaperService {
  FakeWallpaperService(this.items);

  final List<WallpaperItem> items;
  final List<String> usedIds = [];

  @override
  Future<List<WallpaperItem>> fetchWallpapers() async => items;

  @override
  Future<void> recordUse(String id, {required String token}) async {
    usedIds.add(id);
  }
}

const _items = [
  WallpaperItem(
    id: 'img1',
    name: '月夜星海',
    type: 'image',
    url: 'https://example.test/media/wallpapers/ai_moon_1.jpg',
    thumbUrl: 'https://example.test/media/wallpapers/thumbs/ai_moon_1.jpg',
    tag: '静态',
    users: 5,
  ),
  WallpaperItem(
    id: 'vid1',
    name: '流星雨夜',
    type: 'video',
    url: 'https://example.test/media/wallpapers/meteor_shower.webm',
    thumbUrl: 'https://example.test/media/wallpapers/thumbs/meteor_shower.jpg',
    tag: '动态',
    users: 12,
  ),
];

const _playlistItems = [
  WallpaperItem(
    id: 'p1',
    name: '壁纸一',
    type: 'image',
    url: 'https://example.test/media/p1.jpg',
    thumbUrl: 'https://example.test/media/p1.jpg',
    tag: '静态',
    users: 1,
  ),
  WallpaperItem(
    id: 'p2',
    name: '壁纸二',
    type: 'video',
    url: 'https://example.test/media/p2.webm',
    thumbUrl: 'https://example.test/media/p2.jpg',
    tag: '动态',
    users: 2,
  ),
  WallpaperItem(
    id: 'p3',
    name: '壁纸三',
    type: 'image',
    url: 'https://example.test/media/p3.jpg',
    thumbUrl: 'https://example.test/media/p3.jpg',
    tag: '静态',
    users: 3,
  ),
  WallpaperItem(
    id: 'p4',
    name: '壁纸四',
    type: 'video',
    url: 'https://example.test/media/p4.webm',
    thumbUrl: 'https://example.test/media/p4.jpg',
    tag: '动态',
    users: 4,
  ),
  WallpaperItem(
    id: 'p5',
    name: '壁纸五',
    type: 'image',
    url: 'https://example.test/media/p5.jpg',
    thumbUrl: 'https://example.test/media/p5.jpg',
    tag: '静态',
    users: 5,
  ),
  WallpaperItem(
    id: 'p6',
    name: '壁纸六',
    type: 'video',
    url: 'https://example.test/media/p6.webm',
    thumbUrl: 'https://example.test/media/p6.jpg',
    tag: '动态',
    users: 6,
  ),
];

void main() {
  testWidgets(
    'server wallpapers: dialog, single-tap enlarge/return, apply button required',
    (tester) async {
      configurePhoneView(tester);
      final controller = RoomController(
        MemoryRoomStore(),
        debounce: Duration.zero,
      );
      addTearDown(controller.dispose);
      final session = await loggedInSession(diamonds: 500000, isSvip: true);
      final service = FakeWallpaperService(_items);
      await tester.pumpWidget(
        buildTestApp(
          controller: controller,
          session: session,
          wallpaperService: service,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Section1Screen(controller: controller),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('1. 直播间壁纸'), findsOneWidget);
      expect(find.byKey(const Key('serverWallpaperButton')), findsOneWidget);
      expect(find.byKey(const Key('pickMediaButton')), findsOneWidget);
      expect(find.text('从服务器下载'), findsOneWidget);
      expect(find.text('从相册选择'), findsOneWidget);
      // 两个卡片式按钮在同一排。
      expect(
        tester.getCenter(find.byKey(const Key('serverWallpaperButton'))).dy,
        tester.getCenter(find.byKey(const Key('pickMediaButton'))).dy,
      );
      // 模拟之前送过换装礼物留下的“予你红妆”造型标签；切换壁纸后应被清除。
      controller.update(
        (s) => s.copyWith(
          anchor: s.anchor.copyWith(
            outfitName: '予你红妆',
            outfitAsset: 'discover/予你红妆.png',
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('serverWallpaperButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      expect(find.byKey(const Key('wallpaperPickerDialog')), findsOneWidget);
      expect(find.text('选择长条壁纸'), findsOneWidget);
      expect(find.byKey(const Key('wallpaperCard_img1')), findsOneWidget);
      expect(find.byKey(const Key('wallpaperCard_vid1')), findsOneWidget);
      // 壁纸名字后两个空格 + 使用人数（只显示数字）。
      expect(find.text('月夜星海  5'), findsOneWidget);
      expect(find.text('流星雨夜  12'), findsOneWidget);

      // 单击壁纸 -> 放大预览
      final imgCard = find.byKey(const Key('wallpaperCard_img1'));
      await tester.tap(imgCard);
      await tester.pump();
      expect(find.byKey(const Key('wallpaperPreview')), findsOneWidget);
      expect(find.byKey(const Key('wallpaperGrid')), findsNothing);
      expect(find.byKey(const Key('wallpaperApplyButton')), findsOneWidget);
      expect(find.byKey(const Key('wallpaperPlaylistButton')), findsOneWidget);
      expect(find.text('设为壁纸'), findsOneWidget);
      expect(find.text('设为轮播壁纸'), findsOneWidget);
      expect(find.text('单击返回列表'), findsOneWidget);

      // 放大情况下单击 -> 回到壁纸选择页
      final preview = find.byKey(const Key('wallpaperPreview'));
      await tester.tap(preview);
      await tester.pump();
      expect(find.byKey(const Key('wallpaperGrid')), findsOneWidget);
      expect(find.byKey(const Key('wallpaperPreview')), findsNothing);

      // 单击只放大预览，不直接应用，必须点「设为壁纸」。
      await tester.tap(find.byKey(const Key('wallpaperCard_vid1')));
      await tester.pump();
      expect(controller.state.background.kind, BackgroundKind.defaultHint);
      expect(find.byKey(const Key('wallpaperPreview')), findsOneWidget);
      expect(find.byKey(const Key('wallpaperPickerDialog')), findsOneWidget);
      await tester.tap(find.byKey(const Key('wallpaperApplyButton')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 300));
      expect(controller.state.background.kind, BackgroundKind.video);
      expect(
        controller.state.background.path,
        'https://example.test/media/wallpapers/meteor_shower.webm',
      );
      expect(controller.state.background.loopMuted, isTrue);
      expect(controller.state.anchor.outfitName, isNull);
      expect(controller.state.anchor.outfitAsset, isNull);
      expect(find.byKey(const Key('wallpaperPickerDialog')), findsNothing);
      expect(service.usedIds, ['vid1']);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  test('BackgroundState persists loopMuted flag', () {
    const state = BackgroundState(
      kind: BackgroundKind.video,
      path: 'https://example.test/a.webm',
      loopMuted: true,
    );
    final restored = BackgroundState.fromJson(state.toJson());
    expect(restored.kind, BackgroundKind.video);
    expect(restored.path, state.path);
    expect(restored.loopMuted, isTrue);
    expect(const BackgroundState().loopMuted, isFalse);
  });

  testWidgets(
    'only SVIP can set wallpaper while all users can capture live rooms',
    (tester) async {
      configurePhoneView(tester);
      final controller = RoomController(
        MemoryRoomStore(),
        debounce: Duration.zero,
      );
      addTearDown(controller.dispose);
      final normal = await loggedInSession(diamonds: 500000, isSvip: false);
      await tester.pumpWidget(
        buildTestApp(
          controller: controller,
          session: normal,
          wallpaperService: FakeWallpaperService(_items),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Section1Screen(controller: controller),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('serverWallpaperButton')));
      await tester.pump();
      expect(find.byKey(const Key('wallpaperPickerDialog')), findsNothing);
      expect(find.text('仅 SVIP 会员可设置壁纸，请先开通 SVIP'), findsOneWidget);
      await tester.tap(find.byKey(const Key('pickMediaButton')));
      await tester.pump();
      expect(find.text('仅 SVIP 会员可设置壁纸，请先开通 SVIP'), findsOneWidget);
      expect(find.byKey(const Key('serverWallpaperButton')), findsOneWidget);

      await tester.tap(find.text('采集直播间-偷瞄爱播'));
      await tester.pump();
      // 普通用户也可采集（每日 3 次额度），空输入时提示粘贴链接。
      expect(find.text('请先粘贴直播间分享链接'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));

      final svip = await loggedInSession(diamonds: 500000, isSvip: true);
      await tester.pumpWidget(
        buildTestApp(
          controller: controller,
          session: svip,
          wallpaperService: FakeWallpaperService(_items),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Section1Screen(controller: controller),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('采集直播间-偷瞄爱播'));
      await tester.pump();
      // SVIP 可进入采集流程，无链接时提示粘贴链接。
      expect(find.text('请先粘贴直播间分享链接'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );
  testWidgets(
    'playlist wallpaper requires 3-5 wallpapers and applies rotation in order',
    (tester) async {
      configurePhoneView(tester);
      final controller = RoomController(
        MemoryRoomStore(),
        debounce: Duration.zero,
      );
      addTearDown(controller.dispose);
      final session = await loggedInSession(diamonds: 500000, isSvip: true);
      final service = FakeWallpaperService(_playlistItems);
      await tester.pumpWidget(
        buildTestApp(
          controller: controller,
          session: session,
          wallpaperService: service,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Section1Screen(controller: controller),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('serverWallpaperButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      // 放大预览后点“设为轮播壁纸”进入 3-5 个多选。
      await tester.tap(find.byKey(const Key('wallpaperCard_p1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('wallpaperPlaylistButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byKey(const Key('playlistPickerDialog')), findsOneWidget);
      expect(find.text('选择轮播壁纸'), findsOneWidget);
      expect(find.text('已选 1/5（需选 3-5 个）'), findsOneWidget);
      final confirm = find.byKey(const Key('playlistConfirmButton'));
      expect(tester.widget<ElevatedButton>(confirm).onPressed, isNull);

      await tester.tap(find.byKey(const Key('playlistItem_p2')));
      await tester.pump();
      expect(find.text('已选 2/5（需选 3-5 个）'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(confirm).onPressed, isNull);

      await tester.tap(find.byKey(const Key('playlistItem_p3')));
      await tester.pump();
      expect(find.text('已选 3/5（需选 3-5 个）'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(confirm).onPressed, isNotNull);

      for (final id in ['p4', 'p5', 'p6']) {
        final item = find.byKey(Key('playlistItem_$id'));
        await tester.ensureVisible(item);
        await tester.tap(item);
        await tester.pump();
      }
      expect(find.text('已选 5/5（需选 3-5 个）'), findsOneWidget);
      expect(find.text('最多选择 5 个壁纸'), findsOneWidget);

      await tester.tap(find.byKey(const Key('playlistItem_p2')));
      await tester.pump();
      expect(find.text('已选 4/5（需选 3-5 个）'), findsOneWidget);
      await tester.tap(confirm);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const Key('wallpaperPickerDialog')), findsNothing);
      final background = controller.state.background;
      expect(background.isPlaylist, isTrue);
      expect(background.playlist.map((e) => e.path).toList(), [
        'https://example.test/media/p1.jpg',
        'https://example.test/media/p3.jpg',
        'https://example.test/media/p4.webm',
        'https://example.test/media/p5.jpg',
      ]);
      expect(background.playlist[2].kind, BackgroundKind.video);
      expect(background.playlist[2].loopMuted, isTrue);
      expect(background.playlist[0].loopMuted, isFalse);
      expect(background.path, 'https://example.test/media/p1.jpg');
      expect(service.usedIds, ['p1', 'p3', 'p4', 'p5']);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );
}
