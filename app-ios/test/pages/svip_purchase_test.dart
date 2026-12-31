import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/membership_plan.dart';
import 'package:xingguangzhilian/pages/svip_page.dart';
import 'package:xingguangzhilian/state/room_controller.dart';

import '../helpers/gift_fakes.dart';
import '../helpers/test_harness.dart';

Future<FakeBenefitsService> pumpSvipPage(
  WidgetTester tester, {
  FakeBenefitsService? benefits,
}) async {
  configurePhoneView(tester);
  final session = await loggedInSession(diamonds: 100, isSvip: false);
  final service = benefits ?? FakeBenefitsService(balance: 100);
  final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
  addTearDown(room.dispose);
  await tester.pumpWidget(
    buildTestApp(
      home: const SvipPage(),
      controller: room,
      session: session,
      benefits: service,
      chatService: FakeChatService(),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return service;
}

void main() {
  testWidgets('SVIP page embeds purchase panel without contact buttons', (
    tester,
  ) async {
    await pumpSvipPage(tester);
    expect(find.byKey(const Key('svipPurchasePanel')), findsOneWidget);
    expect(find.byKey(const Key('svipPurchaseSheet')), findsNothing);
    expect(find.text('选择会员套餐'), findsOneWidget);
    expect(find.byKey(const Key('svipPurchaseContactButton')), findsNothing);
    expect(find.byKey(const Key('svipContactButton')), findsNothing);
    expect(find.textContaining('联系代理'), findsNothing);
    expect(find.byKey(const Key('svipPlan_2')), findsOneWidget);
    expect(find.text('点击进入商铺'), findsOneWidget);
    expect(find.textContaining('点击套餐可直接跳转对应商品'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('purchase sheet verifies card code and reports invalid codes', (
    tester,
  ) async {
    final service = await pumpSvipPage(tester);
    await tester.enterText(
      find.byKey(const Key('svipPurchaseCardField')),
      'BAD',
    );
    await tester.tap(find.byKey(const Key('svipPurchaseVerifyButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(service.verifiedCards, ['BAD']);
    expect(find.text('卡密格式无法识别，请复制纯卡密，不要复制整段说明'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('svipPurchaseCardField')),
      'SVIP-GOOD',
    );
    await tester.tap(find.byKey(const Key('svipPurchaseVerifyButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 200));
    expect(service.verifiedCards, ['BAD', 'SVIP-GOOD']);
    expect(find.text('开通成功'), findsOneWidget);
    expect(find.textContaining('有效期：30 天'), findsOneWidget);
    expect(find.textContaining('到期时间：2027-01-30'), findsOneWidget);
    await tester.tap(find.byKey(const Key('svipCardSuccessConfirmButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('svipPurchasePanel')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('purchase sheet buy card button shows purchase link', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.liveroom.app_update'),
      (call) async => false,
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('com.liveroom.app_update'),
        null,
      );
    });
    final benefits = FakeBenefitsService(balance: 100)
      ..purchaseUrl = 'https://example.test/buy';
    await pumpSvipPage(tester, benefits: benefits);
    await tester.tap(find.byKey(const Key('svipPurchaseBuyCardButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('https://example.test/buy'), findsOneWidget);
    expect(find.text('复制链接'), findsOneWidget);
    expect(find.text('打开链接'), findsOneWidget);
    expect(benefits.purchasePlanIds, [null]);
    await tester.tap(find.text('关闭'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // 直接点击套餐卡片即可跳转该套餐商品链接，无需再点第1步。
    await tester.tap(find.byKey(const Key('svipPlan_2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(benefits.purchasePlanIds, [null, 2]);
    expect(find.text('https://example.test/buy'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('SVIP page shows backend plan prices for day/week/month/quarter/year', (
    tester,
  ) async {
    final benefits = FakeBenefitsService(balance: 100)
      ..membershipPlans = const [
        MembershipPlan(id: 1, name: '天卡', days: 1, priceCents: 600),
        MembershipPlan(id: 2, name: '周卡', days: 7, priceCents: 1800),
        MembershipPlan(id: 3, name: '月卡', days: 30, priceCents: 3000),
        MembershipPlan(id: 4, name: '季卡', days: 90, priceCents: 8800),
        MembershipPlan(id: 5, name: '年卡', days: 365, priceCents: 29800),
      ];
    await pumpSvipPage(tester, benefits: benefits);
    expect(find.byKey(const Key('svipPriceSection')), findsNothing);
    for (var i = 1; i <= 5; i++) {
      expect(find.byKey(Key('svipPlan_$i')), findsOneWidget);
    }
    expect(find.text('¥6'), findsOneWidget);
    expect(find.text('¥18'), findsOneWidget);
    expect(find.text('¥30'), findsOneWidget);
    expect(find.text('¥88'), findsOneWidget);
    expect(find.text('¥298'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('SVIP page has no simulated gift banners', (tester) async {
    await pumpSvipPage(tester);
    expect(find.byKey(const Key('svipPurchaseSimBanners')), findsNothing);
    expect(find.textContaining('送出 '), findsNothing);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('送出 '), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });
}
