import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/data/asset_presets.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/widgets/console/section7_ranks.dart';

import '../helpers/test_harness.dart';

void main() {
  testWidgets('contribution rank avatars open 1.1.55 avatar frame picker', (
    tester,
  ) async {
    configurePhoneView(tester);
    final controller = RoomController(
      MemoryRoomStore(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    // 榜二/榜三头像跟随 4.观众席头像（这里给榜二设置一张自定义头像）。
    controller.update(
      (s) => s.copyWith(
        viewers: s.viewers.copyWith(
          avatarPaths: const [null, 'assets/pk76/3.jpeg', null],
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Section7Ranks(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('7. 贡献榜'), findsOneWidget);
    expect(find.byKey(const Key('rankAvatar_0')), findsOneWidget);
    expect(find.byKey(const Key('rankAvatar_1')), findsOneWidget);
    expect(find.byKey(const Key('rankAvatar_2')), findsOneWidget);
    // 榜二照片使用 4.观众席第 2 个头像。
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName ==
                'assets/pk76/3.jpeg',
      ),
      findsOneWidget,
    );
    // 默认头像框：榜一 嘉年华守护者(frame_05)，榜二 守护神·泽(frame_06)。
    expect(defaultAvatarFrames[0], 'assets/avatar_frames/frame_05.png');
    expect(defaultAvatarFrames[1], 'assets/avatar_frames/frame_06.png');
    expect(defaultAvatarFrames[2], 'assets/avatar_frames/frame_07.png');

    // 点击榜二头像 → 弹出「选择头像框」→ 选第 1 个头像框。
    await tester.tap(find.byKey(const Key('rankAvatar_1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('选择头像框'), findsOneWidget);
    expect(kAvatarFrameAssets.length, 18);
    await tester.tap(find.byKey(const Key('avatarFrameOption_0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(
      controller.state.ranks.entries[1].frameAsset,
      kAvatarFrameAssets[0],
    );

    // 点击榜一头像同样可以换头像框。
    await tester.tap(find.byKey(const Key('rankAvatar_0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('选择头像框'), findsOneWidget);
    await tester.tap(find.byKey(const Key('avatarFrameOption_7')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(
      controller.state.ranks.entries[0].frameAsset,
      kAvatarFrameAssets[7],
    );

    // 取消弹窗不修改头像框。
    final before = controller.state.ranks.entries[2].frameAsset;
    await tester.tap(find.byKey(const Key('rankAvatar_2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tap(find.text('取消'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(controller.state.ranks.entries[2].frameAsset, before);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });
}
