import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/pages/exhibition_page.dart';
import 'package:xingguangzhilian/pages/live_room_page.dart';
import 'package:xingguangzhilian/pages/feedback_page.dart';
import 'package:xingguangzhilian/pages/personal_center_page.dart';
import 'package:xingguangzhilian/pages/recharge_page.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/services/gift_catalog_service.dart';
import 'package:xingguangzhilian/services/gift_controller.dart';
import 'package:xingguangzhilian/services/level_icon_version.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/state/session_controller.dart';
import 'package:xingguangzhilian/widgets/room/gift_banner_overlay.dart';
import 'package:xingguangzhilian/widgets/room/gift_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/gift_fakes.dart';
import '../helpers/test_harness.dart';

class _GiftEnv {
  _GiftEnv({
    required this.gc,
    required this.benefits,
    required this.session,
    required this.room,
  });

  final GiftController gc;
  final FakeBenefitsService benefits;
  final SessionController session;
  final RoomController room;
}

Future<_GiftEnv> _giftEnv({int diamonds = 1000000, bool isSvip = false}) async {
  SharedPreferences.setMockInitialValues({});
  final session = await loggedInSession(diamonds: diamonds, isSvip: isSvip);
  final benefits = FakeBenefitsService(balance: diamonds);
  final gc = GiftController(
    session: session,
    benefits: benefits,
    catalogService: GiftCatalogService(),
  );
  await gc.init();
  final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
  addTearDown(gc.dispose);
  addTearDown(room.dispose);
  return _GiftEnv(gc: gc, benefits: benefits, session: session, room: room);
}

