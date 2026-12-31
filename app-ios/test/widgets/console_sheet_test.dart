import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/core/api_client.dart';
import 'package:xingguangzhilian/core/storage.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/services/auth_service.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/state/session_controller.dart';
import 'package:xingguangzhilian/widgets/console/console_sheet.dart';

import '../helpers/test_harness.dart';

/// 月卡及以上会员（用于验证「小黄车」的会员门槛）。
class _SvipSession extends SessionController {
  _SvipSession()
      : super(
          auth: AuthService(api: ApiClient(baseUrl: 'http://example.test')),
          storage: AppStorage(),
        );

  @override
  bool get isSvipActive => true;
}

class _SheetHost extends StatelessWidget {
  const _SheetHost({required this.controller});

  final RoomController controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => showConsoleSheet(context, controller),
            child: const Text('open console'),
          ),
        ),
      ),
    );
  }
}

Future<({RoomController controller, FakeIconChannelRecorder icon})> pumpConsole(
    WidgetTester tester, {bool svip = false}) async {
  configurePhoneView(tester);
  final controller = RoomController(
    MemoryRoomStore(),
    debounce: Duration.zero,
  );
  addTearDown(controller.dispose);
  final icon = FakeIconChannelRecorder();
  await tester.pumpWidget(buildTestApp(
    home: _SheetHost(controller: controller),
    controller: controller,
    iconChannel: icon,
    session: svip ? _SvipSession() : null,
  ));
  await tester.tap(find.text('open console'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return (controller: controller, icon: icon);
}

Future<void> scrollTo(WidgetTester tester, Finder target) async {
  final list = find.byKey(const Key('consoleListView'));
  for (var i = 0; i < 40; i++) {
    if (target.evaluate().isNotEmpty) {
      await tester.ensureVisible(target.first);
      await tester.pump();
      return;
    }
    await tester.drag(list, const Offset(0, -300));
    await tester.pump();
  }
  fail('target not found after scrolling: $target');
}

void main() {
  testWidgets('console sheet panel is anchored to the bottom of screen', (
    tester,
  ) async {
    await pumpConsole(tester);
    final panel = find.byKey(const Key('consoleSheetPanel'));
    expect(panel, findsOneWidget);
    final media = MediaQuery.of(tester.element(panel));
    final rect = tester.getRect(panel);
    // 面板贴近屏幕底部（不再在底部露出黑色空隙）。
    expect(rect.bottom, closeTo(media.size.height, 0.5));
    expect(rect.top, closeTo(media.size.height * 0.08, 1.0));
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('all 13 console sections are present', (tester) async {
    await pumpConsole(tester);
    const titles = [
      '1. 直播间壁纸',
      '2. 实时获取弹幕',
      '3. 主播信息-点击头像可替换',
      '4. 观众席（在线人数）',
      '5. 我的信息-点击头像可替换',
      '6. 礼物托盘',
      '7. 贡献榜',
      '8. 单人拉票血条',
      '9. 团播双人pk血条',
      '10. 团播-语音厅模式',
      '11. 显示控制',
      '12. 自定义弹幕-高阶玩法',
    ];
    for (final title in titles) {
      await scrollTo(tester, find.text(title));
      expect(find.text(title), findsOneWidget, reason: title);
    }
    expect(find.text('13.app图标更改'), findsNothing);
    expect(find.byKey(const Key('svipCard')), findsNothing);
    // 退出登录只在底部栏「设置」整页显示，控制台弹层不显示。
    expect(find.byKey(const Key('settingsLogoutButton')), findsNothing);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('exhibit chips are mutually exclusive in the UI', (tester) async {
    final ctx = await pumpConsole(tester);
    await scrollTo(tester, find.text('经典展馆'));
    await tester.tap(find.text('经典展馆'));
    await tester.pump();
    expect(ctx.controller.state.display.classicExhibit, isTrue);
    expect(ctx.controller.state.display.basicExhibit, isFalse);

    await scrollTo(tester, find.text('基础展馆'));
    await tester.tap(find.text('基础展馆'));
    await tester.pump();
    expect(ctx.controller.state.display.basicExhibit, isTrue);
    expect(ctx.controller.state.display.classicExhibit, isFalse);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('group mode and cart exclude each other in the UI',
      (tester) async {
    final ctx = await pumpConsole(tester, svip: true);
    await scrollTo(tester, find.text('团播模式'));
    await tester.tap(find.text('团播模式'));
    await tester.pump();
    expect(ctx.controller.state.group.mode, GroupMode.team);

    await scrollTo(tester, find.text('小黄车'));
    await tester.tap(find.text('小黄车'));
    await tester.pump();
    expect(ctx.controller.state.display.cart, isTrue);
    expect(ctx.controller.state.group.mode, GroupMode.none);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('custom danmaku validates, saves and restores', (tester) async {
    final ctx = await pumpConsole(tester);
    await scrollTo(tester, find.byKey(const Key('customDanmakuField')));
    await tester.enterText(
        find.byKey(const Key('customDanmakuField')), '1@2@3@4@昵称@内容');
    await scrollTo(tester, find.byKey(const Key('saveCustomDanmakuButton')));
    await tester.tap(find.byKey(const Key('saveCustomDanmakuButton')));
    await tester.pump();
    expect(find.textContaining('第 1 行'), findsOneWidget);
    expect(ctx.controller.state.customDanmaku, isNull);

    await tester.enterText(
        find.byKey(const Key('customDanmakuField')), '75@0@0@1@极光之恋@你好啊');
    await tester.tap(find.byKey(const Key('saveCustomDanmakuButton')));
    await tester.pump();
    expect(find.text('已启用自定义弹幕'), findsOneWidget);
    expect(ctx.controller.state.customDanmaku!.single.nickname, '极光之恋');

    await tester.tap(find.byKey(const Key('restoreCustomDanmakuButton')));
    await tester.pump();
    expect(ctx.controller.state.customDanmaku, isNull);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('app icon change section is hidden from settings page', (
    tester,
  ) async {
    final ctx = await pumpConsole(tester);
    await scrollTo(tester, find.text('12. 自定义弹幕-高阶玩法'));
    expect(find.byKey(const Key('dylogoIconButton')), findsNothing);
    expect(find.byKey(const Key('defaultIconButton')), findsNothing);
    expect(ctx.icon.calls, isEmpty);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(const SizedBox());
  });
}
