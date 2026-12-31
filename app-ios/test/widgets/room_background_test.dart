import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/models/room_state.dart';
import 'package:xingguangzhilian/services/pair_crop.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/widgets/room/playlist_background.dart';
import 'package:xingguangzhilian/widgets/room/room_background.dart';
import 'package:xingguangzhilian/widgets/room/video_background.dart';

import '../helpers/test_harness.dart';

void main() {
  testWidgets(
    'captured live stream background plays with sound, local video stays muted',
    (tester) async {
      final controller = RoomController(
        MemoryRoomStore(),
        debounce: Duration.zero,
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        buildTestApp(
          controller: controller,
          home: const Scaffold(
            body: RoomBackground(
              background: BackgroundState(
                kind: BackgroundKind.video,
                path: 'https://example.test/live/stream.flv',
              ),
            ),
          ),
        ),
      );
      final live = tester.widget<VideoBackground>(
        find.byType(VideoBackground),
      );
      expect(live.muted, isFalse);
      expect(live.cacheRemote, isFalse);

      // 服务器动态壁纸：静音循环播放。
      await tester.pumpWidget(
        buildTestApp(
          controller: controller,
          home: const Scaffold(
            body: RoomBackground(
              background: BackgroundState(
                kind: BackgroundKind.video,
                path: 'https://example.test/media/wallpapers/meteor_shower.webm',
                loopMuted: true,
              ),
            ),
          ),
        ),
      );
      final wallpaper = tester.widget<VideoBackground>(
        find.byType(VideoBackground),
      );
      expect(wallpaper.muted, isTrue);
      expect(wallpaper.cacheRemote, isTrue);

      await tester.pumpWidget(
        buildTestApp(
          controller: controller,
          home: const Scaffold(
            body: RoomBackground(
              background: BackgroundState(
                kind: BackgroundKind.video,
                path: 'D:/videos/room_bg.mp4',
              ),
            ),
          ),
        ),
      );
      final local = tester.widget<VideoBackground>(
        find.byType(VideoBackground),
      );
      expect(local.muted, isTrue);
      expect(local.cacheRemote, isFalse);

      // 双人PK模式：对齐原版 1.1.55 不再裁剪/放大实时画面（避免视频往上顶）。
      await tester.pumpWidget(
        buildTestApp(
          controller: controller,
          home: const Scaffold(
            body: RoomBackground(
              pkMode: PkMode.liveDouble,
              background: BackgroundState(
                kind: BackgroundKind.video,
                path: 'https://example.test/live/stream.flv',
              ),
            ),
          ),
        ),
      );
      final paired = tester.widget<VideoBackground>(
        find.byType(VideoBackground),
      );
      expect(paired.pairTrim, isFalse);
      expect(paired.pkFitWidth, isFalse);

      // 四人PK模式：对齐抖音按屏宽适配，视频更小更靠上，不被弹幕遮挡。
      await tester.pumpWidget(
        buildTestApp(
          controller: controller,
          home: const Scaffold(
            body: RoomBackground(
              pkMode: PkMode.liveQuad,
              background: BackgroundState(
                kind: BackgroundKind.video,
                path: 'https://example.test/live/stream.flv',
              ),
            ),
          ),
        ),
      );
      final quad = tester.widget<VideoBackground>(
        find.byType(VideoBackground),
      );
      expect(quad.pkFitWidth, isTrue);
      expect(quad.pkLiveBarBottom, greaterThan(0));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('single video wallpaper forwards paused flag', (tester) async {
    final controller = RoomController(
      MemoryRoomStore(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      buildTestApp(
        controller: controller,
        home: const Scaffold(
          body: RoomBackground(
            paused: true,
            background: BackgroundState(
              kind: BackgroundKind.video,
              path: 'https://example.test/media/wallpapers/meteor_shower.webm',
              loopMuted: true,
            ),
          ),
        ),
      ),
    );
    final video = tester.widget<VideoBackground>(find.byType(VideoBackground));
    expect(video.paused, isTrue);
    expect(video.muted, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('playlist background renders PlaylistBackground with paused flag', (
    tester,
  ) async {
    final controller = RoomController(
      MemoryRoomStore(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    const playlist = [
      BackgroundMedia(kind: BackgroundKind.image, path: '/tmp/p1.jpg'),
      BackgroundMedia(kind: BackgroundKind.video, path: '/tmp/p2.mp4', loopMuted: true),
      BackgroundMedia(kind: BackgroundKind.image, path: '/tmp/p3.jpg'),
    ];
    await tester.pumpWidget(
      buildTestApp(
        controller: controller,
        home: const Scaffold(
          body: RoomBackground(
            paused: true,
            background: BackgroundState(
              kind: BackgroundKind.image,
              path: '/tmp/p1.jpg',
              playlist: playlist,
            ),
          ),
        ),
      ),
    );
    expect(find.byType(PlaylistBackground), findsOneWidget);
    expect(find.byType(VideoBackground), findsNothing);
    final playlistWidget = tester.widget<PlaylistBackground>(
      find.byType(PlaylistBackground),
    );
    expect(playlistWidget.items.length, 3);
    expect(playlistWidget.paused, isTrue);
    expect(
      find.byKey(const Key('playlistBackgroundItem_0_/tmp/p1.jpg')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('playlist background fades in/out and rotates every 5 seconds', (
    tester,
  ) async {
    final controller = RoomController(
      MemoryRoomStore(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    const playlist = [
      BackgroundMedia(kind: BackgroundKind.image, path: '/tmp/a.jpg'),
      BackgroundMedia(kind: BackgroundKind.image, path: '/tmp/b.jpg'),
      BackgroundMedia(kind: BackgroundKind.image, path: '/tmp/c.jpg'),
    ];
    await tester.pumpWidget(
      buildTestApp(
        controller: controller,
        home: const Scaffold(
          body: PlaylistBackground(items: playlist),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.byKey(const Key('playlistBackgroundItem_0_/tmp/a.jpg')),
      findsOneWidget,
    );
    FadeTransition fadeOf(int index, String path) => tester.widget<FadeTransition>(
      find.byKey(Key('playlistBackgroundItem_${index}_$path')),
    );
    // 淡入：刚开始透明度接近 0，慢慢升到 1。
    expect(fadeOf(0, '/tmp/a.jpg').opacity.value, lessThan(0.1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(fadeOf(0, '/tmp/a.jpg').opacity.value, inExclusiveRange(0.1, 0.95));
    await tester.pump(const Duration(milliseconds: 400));
    expect(fadeOf(0, '/tmp/a.jpg').opacity.value, closeTo(1.0, 0.01));

    // 播放到快结束时慢慢淡出（合计 4.4 秒开始淡出）。
    await tester.pump(const Duration(milliseconds: 3600));
    expect(fadeOf(0, '/tmp/a.jpg').opacity.value, closeTo(1.0, 0.05));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 300));
    expect(fadeOf(0, '/tmp/a.jpg').opacity.value, inExclusiveRange(0.05, 0.95));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(
      find.byKey(const Key('playlistBackgroundItem_1_/tmp/b.jpg')),
      findsOneWidget,
    );

    // 暂停后不自动轮播。
    await tester.pumpWidget(
      buildTestApp(
        controller: controller,
        home: const Scaffold(
          body: PlaylistBackground(items: playlist, paused: true),
        ),
      ),
    );
    await tester.pump();
    final itemFinder = find.byWidgetPredicate(
      (w) => w is FadeTransition && w.key is ValueKey<String>,
    );
    expect(itemFinder, findsOneWidget);
    final keyBefore = tester.widget<FadeTransition>(itemFinder).key;
    await tester.pump(const Duration(seconds: 8));
    expect(itemFinder, findsOneWidget);
    expect(tester.widget<FadeTransition>(itemFinder).key, keyBefore);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  test('pair crop trims top only for 9:16 frames', () {
    expect(pairCropTopFraction(1080, 1920), closeTo(0.1875, 0.001));
    expect(pairCropTopFraction(1920, 1080), 0);
    expect(pairCropTopFraction(600, 800), 0);
    expect(pairCropTopFraction(0, 1920), 0);
  });
}