Future<void> _pumpFeature(
  WidgetTester tester,
  _GiftEnv env,
  Widget home,
) async {
  configurePhoneView(tester);
  await tester.pumpWidget(
    buildTestApp(
      home: home,
      controller: env.room,
      session: env.session,
      benefits: env.benefits,
      giftController: env.gc,
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets(
    'gift panel sends gift, stays open, shows combo and supports combo',
    (tester) async {
      final env = (await tester.runAsync(() => _giftEnv(diamonds: 1000)))!;
      configurePhoneView(tester);
      await tester.pumpWidget(
        buildTestApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showGiftPanel(context),
                  child: const Text('open gift panel'),
                ),
              ),
            ),
          ),
          controller: env.room,
          session: env.session,
          benefits: env.benefits,
          giftController: env.gc,
        ),
      );
      await tester.tap(find.text('open gift panel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('送礼有惊喜'), findsOneWidget);
      expect(find.text('最高6.5万宝石 >'), findsOneWidget);
      expect(find.text('1000'), findsOneWidget);

      await tester.tap(find.byKey(const Key('giftTab_exhibition')));
      await tester.pump();
      expect(find.byKey(const Key('openExhibitionButton')), findsOneWidget);

      await tester.tap(find.byKey(const Key('giftCell_exhibition_小心心')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const Key('giftSendButton')), findsOneWidget);
      await tester.tap(find.byKey(const Key('giftSendButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // 原版：送完后礼物面板保持打开，礼物格变为连击按钮，余额/聊天行/横幅更新。
      expect(env.benefits.consumeCalls.length, 1);
      expect(env.benefits.consumeCalls.first['gift_name'], '小心心');
      expect(env.benefits.consumeCalls.first['unit_price'], 1);
      expect(env.benefits.consumeCalls.first['count'], 1);
      expect(find.text('送礼有惊喜'), findsOneWidget);
      expect(find.byKey(const Key('giftComboButton')), findsOneWidget);
      expect(find.byKey(const Key('giftComboCount')), findsOneWidget);
      expect(env.session.user!.diamonds, 999);
      expect(env.gc.effect, isNull);
      expect(env.gc.banners.length, 1);
      expect(env.gc.banners.single.giftName, '小心心');
      expect(env.gc.banners.single.count, 1);
      expect(env.gc.banners.single.backgroundTier, 1);
      expect(env.gc.combo?.comboCount, 1);
      expect(
        env.gc.combo?.deadline.difference(DateTime.now()).inSeconds,
        greaterThanOrEqualTo(2),
      );

      await env.gc.sendCombo();
      await tester.pump();
      expect(env.gc.combo?.comboCount, 2);
      expect(env.gc.banners.single.count, 2);
      expect(env.session.user!.diamonds, 998);

      env.gc.cancelCombo();
      env.gc.clearBanners();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets(
    'effect gift closes panel and shows room countdown combo button',
    (tester) async {
      final env = (await tester.runAsync(() => _giftEnv(diamonds: 100000)))!;
      // 本测试只验证礼物窗关闭与房间连击按钮/徽标，不启动视频下载计时器。
      env.benefits.failVideo = true;
      configurePhoneView(tester);
      await tester.pumpWidget(
        buildTestApp(
          home: const LiveRoomPage(),
          controller: env.room,
          session: env.session,
          benefits: env.benefits,
          giftController: env.gc,
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('giftEntryButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.byKey(const Key('giftTab_exhibition')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('giftCell_exhibition_比心')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.byKey(const Key('giftSendButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // 有特效礼物：礼物窗立刻关闭，房间内显示「倒计时数字 / 连击」按钮。
      expect(find.text('送礼有惊喜'), findsNothing);
      expect(find.byKey(const Key('roomComboButton')), findsOneWidget);
      expect(find.byKey(const Key('roomComboCountdown')), findsOneWidget);
      expect(find.byKey(const Key('roomComboCount')), findsOneWidget);
      expect(find.text('连击'), findsOneWidget);
      expect(find.text('长按\n连击'), findsNothing);

      final effectId = env.gc.effect?.id;
      if (effectId != null) env.gc.dismissEffect(effectId);
      env.gc.cancelCombo();
      env.gc.clearBanners();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets(
    'combo animation persists after closing and reopening gift panel',
    (tester) async {
      final env = (await tester.runAsync(() => _giftEnv(diamonds: 1000)))!;
      configurePhoneView(tester);
      await tester.pumpWidget(
        buildTestApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showGiftPanel(context),
                  child: const Text('open gift panel'),
                ),
              ),
            ),
          ),
          controller: env.room,
          session: env.session,
          benefits: env.benefits,
          giftController: env.gc,
        ),
      );
      await tester.tap(find.text('open gift panel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.byKey(const Key('giftCell_tuijian_玫瑰')));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.byKey(const Key('giftSendButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('giftComboButton')), findsOneWidget);
      expect(find.text('1'), findsWidgets);

      // 退出礼物面板后再打开礼物托盘，连击按钮仍在原礼物格。
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('送礼有惊喜'), findsNothing);
      await tester.tap(find.text('open gift panel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const Key('giftComboButton')), findsOneWidget);
      expect(find.byKey(const Key('giftComboCount')), findsOneWidget);

      env.gc.cancelCombo();
      env.gc.clearBanners();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets('gift panel top structure matches the original layout', (
    tester,
  ) async {
    final env = (await tester.runAsync(() => _giftEnv(diamonds: 1000)))!;
    configurePhoneView(tester);
    await tester.pumpWidget(
      buildTestApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showGiftPanel(context),
                child: const Text('open gift panel'),
              ),
            ),
          ),
        ),
        controller: env.room,
        session: env.session,
        benefits: env.benefits,
        giftController: env.gc,
      ),
    );
    await tester.tap(find.text('open gift panel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byKey(const Key('giftHintBubble')), findsOneWidget);
    expect(find.text('1.长按礼物图标可赠送1314小心心'), findsOneWidget);
    expect(find.byKey(const Key('giftChest')), findsOneWidget);
    expect(find.byKey(const Key('giftWallet')), findsOneWidget);
    expect(find.byKey(const Key('giftLevelButton')), findsOneWidget);
    expect(find.byKey(const Key('giftWalletBalance')), findsOneWidget);
    expect(find.byKey(const Key('giftRecordsButton')), findsNothing);
    expect(find.byKey(const Key('giftSortButton')), findsNothing);
    expect(find.byKey(const Key('giftCollectionButton')), findsNothing);

    // 推荐 tab shows the album banner by default.
    expect(find.text('送礼集图鉴，点亮专属印记'), findsOneWidget);
    expect(find.text('送心仪礼物可自定义图鉴'), findsOneWidget);
    expect(find.text('查看图鉴'), findsOneWidget);

    // Tapping the active tab expands the filter row.
    expect(find.text('默认排序'), findsNothing);
    await tester.tap(find.byKey(const Key('giftTab_recommend')));
    await tester.pump();
    expect(find.text('默认排序'), findsOneWidget);
    expect(find.text('百钻'), findsOneWidget);
    expect(find.text('千钻'), findsOneWidget);
    expect(find.text('万钻'), findsOneWidget);

    // 百钻 filters out cheap gifts (e.g. 一起打call 9 钻).
    await tester.tap(find.text('百钻'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('giftCell_tuijian_一起打call')), findsNothing);
    expect(find.byKey(const Key('giftCell_tuijian_多喝热水')), findsOneWidget);

    // Closing the hint bubble hides it.
    await tester.tap(find.byKey(const Key('giftHintClose')));
    await tester.pump();
    expect(find.byKey(const Key('giftHintBubble')), findsNothing);

    env.gc.cancelCombo();
    env.gc.clearBanners();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('diamond editing is SVIP-only in personal center', (
    tester,
  ) async {
    final env = (await tester.runAsync(() => _giftEnv(diamonds: 2000)))!;
    await _pumpFeature(tester, env, const PersonalCenterPage());
    expect(find.text('SVIP专属'), findsWidgets);
    await tester.tap(find.byKey(const Key('editDiamondsButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('diamondsField')), findsNothing);
    expect(find.text('仅 SVIP 会员可修改钻石余额'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));

    final svipEnv = (await tester.runAsync(
      () => _giftEnv(diamonds: 2000, isSvip: true),
    ))!;
    await _pumpFeature(tester, svipEnv, const PersonalCenterPage());
    await tester.tap(find.byKey(const Key('editDiamondsButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('diamondsField')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets(
    'album opens inside the panel and long-press shows quick send row',
    (tester) async {
      final env = (await tester.runAsync(() => _giftEnv(diamonds: 100000)))!;
      configurePhoneView(tester);
      await tester.pumpWidget(
        buildTestApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showGiftPanel(context),
                  child: const Text('open gift panel'),
                ),
              ),
            ),
          ),
          controller: env.room,
          session: env.session,
          benefits: env.benefits,
          giftController: env.gc,
        ),
      );
      await tester.tap(find.text('open gift panel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.byKey(const Key('discoverAlbumButton')));
      await tester.pump();
      expect(find.byKey(const Key('giftAlbumBack')), findsOneWidget);
      expect(find.text('礼物图鉴'), findsOneWidget);
      expect(find.byKey(const Key('giftCollectionProgress')), findsOneWidget);
      await tester.tap(find.byKey(const Key('giftAlbumBack')));
      await tester.pump();
      expect(find.byKey(const Key('giftAlbumBack')), findsNothing);

      // 长按 小心心 显示原版快捷连送条（10/66/188/520/999/1314）
      await tester.longPress(find.byKey(const Key('giftCell_tuijian_小心心')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('giftQuickSendRow')), findsOneWidget);
      expect(find.byKey(const Key('toggleCommonButton')), findsOneWidget);
      expect(find.text('添加常用'), findsOneWidget);
      expect(find.byKey(const Key('giftQuickSend_10')), findsOneWidget);
      expect(find.byKey(const Key('giftQuickSend_66')), findsOneWidget);
      expect(find.text('送10个'), findsOneWidget);
      expect(find.byKey(const Key('giftSendButton')), findsOneWidget);
      // 单击其他礼物收起快捷连送条
      await tester.tap(find.byKey(const Key('giftCell_tuijian_玫瑰')));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const Key('giftQuickSendRow')), findsNothing);
      // 再次长按并左滑快捷条，可看到原版 1314 小心心选项
      await tester.longPress(find.byKey(const Key('giftCell_tuijian_小心心')));
      await tester.pump();
      await tester.drag(
        find.byKey(const Key('giftQuickSendRow')),
        const Offset(-900, 0),
      );
      await tester.pump();
      expect(find.byKey(const Key('giftQuickSend_1314')), findsOneWidget);
      expect(find.text('送1314个'), findsOneWidget);
      env.gc.cancelCombo();
      env.gc.clearBanners();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets('long pressing the room combo button keeps sending combos', (
    tester,
  ) async {
    final env = (await tester.runAsync(() => _giftEnv(diamonds: 100000)))!;
    configurePhoneView(tester);
    await tester.pumpWidget(
      buildTestApp(
        home: const LiveRoomPage(),
        controller: env.room,
        session: env.session,
        benefits: env.benefits,
        giftController: env.gc,
      ),
    );
    await tester.pump();
    final gift = env.gc.catalog!.findByKey('tuijian/玫瑰')!;
    await env.gc.sendGift(gift, count: 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(env.benefits.consumeCalls.length, 1);
    // 原版：房间里的连击按钮（带倒计时数字/连击）可长按连发。
    final comboButton = find.byKey(const Key('roomComboButton'));
    expect(comboButton, findsOneWidget);
    expect(find.byKey(const Key('giftComboButton')), findsOneWidget);

    final gesture = await tester.startGesture(tester.getCenter(comboButton));
    // 原版节奏：按住 280ms 触发第一次连击，之后每 100ms 连发。
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 20));
    final afterHold = env.benefits.consumeCalls.length;
    expect(afterHold, 2);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 20));
    expect(env.benefits.consumeCalls.length, greaterThan(afterHold));
    await gesture.up();
    await tester.pump();
    final afterRelease = env.benefits.consumeCalls.length;
    await tester.pump(const Duration(milliseconds: 500));
    expect(env.benefits.consumeCalls.length, afterRelease);

    final effectId = env.gc.effect?.id;
    if (effectId != null) env.gc.dismissEffect(effectId);
    env.gc.cancelCombo();
    env.gc.clearBanners();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('exhibition page lights all floors via consume-gift', (
    tester,
  ) async {
    final env = (await tester.runAsync(() => _giftEnv(diamonds: 10000000)))!;
    await _pumpFeature(tester, env, const ExhibitionPage());
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('已点亮 0 / 31 款礼物'), findsOneWidget);
    expect(find.byKey(const Key('exhibitionAllButton')), findsOneWidget);

    await tester.tap(find.byKey(const Key('exhibitionAllButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.textContaining('确认扣除'), findsWidgets);
    await tester.tap(find.byKey(const Key('exhibitionConfirmButton')));
    await tester.pump();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(env.benefits.consumeCalls.length, 31);
    expect(env.benefits.consumeCalls.every((c) => c['count'] == 1), isTrue);
    expect(find.textContaining('已点亮 31 / 31 款礼物'), findsOneWidget);
    expect(find.text('已满贯'), findsWidgets);
    env.gc.cancelCombo();
    env.gc.clearBanners();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('exhibition hall shows v1.1.60 visuals and lights one slot', (
    tester,
  ) async {
    final env = (await tester.runAsync(() => _giftEnv(diamonds: 10000000)))!;
    final gift = env.gc.exhibitionItems.first;
    await _pumpFeature(tester, env, const ExhibitionPage());
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('exhibitionHallSky')), findsOneWidget);
    expect(find.byKey(const Key('exhibitionRoof')), findsOneWidget);
    expect(find.byKey(const Key('exhibitionFloorRow_0')), findsOneWidget);
    final slot = find.byKey(Key('exhibitionSlot_${gift.name}'));
    expect(slot, findsOneWidget);
    expect(find.byKey(Key('exhibitionSlotLight_${gift.name}')), findsNothing);

    await tester.tap(slot);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.textContaining('还差 1 个点亮'), findsOneWidget);
    await tester.tap(find.byKey(const Key('exhibitionItemConfirmButton')));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(env.benefits.consumeCalls.single['gift_name'], gift.name);
    expect(find.textContaining('已点亮 1 / 31 款礼物'), findsOneWidget);
    expect(find.byKey(Key('exhibitionSlotLight_${gift.name}')), findsOneWidget);
    final effectId = env.gc.effect?.id;
    if (effectId != null) env.gc.dismissEffect(effectId);
    env.gc.cancelCombo();
    env.gc.clearBanners();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('exhibition quick light sheet lights the lowest floor', (
    tester,
  ) async {
    final env = (await tester.runAsync(() => _giftEnv(diamonds: 10000000)))!;
    await _pumpFeature(tester, env, const ExhibitionPage());
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('exhibitionQuickButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('快速点亮甄选展馆'), findsOneWidget);
    expect(find.byKey(const Key('exhibitionQuickBuyButton')), findsOneWidget);
    final buyLabel = find.descendant(
      of: find.byKey(const Key('exhibitionQuickBuyButton')),
      matching: find.textContaining('点亮本层'),
    );
    expect(buyLabel, findsOneWidget);

    await tester.tap(find.byKey(const Key('exhibitionQuickAllCheckbox')));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const Key('exhibitionQuickBuyButton')),
        matching: find.textContaining('一键点亮'),
      ),
      findsOneWidget,
    );

    // Back to the lowest floor and confirm lighting.
    await tester.tap(find.byKey(const Key('exhibitionQuickAllCheckbox')));
    await tester.pump();
    expect(buyLabel, findsOneWidget);
    await tester.tap(find.byKey(const Key('exhibitionQuickBuyButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.textContaining('确认扣除'), findsWidgets);
    await tester.tap(find.byKey(const Key('exhibitionConfirmButton')));
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(env.benefits.consumeCalls.length, 4);
    expect(find.textContaining('已点亮 4 / 31 款礼物'), findsWidgets);
    final effectId = env.gc.effect?.id;
    if (effectId != null) env.gc.dismissEffect(effectId);
    env.gc.cancelCombo();
    env.gc.clearBanners();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets(
    'gift banner overlay shows original combo banner sliding from left',
    (tester) async {
      final env = (await tester.runAsync(() => _giftEnv(diamonds: 100000)))!;
      configurePhoneView(tester);
      await tester.pumpWidget(
        buildTestApp(
          home: Scaffold(body: GiftBannerOverlay(controller: env.gc)),
          controller: env.room,
          session: env.session,
          benefits: env.benefits,
          giftController: env.gc,
        ),
      );
      final gift = env.gc.catalog!.findByName(
        '小心心',
        preferDirectory: 'tuijian',
      )!;
      await env.gc.sendGift(gift, count: 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      expect(find.byKey(const Key('giftComboBanner')), findsOneWidget);
      final nickname = env.session.user!.nickname;
      expect(find.text(nickname), findsOneWidget);
      expect(find.text('送小心心'), findsOneWidget);
      expect(find.byKey(const Key('giftBannerCount')), findsOneWidget);
      expect(find.text('x 1'), findsOneWidget);
      final firstBannerId = env.gc.banners.single.id;
      // 连续点击（连击）原地变为 x2/x3/x4，不重新创建横幅。
      await env.gc.sendCombo();
      await env.gc.sendCombo();
      await env.gc.sendCombo();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      expect(env.gc.banners.single.id, firstBannerId);
      expect(env.gc.banners.single.count, 4);
      expect(find.text('x 4'), findsOneWidget);
      // 原版行为：无视频礼物不出现全屏特效；没有自定义的「xx 送 xx」toast。
      expect(env.gc.effect, isNull);
      expect(find.byKey(const Key('giftSenderToast')), findsNothing);

      env.gc.clearBanners();
      env.gc.cancelCombo();
      env.gc.clearBanners();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets(
    '1.1.55 gift tray animation shows on big gift banner only when enabled',
    (tester) async {
      final env = (await tester.runAsync(() => _giftEnv(diamonds: 1000000)))!;
      configurePhoneView(tester);
      await tester.pumpWidget(
        buildTestApp(
          home: Scaffold(body: GiftBannerOverlay(controller: env.gc)),
          controller: env.room,
          session: env.session,
          benefits: env.benefits,
          giftController: env.gc,
        ),
      );
      // 小心心单价 1 钻：横幅不显示托盘动画。
      final heart = env.gc.catalog!.findByName(
        '小心心',
        preferDirectory: 'tuijian',
      )!;
      await env.gc.sendGift(heart, count: 1);
      await tester.pump();
      expect(find.byKey(const Key('giftComboBanner')), findsOneWidget);
      expect(find.byKey(const Key('giftTrayAnimation')), findsNothing);
      env.gc.clearBanners();
      env.gc.cancelCombo();
      await tester.pump();

      // 丹青化龙单价 30000 钻（≥999）：默认巅峰王者托盘动画叠加在横幅上。
      expect(env.room.state.giftTray, GiftTrayStyle.apexKing);
      final big = env.gc.catalog!.findByName(
        '丹青化龙',
        preferDirectory: 'discover',
      )!;
      await env.gc.sendGift(big, count: 1);
      await tester.pump();
      expect(find.byKey(const Key('giftTrayAnimation')), findsOneWidget);
      final trayImage = tester.widget<Image>(
        find.byKey(const Key('giftTrayAnimation')),
      );
      expect(
        (trayImage.image as AssetImage).assetName,
        'assets/console/apex_king.image',
      );
      // 切换托盘样式。
      env.room.update((s) => s.copyWith(giftTray: GiftTrayStyle.roseDuke));
      await tester.pump();
      final rose = tester.widget<Image>(
        find.byKey(const Key('giftTrayAnimation')),
      );
      expect(
        (rose.image as AssetImage).assetName,
        'assets/console/rose_duke.image',
      );
      // 关闭托盘后不显示。
      env.room.update((s) => s.copyWith(giftTray: GiftTrayStyle.off));
      await tester.pump();
      expect(find.byKey(const Key('giftTrayAnimation')), findsNothing);

      env.gc.clearBanners();
      env.gc.cancelCombo();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets('sending 小心心 shows red combo ring around bottom heart button', (
    tester,
  ) async {
    final env = (await tester.runAsync(() => _giftEnv(diamonds: 100000)))!;
    configurePhoneView(tester);
    await tester.pumpWidget(
      buildTestApp(
        home: const LiveRoomPage(),
        controller: env.room,
        session: env.session,
        benefits: env.benefits,
        giftController: env.gc,
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('heartSendButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(env.benefits.consumeCalls.length, 1);
    expect(env.benefits.consumeCalls.single['gift_name'], '小心心');
    expect(find.byKey(const Key('heartComboRing')), findsOneWidget);
    expect(env.gc.effect, isNull);

    env.gc.cancelCombo();
    env.gc.clearBanners();
    await tester.pump();
    expect(find.byKey(const Key('heartComboRing')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('any gift shows combo and continuous taps update banner x1→x3', (
    tester,
  ) async {
    final env = (await tester.runAsync(() => _giftEnv(diamonds: 100000)))!;
    configurePhoneView(tester);
    await tester.pumpWidget(
      buildTestApp(
        home: const LiveRoomPage(),
        controller: env.room,
        session: env.session,
        benefits: env.benefits,
        giftController: env.gc,
      ),
    );
    await tester.pump();
    final gift = env.gc.catalog!.findByKey('tuijian/玫瑰')!;
    await env.gc.sendGift(gift, count: 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(env.benefits.consumeCalls.length, 1);
    expect(find.byKey(const Key('roomComboButton')), findsOneWidget);
    final bannerId = env.gc.banners.single.id;
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('roomComboCount')),
              matching: find.byType(Text),
            ),
          )
          .data,
      '1',
    );

    await tester.tap(find.byKey(const Key('roomComboButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(find.byKey(const Key('roomComboButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(env.benefits.consumeCalls.length, 3);
    expect(env.gc.combo?.comboCount, 3);
    expect(env.gc.banners.single.id, bannerId);
    expect(env.gc.banners.single.count, 3);
    expect(find.text('x 3'), findsOneWidget);
    // 房间连击按钮顶部次数徽标每次连击 +1（1 -> 3）。
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('roomComboCount')),
              matching: find.byType(Text),
            ),
          )
          .data,
      '3',
    );

    env.gc.cancelCombo();
    env.gc.clearBanners();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('recharge page updates diamonds through set-diamonds', (
    tester,
  ) async {
    final env = (await tester.runAsync(
      () => _giftEnv(diamonds: 1000, isSvip: true),
    ))!;
    await _pumpFeature(tester, env, const RechargePage());
    expect(find.text('余额：1000 钻'), findsOneWidget);
    await tester.tap(find.byKey(const Key('rechargePackage_50')));
    await tester.pump();
    expect(find.text('免密支付 50元'), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirmPayButton')));
    await tester.pump();
    // 抖音流程：免密支付确认页 → 本单免密支付 → 支付成功页面。
    expect(find.text('已开通免密支付，无需验证密码'), findsOneWidget);
    await tester.tap(find.byKey(const Key('payConfirmButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(env.benefits.setDiamondsCalls, [1500]);
    expect(find.text('支付成功'), findsOneWidget);
    expect(find.text('￥50'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('recharge requires SVIP membership', (tester) async {
    final env = (await tester.runAsync(() => _giftEnv(diamonds: 1000)))!;
    await _pumpFeature(tester, env, const RechargePage());
    await tester.tap(find.byKey(const Key('rechargePackage_50')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirmPayButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(env.benefits.setDiamondsCalls, isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('personal center shows new entries and opens recharge', (
    tester,
  ) async {
    final env = (await tester.runAsync(() => _giftEnv(diamonds: 2000)))!;
    env.benefits.partnerQr = 'https://example.test/qr.png';
    await _pumpFeature(tester, env, const PersonalCenterPage());
    expect(find.byKey(const Key('rechargeButton')), findsOneWidget);
    expect(find.byKey(const Key('refreshAccountButton')), findsOneWidget);
    expect(find.text('申请成为代理 · 点击联系管理员'), findsOneWidget);

    await tester.tap(find.byKey(const Key('partnerButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('扫码添加微信'), findsOneWidget);
    expect(find.text('https://example.test/qr.png'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    await tester.tap(find.byKey(const Key('rechargeButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('rechargeBalance')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('feedback page publishes, likes and replies', (tester) async {
    final env = (await tester.runAsync(() => _giftEnv(diamonds: 2000)))!;
    configurePhoneView(tester);
    await tester.pumpWidget(
      buildTestApp(
        home: const FeedbackPage(),
        controller: env.room,
        session: env.session,
        benefits: env.benefits,
        feedback: FakeFeedbackService(),
        giftController: env.gc,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('还没有建议，来发布第一条吧'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('feedbackComposer')),
      '希望增加更多礼物特效',
    );
    await tester.tap(find.byKey(const Key('feedbackSubmitButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('希望增加更多礼物特效'), findsOneWidget);

    await tester.tap(find.byKey(const Key('feedbackLike_100')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('点赞 1'), findsOneWidget);

    await tester.tap(find.byKey(const Key('feedbackReply_100')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.enterText(
      find.byKey(const Key('feedbackReplyField')),
      '同意，支持一下',
    );
    await tester.tap(find.byKey(const Key('feedbackReplySubmit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.textContaining('同意，支持一下'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  Future<void> openGiftPanelForTest(WidgetTester tester, _GiftEnv env) async {
    configurePhoneView(tester);
    await tester.pumpWidget(
      buildTestApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showGiftPanel(context),
                child: const Text('open gift panel'),
              ),
            ),
          ),
        ),
        controller: env.room,
        session: env.session,
        benefits: env.benefits,
        giftController: env.gc,
      ),
    );
    await tester.tap(find.text('open gift panel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  testWidgets('gift search covers all categories with duplicate names merged', (
    tester,
  ) async {
    final env = (await tester.runAsync(() => _giftEnv(diamonds: 1000)))!;
    await openGiftPanelForTest(tester, env);

    await tester.tap(find.byKey(const Key('giftSearchButton')));
    await tester.pump();
    expect(find.byKey(const Key('giftSearchField')), findsOneWidget);

    // 默认在推荐分类，但搜索应能命中仅存在于「发现」分类的礼物。
    await tester.enterText(find.byKey(const Key('giftSearchField')), '丹青化龙');
    await tester.pump();
    expect(find.byKey(const Key('giftCell_discover_丹青化龙')), findsOneWidget);

    // 同名礼物存在于推荐和嘉年华两个分类，全局结果只显示一次。
    await tester.enterText(find.byKey(const Key('giftSearchField')), '荣耀之巅');
    await tester.pump();
    expect(find.byKey(const Key('giftCell_tuijian_荣耀之巅')), findsOneWidget);
    expect(find.byKey(const Key('giftCell_update_荣耀之巅')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('non-SVIP cannot change level in the level picker', (
    tester,
  ) async {
    final env = (await tester.runAsync(() => _giftEnv(diamonds: 1000)))!;
    await openGiftPanelForTest(tester, env);
    final before = env.room.state.me.level;
    await tester.tap(find.byKey(const Key('giftLevelButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byKey(const Key('levelItem_10')), findsOneWidget);
    await tester.tap(find.byKey(const Key('levelItem_10')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(env.room.state.me.level, before);
    expect(find.byKey(const Key('levelsClose')), findsOneWidget);
    expect(find.text('仅 SVIP 会员可修改等级'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('SVIP can change level in the level picker', (tester) async {
    final env = (await tester.runAsync(
      () => _giftEnv(diamonds: 1000, isSvip: true),
    ))!;
    await openGiftPanelForTest(tester, env);
    await tester.tap(find.byKey(const Key('giftLevelButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tap(find.byKey(const Key('levelItem_10')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(env.room.state.me.level, 10);
    expect(find.byKey(const Key('levelsClose')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });
  testWidgets(
    'level picker offers v1..v10 icon versions, persists choice and updates',
    (tester) async {
      final env = (await tester.runAsync(() => _giftEnv(diamonds: 1000)))!;
      LevelIconVersion.notifier.value = LevelIconVersion.defaultVersion;
      await openGiftPanelForTest(tester, env);
      await tester.tap(find.byKey(const Key('giftLevelButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      for (final version in LevelIconVersion.versions) {
        expect(
          find.byKey(Key('levelVersion_$version')),
          findsOneWidget,
          reason: 'missing version chip $version',
        );
      }
      expect(find.byKey(const Key('levelIconUpdateButton')), findsOneWidget);

      await tester.tap(find.byKey(const Key('levelVersion_v5-2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(LevelIconVersion.notifier.value, 'v5-2');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(LevelIconVersion.prefsKey), 'v5-2');

      await tester.tap(find.byKey(const Key('levelIconUpdateButton')));
      await tester.pump();
      expect(find.text('更新中'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.text('等级图标已更新'), findsOneWidget);

      LevelIconVersion.notifier.value = LevelIconVersion.defaultVersion;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );
}
