import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/widgets/console/section10_group.dart';

import '../helpers/test_harness.dart';

void main() {
  testWidgets('section 10 hides member avatars until team/voice mode is on', (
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
          body: SingleChildScrollView(
            child: Section10Group(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('10. 团播-语音厅模式'), findsOneWidget);
    expect(find.byKey(const Key('teamModeButton')), findsOneWidget);
    expect(find.byKey(const Key('voiceHallButton')), findsOneWidget);
    // 未开启时隐藏三个成员头像/昵称输入。
    expect(find.byKey(const Key('groupAvatar0')), findsNothing);
    expect(find.byKey(const Key('groupAvatar1')), findsNothing);
    expect(find.byKey(const Key('groupAvatar2')), findsNothing);
    expect(find.byKey(const Key('groupNickname0')), findsNothing);

    await tester.tap(find.byKey(const Key('voiceHallButton')));
    await tester.pump();
    expect(controller.state.group.mode, GroupMode.voiceHall);
    expect(find.byKey(const Key('groupAvatar0')), findsOneWidget);
    expect(find.byKey(const Key('groupAvatar1')), findsOneWidget);
    expect(find.byKey(const Key('groupAvatar2')), findsOneWidget);
    expect(find.byKey(const Key('groupNickname0')), findsOneWidget);
    expect(find.text('成员头像、昵称可点击修改'), findsOneWidget);

    // 再点一次关闭语音厅 → 三个头像重新隐藏。
    await tester.tap(find.byKey(const Key('voiceHallButton')));
    await tester.pump();
    expect(controller.state.group.mode, GroupMode.none);
    expect(find.byKey(const Key('groupAvatar0')), findsNothing);

    // 开启团播模式也显示。
    await tester.tap(find.byKey(const Key('teamModeButton')));
    await tester.pump();
    expect(controller.state.group.mode, GroupMode.team);
    expect(find.byKey(const Key('groupAvatar0')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });
}
