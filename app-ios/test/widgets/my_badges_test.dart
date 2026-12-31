import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/room_state.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/widgets/console/section5_me.dart';

import '../helpers/test_harness.dart';

void main() {
  test('badge fields roundtrip and clamp in RoomState json', () {
    final state = RoomState.initial().copyWith(
      anchor: const AnchorState().copyWith(
        fanClubLevel: 15,
        fanBadgeVersion: 2,
      ),
      me: const MyInfoState().copyWith(
        level: 42,
        fanLevel: 18,
        fanBadgeVersion: 2,
        isMember: true,
        memberTier: 3,
        isAdmin: true,
      ),
    );
    final restored = RoomState.fromJson(state.toJson());
    expect(restored.anchor.fanClubLevel, 15);
    expect(restored.anchor.fanBadgeVersion, 2);
    expect(restored.me.level, 42);
    expect(restored.me.fanLevel, 15); // 与主播粉丝牌统一，以主播粉丝牌为准
    expect(restored.me.fanBadgeVersion, 2);
    expect(restored.me.isMember, isTrue);
    expect(restored.me.memberTier, 3);
    expect(restored.me.isAdmin, isTrue);

    final clamped = RoomState.fromJson({
      'me': {
        'level': 999,
        'fanLevel': 999,
        'fanBadgeVersion': 9,
        'isMember': 'true',
        'memberTier': 99,
      },
      'anchor': {'fanBadgeVersion': 0, 'fanClubLevel': 99},
    });
    expect(clamped.me.level, 75);
    expect(clamped.me.fanLevel, 20);
    expect(clamped.me.fanBadgeVersion, 1); // 同步主播粉丝牌版本
    expect(clamped.me.isMember, isFalse);
    expect(clamped.me.memberTier, 5);
    expect(clamped.anchor.fanBadgeVersion, 1);
    expect(clamped.anchor.fanClubLevel, 20);
  });

  testWidgets('section 5 edits badges inline with show switches and syncs anchor', (
    tester,
  ) async {
    configurePhoneView(tester);
    final controller =
        RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Section5Me(controller: controller),
        ),
      ),
    ));
    await tester.pump();

    // 弹窗入口已移除，徽章直接显示在我的信息卡片上
    expect(find.byKey(const Key('myBadgeButton')), findsNothing);
    expect(find.text('我的徽章'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('myLevelField')));
    await tester.enterText(find.byKey(const Key('myLevelField')), '12');
    await tester.enterText(find.byKey(const Key('myFanLevelField')), '7');
    await tester.tap(find.byKey(const Key('myFanVersion2')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('myMemberSwitch')));
    await tester.tap(find.byKey(const Key('myMemberSwitch')));
    await tester.pump();
    // 抖音不同段位勋章（黄金/铂金/钻石/星耀/王者）：点选段位 chips 切换样式。
    expect(find.byKey(const Key('myMemberTier_5')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('myMemberTier_2')));
    await tester.tap(find.byKey(const Key('myMemberTier_2')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('myAdminSwitch')));
    await tester.tap(find.byKey(const Key('myAdminSwitch')));
    await tester.pump();

    expect(controller.state.me.level, 12);
    expect(controller.state.me.fanLevel, 7);
    expect(controller.state.me.fanBadgeVersion, 2);
    expect(controller.state.me.isMember, isTrue);
    expect(controller.state.me.memberTier, 2);
    expect(controller.state.me.isAdmin, isTrue);
    expect(controller.state.anchor.fanClubLevel, 7);
    expect(controller.state.anchor.fanBadgeVersion, 2);

    // 开关关闭 = 不显示（等级/粉丝团置 0），再次打开恢复原值
    await tester.ensureVisible(find.byKey(const Key('myLevelSwitch')));
    await tester.tap(find.byKey(const Key('myLevelSwitch')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('myFanSwitch')));
    await tester.tap(find.byKey(const Key('myFanSwitch')));
    await tester.pump();
    expect(controller.state.me.level, 0);
    expect(controller.state.me.fanLevel, 0);
    expect(controller.state.anchor.fanClubLevel, 0);

    await tester.tap(find.byKey(const Key('myLevelSwitch')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('myFanSwitch')));
    await tester.pump();
    expect(controller.state.me.level, 12);
    expect(controller.state.me.fanLevel, 7);
    expect(controller.state.anchor.fanClubLevel, 7);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });
}
