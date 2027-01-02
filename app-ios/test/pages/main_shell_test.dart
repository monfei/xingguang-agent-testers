import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/models/room_state.dart';
import 'package:xingguangzhilian/pages/live_room_page.dart';
import 'package:xingguangzhilian/pages/main_shell.dart';
import 'package:xingguangzhilian/services/gift_catalog_service.dart';
import 'package:xingguangzhilian/services/gift_controller.dart';
import 'package:xingguangzhilian/state/room_controller.dart';

import '../helpers/gift_fakes.dart';
import '../helpers/test_harness.dart';

void main() {
  testWidgets('main shell has 4 tabs (no home), defaults to live room', (
    tester,
  ) async {
    configurePhoneView(tester);
    final session = await loggedInSession(
      diamonds: 1234,
      isSvip: true,
      svipExpiresAt: '2030-12-31T00:00:00.000Z',
    );
    final benefits = FakeBenefitsService(balance: 1234);
    final agentService = FakeAgentService();
    final chatService = FakeChatService();
    final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(room.dispose);
    await tester.pumpWidget(
      buildTestApp(
        home: const MainShell(),
        controller: room,
        session: session,
        benefits: benefits,
        agentService: agentService,
        chatService: chatService,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // 默认停在「开始」直播间：全屏，不显示底部栏。
    expect(find.byKey(const Key('chatInput')), findsOneWidget);
    expect(find.byKey(const Key('mainBottomBar')), findsNothing);

    // 直播间右上角 X 返回 SVIP 页，底部栏恢复，只有 4 个 tab（没有首页）。
    await tester.tap(find.byKey(const Key('roomCloseButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('mainBottomBar')), findsOneWidget);
    for (final label in ['开始', 'SVIP', '代理', '设置']) {
      expect(
        find.descendant(
          of: find.byKey(const Key('mainBottomBar')),
          matching: find.text(label),
        ),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(
        of: find.byKey(const Key('mainBottomBar')),
        matching: find.text('首页'),
      ),
      findsNothing,
    );

    // SVIP 页：已开通显示到期日期。
    expect(find.text('您已是尊贵的SVIP'), findsOneWidget);
    expect(find.text('SVIP到期时间：2030-12-31'), findsOneWidget);
    expect(find.byKey(const Key('svipOpenButton')), findsNothing);

    await tester.tap(find.byKey(const Key('mainTab_2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('申请成为代理 · 点击联系客服'), findsOneWidget);

    // 「设置」页是原分享箭头弹出的控制台整页。
    await tester.tap(find.byKey(const Key('mainTab_3')));
    await tester.pump();
    expect(find.byKey(const Key('consoleListView')), findsOneWidget);
    expect(find.text('1. 直播间壁纸'), findsOneWidget);

    // 点「开始」回到直播间（全屏无底部栏）。
    await tester.tap(find.byKey(const Key('mainTab_0')));
    await tester.pump();
    expect(find.byKey(const Key('chatInput')), findsOneWidget);
    expect(find.byKey(const Key('mainBottomBar')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('SVIP tab shows open button when not activated', (tester) async {
    configurePhoneView(tester);
    final session = await loggedInSession(diamonds: 1000, isSvip: false);
    final benefits = FakeBenefitsService(balance: 1000);
    final agentService = FakeAgentService();
    final chatService = FakeChatService();
    final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(room.dispose);
    await tester.pumpWidget(
      buildTestApp(
        home: const MainShell(initialIndex: 1),
        controller: room,
        session: session,
        benefits: benefits,
        agentService: agentService,
        chatService: chatService,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('mainTab_1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('未开通 SVIP'), findsOneWidget);
    expect(find.byKey(const Key('svipOpenButton')), findsNothing);
    expect(find.byKey(const Key('svipPurchasePanel')), findsOneWidget);
    expect(find.text('开通会员'), findsOneWidget);
    expect(find.text('选择会员套餐'), findsOneWidget);
    expect(find.text('月卡'), findsWidgets);
    expect(find.text('¥30'), findsWidgets);
    expect(find.byKey(const Key('svipContactButton')), findsNothing);
    expect(find.byKey(const Key('svipPurchaseContactButton')), findsNothing);
    expect(find.textContaining('联系代理'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('settings page shows logout button at the bottom and logs out', (
    tester,
  ) async {
    configurePhoneView(tester);
    final session = await loggedInSession(diamonds: 1000);
    final benefits = FakeBenefitsService(balance: 1000);
    final agentService = FakeAgentService();
    final chatService = FakeChatService();
    final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(room.dispose);
    await tester.pumpWidget(
      buildTestApp(
        home: const MainShell(initialIndex: 3),
        controller: room,
        session: session,
        benefits: benefits,
        agentService: agentService,
        chatService: chatService,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('1. 直播间壁纸'), findsOneWidget);
    final list = find.byKey(const Key('consoleListView'));
    for (var i = 0; i < 30; i++) {
      if (find.byKey(const Key('settingsLogoutButton')).evaluate().isNotEmpty) {
        break;
      }
      await tester.drag(list, const Offset(0, -400));
      await tester.pump();
    }
    await tester.ensureVisible(find.byKey(const Key('settingsLogoutButton')));
    await tester.pump();
    expect(find.byKey(const Key('settingsLogoutButton')), findsOneWidget);
    expect(find.text('退出登录'), findsOneWidget);
    await tester.tap(find.byKey(const Key('settingsLogoutButton')));
    await tester.pump();
    expect(session.isLoggedIn, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('leaving the live room stops and clears playing gift effects', (
    tester,
  ) async {
    configurePhoneView(tester);
    final session = await loggedInSession(diamonds: 1000);
    final benefits = FakeBenefitsService(balance: 1000);
    final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(room.dispose);
    final gc = _SpyGiftController(
      session: session,
      benefits: benefits,
      catalogService: GiftCatalogService(),
    );
    addTearDown(gc.dispose);
    await tester.pumpWidget(
      buildTestApp(
        home: const MainShell(initialIndex: 0),
        controller: room,
        session: session,
        benefits: benefits,
        giftController: gc,
      ),
    );
    await tester.pump();
    expect(gc.clearCalls, 0);
    await tester.tap(find.byKey(const Key('roomCloseButton')));
    await tester.pump();
    expect(gc.clearCalls, 1);
    expect(find.byKey(const Key('mainBottomBar')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets(
    'pushing a full page over the live room pauses effects and resumes on pop',
    (tester) async {
      configurePhoneView(tester);
      final session = await loggedInSession(diamonds: 1000);
      final benefits = FakeBenefitsService(balance: 1000);
      final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
      addTearDown(room.dispose);
      final gc = _SpyGiftController(
        session: session,
        benefits: benefits,
        catalogService: GiftCatalogService(),
      );
      addTearDown(gc.dispose);
      await tester.pumpWidget(
        buildTestApp(
          home: const MainShell(initialIndex: 0),
          controller: room,
          session: session,
          benefits: benefits,
          giftController: gc,
        ),
      );
      await tester.pump();
      final roomContext = tester.element(find.byType(LiveRoomPage));
      expect(gc.clearCalls, 0);

      Navigator.of(roomContext).push(
        MaterialPageRoute(
          builder: (_) => const Scaffold(body: Text('other page')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(gc.clearCalls, 1);
      expect(gc.activeStates.last, isFalse);

      Navigator.of(roomContext).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(gc.activeStates.last, isTrue);
      expect(gc.clearCalls, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets('system back on the live room returns to SVIP tab', (tester) async {
    configurePhoneView(tester);
    final session = await loggedInSession(
      diamonds: 1234,
      isSvip: true,
      svipExpiresAt: '2030-12-31T00:00:00.000Z',
    );
    final benefits = FakeBenefitsService(balance: 1234);
    final agentService = FakeAgentService();
    final chatService = FakeChatService();
    final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(room.dispose);
    await tester.pumpWidget(
      buildTestApp(
        home: const MainShell(),
        controller: room,
        session: session,
        benefits: benefits,
        agentService: agentService,
        chatService: chatService,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    // 直播间全屏页按系统返回键：回到 SVIP 页（显示底部栏），不是退出 App。
    expect(find.byKey(const Key('mainBottomBar')), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('mainBottomBar')), findsOneWidget);
    expect(find.text('您已是尊贵的SVIP'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('iOS hides svip and agent tabs for accounts with hideTabs', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    configurePhoneView(tester);
    final session = await loggedInSession(
      diamonds: 1234,
      isSvip: true,
      svipExpiresAt: '2030-12-31T00:00:00.000Z',
      hideTabs: const ['svip', 'agent'],
    );
    final benefits = FakeBenefitsService(balance: 1234);
    final agentService = FakeAgentService();
    final chatService = FakeChatService();
    final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(room.dispose);
    await tester.pumpWidget(
      buildTestApp(
        home: const MainShell(),
        controller: room,
        session: session,
        benefits: benefits,
        agentService: agentService,
        chatService: chatService,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('roomCloseButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('mainBottomBar')), findsOneWidget);
    // iOS + hideTabs：底部只保留「开始」「设置」两个 tab。
    expect(find.byKey(const Key('mainTab_0')), findsOneWidget);
    expect(find.byKey(const Key('mainTab_1')), findsNothing);
    expect(find.byKey(const Key('mainTab_2')), findsNothing);
    expect(find.byKey(const Key('mainTab_3')), findsOneWidget);
    // SVIP 被隐藏后，关闭直播间直接落到「设置」页。
    expect(find.text('1. 直播间壁纸'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('android ignores hideTabs and keeps all 4 tabs', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    configurePhoneView(tester);
    final session = await loggedInSession(
      diamonds: 1234,
      isSvip: true,
      svipExpiresAt: '2030-12-31T00:00:00.000Z',
      hideTabs: const ['svip', 'agent'],
    );
    final benefits = FakeBenefitsService(balance: 1234);
    final agentService = FakeAgentService();
    final chatService = FakeChatService();
    final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(room.dispose);
    await tester.pumpWidget(
      buildTestApp(
        home: const MainShell(),
        controller: room,
        session: session,
        benefits: benefits,
        agentService: agentService,
        chatService: chatService,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('roomCloseButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    for (final i in [0, 1, 2, 3]) {
      expect(find.byKey(Key('mainTab_$i')), findsOneWidget);
    }
    expect(find.text('您已是尊贵的SVIP'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('iOS hidden SVIP tab renders full-page blocked view', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    configurePhoneView(tester);
    final session = await loggedInSession(
      diamonds: 1234,
      isSvip: true,
      svipExpiresAt: '2030-12-31T00:00:00.000Z',
      hideTabs: const ['svip', 'agent'],
    );
    final benefits = FakeBenefitsService(balance: 1234);
    final agentService = FakeAgentService();
    final chatService = FakeChatService();
    final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(room.dispose);
    await tester.pumpWidget(
      buildTestApp(
        home: const MainShell(initialIndex: 1),
        controller: room,
        session: session,
        benefits: benefits,
        agentService: agentService,
        chatService: chatService,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    // 整个 SVIP 页面不可访问：不显示 SVIP 卡片/套餐，整页只有无法访问提示。
    expect(find.byKey(const Key('tabBlockedPage')), findsOneWidget);
    expect(find.text('页面暂时无法访问'), findsOneWidget);
    expect(find.text('您已是尊贵的SVIP'), findsNothing);
    expect(find.byKey(const Key('svipPurchasePanel')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('returning after a long exit falls back to wallpaper', (
    tester,
  ) async {
    configurePhoneView(tester);
    final session = await loggedInSession(
      diamonds: 1234,
      isSvip: true,
      svipExpiresAt: '2030-12-31T00:00:00.000Z',
    );
    final benefits = FakeBenefitsService(balance: 1234);
    final agentService = FakeAgentService();
    final chatService = FakeChatService();
    final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(room.dispose);
    final oldLimit = LiveRoomPage.recaptureIdleLimit;
    LiveRoomPage.recaptureIdleLimit = Duration.zero;
    addTearDown(() => LiveRoomPage.recaptureIdleLimit = oldLimit);
    await tester.pumpWidget(
      buildTestApp(
        home: const MainShell(),
        controller: room,
        session: session,
        benefits: benefits,
        agentService: agentService,
        chatService: chatService,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    // 模拟已采集到直播画面。
    room.update(
      (s) => s.copyWith(
        capturedRoomId: 'room-1',
        capturedInput: 'https://v.douyin.com/abc/',
        background: const BackgroundState(
          kind: BackgroundKind.video,
          path: 'https://example.test/live.m3u8',
        ),
      ),
    );
    await tester.pump();
    // 点 X 退出直播间。
    await tester.tap(find.byKey(const Key('roomCloseButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('mainBottomBar')), findsOneWidget);
    // 超过 recaptureIdleLimit（测试里设为 0）后回到直播间：不重抓画面，回退默认壁纸。
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(find.byKey(const Key('mainTab_0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(room.state.background.kind, BackgroundKind.defaultHint);
    expect(room.state.capturedRoomId, '');
    expect(room.state.capturedInput, '');
    expect(room.rooms, isEmpty);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });
}

class _SpyGiftController extends GiftController {
  _SpyGiftController({
    required super.session,
    required super.benefits,
    required super.catalogService,
  });

  int clearCalls = 0;
  final List<bool> activeStates = [];

  @override
  void setRoomActive(bool active) {
    activeStates.add(active);
    super.setRoomActive(active);
  }

  @override
  void clearEffects() {
    clearCalls++;
    super.clearEffects();
  }
}
