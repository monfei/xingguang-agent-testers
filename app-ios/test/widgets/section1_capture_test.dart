import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/models/room_state.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/widgets/console/section1_screen.dart';

import '../helpers/test_harness.dart';

void main() {
  testWidgets('live PK modes require captured stream before enabling', (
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
            child: Section1Screen(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('livePkDoubleButton')), findsOneWidget);
    await tester.tap(find.byKey(const Key('livePkDoubleButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byKey(const Key('livePkNeedCaptureDialog')), findsOneWidget);
    expect(find.text('无法开启动态血条'), findsOneWidget);
    expect(controller.state.pkMode, PkMode.none);
    await tester.tap(find.byKey(const Key('livePkNeedCaptureOkButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('livePkNeedCaptureDialog')), findsNothing);
    expect(controller.state.pkMode, PkMode.none);

    // 已有采集到的视频流时可直接开启。
    controller.update(
      (s) => s.copyWith(
        capturedRoomId: 'room-1',
        background: const BackgroundState(
          kind: BackgroundKind.video,
          path: 'https://example.test/live.m3u8',
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('livePkDoubleButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    // 1.1.55：采集成功后再点双人/四人PK模式会弹出「选择PK图标」弹窗。
    expect(find.text('选择PK图标'), findsOneWidget);
    expect(find.byKey(const Key('pkIconSideRed')), findsOneWidget);
    expect(find.byKey(const Key('pkIconSideBlue')), findsOneWidget);
    expect(controller.state.pkMode, PkMode.none);
    // 切到蓝方选 r_1_s_1，再切回红方选 r_3_s_5。
    await tester.tap(find.byKey(const Key('pkIconSideBlue')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('pkIconOption_r_1_s_1')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('pkIconSideRed')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('pkIconOption_r_3_s_5')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('pkIconConfirmButton')));
    await tester.pumpAndSettle();
    expect(controller.state.pkMode, PkMode.liveDouble);
    expect(controller.state.regularPkRedIcon, 'r_3_s_5');
    expect(controller.state.regularPkBlueIcon, 'r_1_s_1');

    // 再点一次已激活的模式直接关闭；重新开启时取消弹窗则保持关闭。
    await tester.tap(find.byKey(const Key('livePkDoubleButton')));
    await tester.pump();
    expect(controller.state.pkMode, PkMode.none);
    await tester.tap(find.byKey(const Key('livePkDoubleButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('选择PK图标'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pkIconCancelButton')));
    await tester.pumpAndSettle();
    expect(controller.state.pkMode, PkMode.none);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });
}
