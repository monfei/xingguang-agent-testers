import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/captured_room.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/models/room_state.dart';
import 'package:xingguangzhilian/pages/live_room_page.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/state/session_controller.dart';
import 'package:xingguangzhilian/widgets/room/audience_sheet.dart';
import 'package:xingguangzhilian/widgets/room/danmaku_layer.dart';
import 'package:xingguangzhilian/widgets/room/room_background.dart';
import 'package:xingguangzhilian/widgets/room/top_overlay.dart';

import '../helpers/gift_fakes.dart';
import '../helpers/test_harness.dart';

Future<RoomController> pumpRoom(
  WidgetTester tester, {
  RoomState? initial,
}) async {
  configurePhoneView(tester);
  final controller = RoomController(
    MemoryRoomStore(),
    initial: initial ?? RoomState.initial(),
    debounce: Duration.zero,
  );
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    buildTestApp(home: const LiveRoomPage(), controller: controller),
  );
  await tester.pump();
  return controller;
}

/// 模拟双击直播间壁纸（两次点击间隔小于双击判定时间）。
Future<void> doubleTapAt(WidgetTester tester, Offset position) async {
  await tester.tapAt(position);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tapAt(position);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  test('anchor name longer than 4 chars truncates to 3 chars + ...', () {
    expect(TopOverlay.formatAnchorName('极光之恋博主'), '极光之...');
    expect(TopOverlay.formatAnchorName('四个名字'), '四个名字');
    expect(TopOverlay.formatAnchorName('七七77'), '七七77');
  });

  test('likes label longer than 8 chars truncates to 8 chars + ...', () {
    expect(TopOverlay.formatLikes(66358000), '6635.8万本场点赞');
    expect(TopOverlay.formatLikesLabel(66358000), '6635.8万本...');
    expect(TopOverlay.formatLikesLabel(9054), '9054本场点赞');
    expect(TopOverlay.formatLikesLabel(12000), '1.2万本场点赞');
  });

  testWidgets('renders hint background, anchor header and bottom bar', (
    tester,
  ) async {
    await pumpRoom(tester);
    expect(find.textContaining('app仅供本地娱乐'), findsWidgets);
    expect(find.text('极光之...'), findsOneWidget);
    expect(find.text('10万+'), findsOneWidget);
    expect(find.text('9999本场点赞'), findsOneWidget);
    expect(find.byKey(const Key('chatInput')), findsOneWidget);
    expect(find.byKey(const Key('consoleButton')), findsOneWidget);
    // 抖音式界面：输入框左侧不显示自己的头像气泡。
    expect(find.byKey(const Key('myAvatarBubble')), findsNothing);

    // 点击在线人数 → 在线观众面板（内含在线人数编辑）。
    await tester.tap(find.byKey(const Key('onlineCountLabel')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('在线观众'), findsOneWidget);
    // 1.1.55：面板内没有在线人数输入框，也没有关闭 X（点遮罩关闭）。
    expect(find.byKey(const Key('viewerSeatsOnlineField')), findsNothing);
    expect(find.byKey(const Key('audienceSheetCloseButton')), findsNothing);
    await tester.tapAt(const Offset(10, 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // 长按在线人数 → 贡献榜。
    await tester.longPress(find.byKey(const Key('onlineCountLabel')));
    await tester.pump();
    expect(find.text('贡献榜'), findsOneWidget);
    expect(find.text('极光之恋'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('tapping room avatars/info opens the matching edit dialogs', (
    tester,
  ) async {
    final controller = await pumpRoom(tester);

    // 点击主播昵称/点赞 → 编辑主播信息。
    await tester.tap(find.byKey(const Key('anchorInfoButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('主播信息'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('anchorInfoNicknameField')),
      '新主播',
    );
    await tester.enterText(
      find.byKey(const Key('anchorInfoLikesField')),
      '12345',
    );
    await tester.tap(find.byKey(const Key('anchorInfoSaveButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.state.anchor.nickname, '新主播');
    expect(controller.state.anchor.likes, 12345);

    // 点击在线人数 → 在线观众面板（无在线人数输入，点遮罩关闭）。
    await tester.tap(find.byKey(const Key('onlineCountLabel')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('viewerSeatsOnlineField')), findsNothing);
    await tester.tapAt(const Offset(10, 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // 点击输入框前面头像 → 我的信息（账号名 + 头像）。默认隐藏，先打开「我」。
    controller.update((s) => s.copyWith(showInputAvatar: true));
    await tester.pump();
    await tester.tap(find.byKey(const Key('inputAvatarButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('我的信息'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('myInfoNicknameField')), '新用户');
    await tester.tap(find.byKey(const Key('myInfoSaveButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.state.me.nickname, '新用户');

    // 点观众头像 → 弹出「在线观众」观众席面板，可分别设置三个观众头像（FakeMediaService 返回 null 不崩溃）。
    await tester.tap(find.byKey(const Key('viewerAvatarButton_0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('在线观众'), findsOneWidget);
    expect(find.byKey(const Key('viewerSeatAvatar_0')), findsOneWidget);
    expect(find.byKey(const Key('viewerSeatAvatar_1')), findsOneWidget);
    expect(find.byKey(const Key('viewerSeatAvatar_2')), findsOneWidget);
    await tester.tap(find.byKey(const Key('viewerSeatAvatar_1')));
    await tester.pump();
    expect(find.text('在线观众'), findsOneWidget);
    await tester.tapAt(const Offset(10, 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('在线观众'), findsNothing);

    // 点击主播头像也弹出主播信息弹窗卡片。
    await tester.tap(find.byKey(const Key('anchorAvatarButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('主播信息'), findsOneWidget);
    expect(find.byKey(const Key('anchorInfoNicknameField')), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('主播信息'), findsNothing);
    expect(controller.state.anchor.nickname, '新主播');

    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'audience sheet shows 1.1.55 tabs, rank diff and generated audience',
    (tester) async {
      final controller = await pumpRoom(
        tester,
        initial: RoomState(
          me: const MyInfoState(
            nickname: '测试用户',
            level: 12,
            fanLevel: 5,
            isMember: true,
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('viewerAvatarButton_0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('在线观众'), findsOneWidget);
      // 1.1.55 没有说明文案、没有「全部观众」分栏、没有近期互动。
      expect(find.textContaining('显示公开榜单'), findsNothing);
      expect(find.textContaining('全部观众'), findsNothing);
      expect(find.byKey(const Key('viewerSeatsOnlineField')), findsNothing);
      expect(find.byKey(const Key('audienceSheetCloseButton')), findsNothing);

      // 4 个分栏（对齐 1.1.55）：贡献榜/高等级/千钻贡献/星守护，均有 99 人名单。
      expect(find.text('贡献榜 (99+)'), findsOneWidget);
      expect(find.text('高等级 (99+)'), findsOneWidget);
      expect(find.text('千钻贡献 (99+)'), findsOneWidget);
      expect(find.text('星守护 (99+)'), findsOneWidget);

      // 默认停在贡献榜：榜一=我的信息，带票数差距。
      expect(find.text('测试用户'), findsOneWidget);
      expect(find.text('神秘人 · 泽'), findsWidgets);
      expect(find.text('领先第二名 1万'), findsOneWidget);
      expect(find.text('距上一名差 1万'), findsOneWidget);
      expect(find.text('距上一名差 8000'), findsOneWidget);
      // 保留：打开面板时 3 个席位头像可点击替换。
      expect(find.byKey(const Key('viewerSeatAvatar_0')), findsOneWidget);
      expect(find.byKey(const Key('viewerSeatAvatar_1')), findsOneWidget);
      expect(find.byKey(const Key('viewerSeatAvatar_2')), findsOneWidget);

      // 高等级分栏：同样 99 人名单，前三名=控制台设置的前三名。
      await tester.tap(find.byKey(const Key('audienceTab_高等级')));
      await tester.pump();
      expect(find.text('暂无观众'), findsNothing);
      // 前三名=控制台设置的前三名（我的信息 + 榜二/榜三）。
      expect(find.text('测试用户'), findsOneWidget);
      expect(find.byKey(const Key('viewerSeatAvatar_0')), findsOneWidget);
      expect(find.byKey(const Key('viewerSeatAvatar_1')), findsOneWidget);
      expect(find.byKey(const Key('viewerSeatAvatar_2')), findsOneWidget);

      // 星守护分栏：同样 99 人名单，前三名同样是用户设置的前三名。
      await tester.ensureVisible(find.byKey(const Key('audienceTab_星守护')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('audienceTab_星守护')));
      await tester.pump();
      expect(find.text('暂无观众'), findsNothing);
      expect(find.text('测试用户'), findsOneWidget);
      expect(find.byKey(const Key('viewerSeatAvatar_0')), findsOneWidget);

      expect(controller.state.viewers.onlineCount, 100000);
      await tester.tapAt(const Offset(10, 100));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpWidget(const SizedBox());
    },
  );

  test('audience count formatting follows 1.1.55 (99+ / 万 / 100万+)', () {
    expect(formatAudienceTabCount(3), '3');
    expect(formatAudienceTabCount(98), '98');
    expect(formatAudienceTabCount(99), '99+');
    expect(formatAudienceTabCount(150), '99+');
    expect(formatAudienceScore(9999), '9999');
    expect(formatAudienceScore(10000), '1万');
    expect(formatAudienceScore(25000), '2.5万');
    expect(formatAudienceScore(999999), '100万');
    expect(formatAudienceScore(1000000), '100万+');
  });

  testWidgets('console button opens the console sheet', (tester) async {
    await pumpRoom(tester);
    await tester.tap(find.byKey(const Key('consoleButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('控制台'), findsOneWidget);
    expect(find.text('1. 直播间壁纸'), findsOneWidget);

    await tester.tap(find.byKey(const Key('consoleCloseButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('控制台'), findsNothing);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('直播广场 pill opens the live square sheet and switches rooms', (
    tester,
  ) async {
    final controller = await pumpRoom(tester);
    controller.setCapturedRooms(const [
      CapturedRoom(input: 'a', roomId: 'r1', nickname: '主播甲'),
      CapturedRoom(input: 'b', roomId: 'r2', nickname: '主播乙'),
    ]);
    await tester.pump();
    await tester.tap(find.byKey(const Key('liveSquarePill')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('liveSquareTitle')), findsOneWidget);
    expect(find.byKey(const Key('liveSquareRoom_0')), findsOneWidget);
    expect(find.byKey(const Key('liveSquareRoom_1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('liveSquareRoom_1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(controller.roomIndex, 1);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('clean screen hides overlays and tapping restores them', (
    tester,
  ) async {
    final controller = await pumpRoom(tester);
    controller.setCleanScreen(true);
    await tester.pump();
    expect(find.byKey(const Key('chatInput')), findsNothing);
    expect(find.byKey(const Key('consoleButton')), findsNothing);

    await tester.tapAt(const Offset(180, 420));
    await tester.pump();
    expect(controller.state.display.cleanScreen, isFalse);
    expect(find.byKey(const Key('chatInput')), findsOneWidget);
    expect(find.byKey(const Key('consoleButton')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('double-tapping live room screen pauses and resumes wallpaper video', (
    tester,
  ) async {
    final controller = await pumpRoom(
      tester,
      initial: RoomState.initial().copyWith(
        background: const BackgroundState(
          kind: BackgroundKind.video,
          path: '/tmp/live_wallpaper.mp4',
        ),
      ),
    );
    expect(
      tester.widget<RoomBackground>(find.byType(RoomBackground)).paused,
      isFalse,
    );
    // 单击不再触发暂停/任何壁纸操作。
    await tester.tapAt(const Offset(180, 300));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      tester.widget<RoomBackground>(find.byType(RoomBackground)).paused,
      isFalse,
    );
    await doubleTapAt(tester, const Offset(180, 300));
    expect(
      tester.widget<RoomBackground>(find.byType(RoomBackground)).paused,
      isTrue,
    );
    await doubleTapAt(tester, const Offset(180, 300));
    expect(
      tester.widget<RoomBackground>(find.byType(RoomBackground)).paused,
      isFalse,
    );

    // 切换背景后暂停状态自动复位。
    await doubleTapAt(tester, const Offset(180, 300));
    expect(
      tester.widget<RoomBackground>(find.byType(RoomBackground)).paused,
      isTrue,
    );
    controller.update(
      (s) => s.copyWith(
        background: const BackgroundState(
          kind: BackgroundKind.image,
          path: '/tmp/other.jpg',
        ),
      ),
    );
    await tester.pump();
    expect(
      tester.widget<RoomBackground>(find.byType(RoomBackground)).paused,
      isFalse,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('watermark defaults on; only exempt members hide it', (
    tester,
  ) async {
    configurePhoneView(tester);
    Future<void> pumpWith(SessionController session) async {
      final controller = RoomController(
        MemoryRoomStore(),
        debounce: Duration.zero,
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        buildTestApp(
          home: const LiveRoomPage(),
          controller: controller,
          session: session,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    // 非会员：默认显示水印。
    final normalSession = await loggedInSession(
      isSvip: false,
      watermarkEnabled: true,
    );
    await pumpWith(normalSession);
    expect(find.textContaining('去水印'), findsWidgets);
    await tester.pumpWidget(const SizedBox());

    // 开通会员(SVIP)后自动去水印。
    final svipSession = await loggedInSession(
      isSvip: true,
      watermarkEnabled: true,
      watermarkExempt: true,
    );
    await pumpWith(svipSession);
    expect(find.textContaining('去水印'), findsNothing);
    await tester.pumpWidget(const SizedBox());

    // 绑定代理开启「会员去水印」后，该代理的会员也免水印。
    final agentMemberSession = await loggedInSession(
      isSvip: true,
      watermarkEnabled: true,
      watermarkExempt: true,
    );
    await pumpWith(agentMemberSession);
    expect(find.textContaining('去水印'), findsNothing);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('shows PK, group overlays and system danmaku', (tester) async {
    final controller = await pumpRoom(tester);
    controller.toggleSingleVote();
    await tester.pump();
    expect(find.text('冲刺中'), findsOneWidget);
    expect(find.byKey(const Key('roomPkOverlayLayer')), findsOneWidget);

    controller.setGroupMode(GroupMode.team);
    await tester.pump();
    // 对齐原版 1.1.55：房间内不显示团播/语音厅三个成员头像。
    expect(find.byKey(const Key('teamGroupOverlay')), findsNothing);
    expect(find.byKey(const Key('voiceHallOverlay')), findsNothing);
    expect(find.text('琪琪宝贝'), findsNothing);

    await tester.pump(const Duration(milliseconds: 5600));
    final texts = find.descendant(
      of: find.byType(DanmakuLayer),
      matching: find.byType(Text),
    );
    expect(texts, findsWidgets);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('typing in 说点什么 opens white input panel and sends to chat', (
    tester,
  ) async {
    await pumpRoom(tester);
    // 原版流程：点击底部胶囊 → 白色输入面板（输入框在输入法上方）。
    await tester.tap(find.byKey(const Key('chatInputTapArea')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('roomInputField')), findsOneWidget);
    expect(find.text('说点什么'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('roomInputSendButton')), findsOneWidget);
    // 抖音式工具栏：两活动入口 + 👏 + 播放/语音/表情/更多 4 个圆按钮。
    expect(find.byKey(const Key('inputBannerCarnival')), findsOneWidget);
    expect(find.byKey(const Key('inputBannerTakewin')), findsOneWidget);
    expect(find.byKey(const Key('inputClapButton')), findsOneWidget);
    expect(find.byKey(const Key('inputPlaySparkleButton')), findsOneWidget);
    expect(find.byKey(const Key('inputVoiceButton')), findsOneWidget);
    expect(find.byKey(const Key('roomInputSmileyButton')), findsOneWidget);
    expect(find.byKey(const Key('roomInputMoreButton')), findsOneWidget);

    // 👏 点一下直接发鼓掌表情弹幕（不是插入输入框）。
    await tester.tap(find.byKey(const Key('inputClapButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == 'assets/chat71/17.png',
      ),
      findsWidgets,
    );
    expect(find.text('[鼓掌]'), findsNothing);

    // 表情按钮展开全部表情；⊕ 展开 12 个快捷表情。
    await tester.tap(find.byKey(const Key('roomInputSmileyButton')));
    await tester.pump();
    expect(find.byKey(const Key('roomInputFace_0')), findsOneWidget);
    await tester.tap(find.byKey(const Key('roomInputSmileyButton')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('roomInputMoreButton')));
    await tester.pump();
    expect(find.byKey(const Key('quickEmoji_比心')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('roomInputField')), '大家好呀');
    await tester.pump();
    await tester.tap(find.byKey(const Key('roomInputSendButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('roomInputField')), findsNothing);
    expect(find.textContaining('大家好呀', findRichText: true), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('10-minute room limit is disabled', (tester) async {
    final controller = await pumpRoom(
      tester,
      initial: RoomState.initial().copyWith(
        display: RoomState.initial().display.copyWith(danmakuSpeed: 0),
      ),
    );
    controller.applyCapturedRoom(
      const CapturedRoom(input: 'link', roomId: '42', nickname: '采集主播'),
    );
    await tester.pump();
    await tester.pump(const Duration(minutes: 11));
    await tester.pump();
    expect(find.byKey(const Key('roomLimitRestartButton')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('gift effect layer paints above the chat danmaku feed', (
    tester,
  ) async {
    await pumpRoom(tester);
    final stack = tester.widget<Stack>(
      find.byWidgetPredicate(
        (w) =>
            w is Stack &&
            w.children.any((c) => c.key == const Key('roomGiftEffectLayer')) &&
            w.children.any((c) => c.key == const Key('roomDanmakuLayer')),
      ),
    );
    final danmakuIndex = stack.children.indexWhere(
      (c) => c.key == const Key('roomDanmakuLayer'),
    );
    final effectIndex = stack.children.indexWhere(
      (c) => c.key == const Key('roomGiftEffectLayer'),
    );
    expect(danmakuIndex, greaterThanOrEqualTo(0));
    expect(effectIndex, greaterThan(danmakuIndex));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets(
    'my info dialog show-avatar switch hides input avatar and widens input pill',
    (tester) async {
      final controller = await pumpRoom(tester);
      // 原版默认不显示「说点什么」左侧头像（控制台「我」默认关），先打开再验证开关。
      expect(find.byKey(const Key('inputAvatarButton')), findsNothing);
      controller.update((s) => s.copyWith(showInputAvatar: true));
      await tester.pump();
      final avatarCenterBefore = tester.getCenter(
        find.byKey(const Key('inputAvatarButton')),
      );
      final pillBefore = tester.getRect(find.byKey(const Key('chatInput')));
      expect(pillBefore.left, greaterThan(avatarCenterBefore.dx));

      // 点击输入框左侧头像 → 我的信息弹窗，含「显示头像」开关（默认开）。
      await tester.tap(find.byKey(const Key('inputAvatarButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('我的信息'), findsOneWidget);
      expect(find.text('显示头像'), findsOneWidget);
      final sw = tester.widget<Switch>(
        find.byKey(const Key('myInfoShowAvatarSwitch')),
      );
      expect(sw.value, isTrue);

      await tester.tap(find.byKey(const Key('myInfoShowAvatarSwitch')));
      await tester.pump();
      expect(controller.state.showInputAvatar, isFalse);

      // 关闭弹窗后：头像隐藏，输入胶囊左移到原来头像的位置（对齐抖音）。
      await tester.tapAt(const Offset(5, 5));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('inputAvatarButton')), findsNothing);
      final pillAfter = tester.getRect(find.byKey(const Key('chatInput')));
      expect(pillAfter.left, lessThan(pillBefore.left));
      expect(pillAfter.left, lessThan(avatarCenterBefore.dx));
      expect(pillAfter.right, closeTo(pillBefore.right, 0.01));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets(
    'double-tapping default wallpaper confirms 更改壁纸 and opens shared wallpaper settings',
    (tester) async {
      await pumpRoom(tester);
      // 单击已去掉：单击不弹任何东西。
      await tester.tapAt(const Offset(180, 300));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('更改壁纸'), findsNothing);
      expect(find.byKey(const Key('roomWallpaperSheet')), findsNothing);

      // 默认壁纸：双击 → 弹出「更改壁纸」确认框。
      await doubleTapAt(tester, const Offset(180, 300));
      expect(find.text('更改壁纸'), findsOneWidget);
      expect(find.text('是否更改直播间壁纸？'), findsOneWidget);

      // 取消：关闭确认框，不打开壁纸设置。
      await tester.tap(find.byKey(const Key('changeWallpaperCancelButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('更改壁纸'), findsNothing);
      expect(find.byKey(const Key('roomWallpaperSheet')), findsNothing);

      // 再次双击 → 确认 → 打开与控制台「1. 直播间壁纸」相同的设置程序。
      await doubleTapAt(tester, const Offset(180, 300));
      expect(find.text('更改壁纸'), findsOneWidget);
      await tester.tap(find.byKey(const Key('changeWallpaperConfirmButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const Key('roomWallpaperSheet')), findsOneWidget);
      expect(find.text('直播间壁纸'), findsOneWidget);
      expect(find.byKey(const Key('serverWallpaperButton')), findsOneWidget);
      expect(find.byKey(const Key('pickMediaButton')), findsOneWidget);
      expect(find.byKey(const Key('resetBackgroundButton')), findsOneWidget);

      await tester.tap(find.byKey(const Key('roomWallpaperSheetClose')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('roomWallpaperSheet')), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );
}
