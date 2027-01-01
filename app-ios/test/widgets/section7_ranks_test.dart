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
    // 默认头像框为「无」：三个榜位初始都不戴头像框（用户要求）。
    expect(defaultAvatarFrames, [kAvatarFrameNone, kAvatarFrameNone, kAvatarFrameNone]);
    expect(controller.state.ranks.entries[0].frameAsset, isNull);
    expect(controller.state.ranks.entries[1].frameAsset, isNull);
    expect(controller.state.ranks.entries[2].frameAsset, isNull);

    // 点击榜二头像 → 弹出「选择头像框」→ 选第 1 个头像框。
    await tester.tap(find.byKey(const Key('rankAvatar_1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('选择头像框'), findsOneWidget);
    expect(kAvatarFrameAssets.length, 18);
    // 第一格是「无」选项，默认选中。
    expect(find.byKey(const Key('avatarFrameOption_none')), findsOneWidget);
    expect(find.text('无'), findsOneWidget);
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

    // 选「无」→ 清掉头像框。
    await tester.tap(find.byKey(const Key('rankAvatar_0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tap(find.byKey(const Key('avatarFrameOption_none')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(controller.state.ranks.entries[0].frameAsset, isNull);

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
