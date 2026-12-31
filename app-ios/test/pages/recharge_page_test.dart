import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/pages/recharge_page.dart';
import 'package:xingguangzhilian/services/gift_catalog_service.dart';
import 'package:xingguangzhilian/services/gift_controller.dart';
import 'package:xingguangzhilian/state/room_controller.dart';

import '../helpers/gift_fakes.dart';
import '../helpers/test_harness.dart';

Future<FakeBenefitsService> _pumpRecharge(
  WidgetTester tester, {
  int diamonds = 1000,
  bool isSvip = true,
}) async {
  configurePhoneView(tester);
  final session = await loggedInSession(diamonds: diamonds, isSvip: isSvip);
  final benefits = FakeBenefitsService(balance: diamonds);
  final gc = GiftController(
    session: session,
    benefits: benefits,
    catalogService: GiftCatalogService(),
  );
  final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
  addTearDown(gc.dispose);
  addTearDown(room.dispose);
  await tester.pumpWidget(
    buildTestApp(
      home: const RechargePage(),
      controller: room,
      session: session,
      benefits: benefits,
      giftController: gc,
    ),
  );
  await tester.pump();
  return benefits;
}

String _richText(WidgetTester tester, Key key) {
  final widget = tester.widget(find.byKey(key));
  if (widget is Text) {
    return widget.textSpan?.toPlainText() ?? widget.data ?? '';
  }
  return '';
}

void main() {
  testWidgets('recharge page follows Douyin layout and 免密支付 confirm', (
    tester,
  ) async {
    await _pumpRecharge(tester);
    expect(find.text('充值'), findsOneWidget);
    expect(find.text('余额：1000 钻'), findsOneWidget);
    // 抖音档位：60/100/200/300/500 + 其他金额。
    expect(find.byKey(const Key('rechargePackage_6')), findsOneWidget);
    expect(find.byKey(const Key('rechargePackage_10')), findsOneWidget);
    expect(find.byKey(const Key('rechargePackage_20')), findsOneWidget);
    expect(find.byKey(const Key('rechargePackage_30')), findsOneWidget);
    expect(find.byKey(const Key('rechargePackage_50')), findsOneWidget);
    expect(find.text('6元'), findsOneWidget);
    expect(find.text('10元'), findsOneWidget);
    expect(find.text('20元'), findsOneWidget);
    expect(find.text('30元'), findsOneWidget);
    expect(find.text('50元'), findsOneWidget);
    expect(find.text('其他金额'), findsOneWidget);
    expect(find.text('最低可充1元'), findsOneWidget);
    expect(find.text('农业银行储蓄卡 (4373)'), findsOneWidget);
    expect(find.text('返600支付积分'), findsOneWidget);
    expect(find.text('免密支付 20元'), findsOneWidget);

    await tester.tap(find.byKey(const Key('rechargePackage_50')));
    await tester.pump();
    expect(find.text('免密支付 50元'), findsOneWidget);

    // 点击「免密支付」→ 免密支付确认页（无支付密码）。
    await tester.tap(find.byKey(const Key('confirmPayButton')));
    await tester.pump();
    expect(find.text('已开通免密支付，无需验证密码'), findsOneWidget);
    expect(find.text('本单免密支付'), findsOneWidget);
    expect(find.text('30天内不再提示'), findsOneWidget);
    expect(
      _richText(tester, const Key('payConfirmAmount')),
      '¥50.00',
    );

    await tester.tap(find.byKey(const Key('payConfirmNoRemind')));
    await tester.pump();

    // 关闭确认页回到充值主页。
    await tester.tap(find.byKey(const Key('payConfirmClose')));
    await tester.pump();
    expect(find.text('免密支付 50元'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('payment method page follows Douyin', (tester) async {
    await _pumpRecharge(tester);
    await tester.tap(find.byKey(const Key('rechargePayMethod')));
    await tester.pump();
    expect(find.text('抖音支付'), findsOneWidget);
    expect(find.text('推荐'), findsOneWidget);
    expect(find.text('最近使用过'), findsOneWidget);
    expect(find.text('亲情卡（地铁13号线）'), findsOneWidget);
    expect(find.text('农业银行储蓄卡 (4373)'), findsOneWidget);
    expect(find.text('农业银行储蓄卡 (8875)'), findsOneWidget);
    expect(find.text('免密支付'), findsOneWidget);

    await tester.tap(find.byKey(const Key('payMethod_2')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('payMethodSubmit')));
    await tester.pump();
    expect(find.text('已开通免密支付，无需验证密码'), findsOneWidget);
    expect(_richText(tester, const Key('payConfirmAmount')), '¥20.00');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets(
    'custom amount keypad, 免密支付 and success page follow Douyin',
    (tester) async {
      final benefits = await _pumpRecharge(tester);

      // 点击「其他金额」→ 抖音其他金额键盘页。
      await tester.tap(find.byKey(const Key('rechargePackageCustom')));
      await tester.pump();
      expect(find.text('充值金额'), findsOneWidget);
      expect(find.text('钻石数量'), findsOneWidget);
      expect(find.text('0钻'), findsOneWidget);
      expect(find.text('50元'), findsOneWidget);
      expect(find.text('200元'), findsOneWidget);
      expect(find.text('1000元'), findsOneWidget);
      expect(find.text('10000元'), findsOneWidget);
      expect(find.byKey(const Key('rechargeKey_1')), findsOneWidget);
      expect(find.byKey(const Key('rechargeKey_0')), findsOneWidget);
      expect(find.byKey(const Key('rechargeKeyDelete')), findsOneWidget);
      expect(find.byKey(const Key('rechargeCustomSubmit')), findsOneWidget);

      // 快速金额 50元 → 500 钻（1 元 = 10 钻）。
      await tester.tap(find.byKey(const Key('rechargeQuick_50')));
      await tester.pump();
      expect(find.text('500钻'), findsOneWidget);
      expect(_richText(tester, const Key('rechargeCustomAmount')), '50 元');

      // 数字键盘输入与删除。
      await tester.tap(find.byKey(const Key('rechargeKey_1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('rechargeKey_0')));
      await tester.pump();
      expect(_richText(tester, const Key('rechargeCustomAmount')), '5010 元');
      expect(find.text('50100钻'), findsOneWidget);
      await tester.tap(find.byKey(const Key('rechargeKeyDelete')));
      await tester.pump();
      expect(_richText(tester, const Key('rechargeCustomAmount')), '501 元');

      // 返回键回到充值主页。
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('免密支付 20元'), findsOneWidget);

      // 不输入直接点「充值」提示最低可充 1 元。
      await tester.tap(find.byKey(const Key('rechargePackageCustom')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('rechargeCustomSubmit')));
      await tester.pump();
      expect(find.text('最低可充1元'), findsWidgets);
      expect(benefits.setDiamondsCalls, isEmpty);

      // 输入 10 元 → 充值 → 免密支付确认页（¥10.00）。
      await tester.tap(find.byKey(const Key('rechargeKey_1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('rechargeKey_0')));
      await tester.pump();
      expect(find.text('100钻'), findsOneWidget);
      await tester.tap(find.byKey(const Key('rechargeCustomSubmit')));
      await tester.pump();
      expect(find.text('已开通免密支付，无需验证密码'), findsOneWidget);
      expect(_richText(tester, const Key('payConfirmAmount')), '¥10.00');

      // 点击「本单免密支付」→ 支付处理 → 支付成功页面。
      await tester.tap(find.byKey(const Key('payConfirmButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(benefits.setDiamondsCalls, [1100]);
      expect(find.text('支付成功'), findsOneWidget);
      expect(find.byKey(const Key('rechargeSuccessAmount')), findsOneWidget);
      expect(find.text('￥10'), findsOneWidget);
      expect(find.byKey(const Key('rechargeSuccessDiamonds')), findsOneWidget);
      expect(find.text('+100 钻'), findsOneWidget);
      expect(find.text('支付时间'), findsOneWidget);
      expect(find.text('可兑话费红包'), findsOneWidget);
      expect(find.text('点击领'), findsOneWidget);
      expect(find.text('抖音支付  |  过亿人都在用'), findsOneWidget);
      expect(find.text('完成'), findsOneWidget);

      await tester.tap(find.byKey(const Key('rechargeRedpacket')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('暂无可领取的话费红包'), findsOneWidget);

      await tester.tap(find.byKey(const Key('rechargeDoneButton')));
      await tester.pump();

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets('non-SVIP sees recharge notice and is blocked with hint', (
    tester,
  ) async {
    final benefits = await _pumpRecharge(tester, isSvip: false);
    expect(find.byKey(const Key('rechargeSvipNotice')), findsOneWidget);
    expect(find.text('仅月卡及以上会员可充值，开通会员后可在此充值钻石'), findsOneWidget);

    // 档位充值：提示仅月卡及以上会员可充值，不进入确认页。
    await tester.tap(find.byKey(const Key('confirmPayButton')));
    await tester.pump();
    expect(find.text('仅月卡及以上会员可充值'), findsOneWidget);
    expect(find.text('已开通免密支付，无需验证密码'), findsNothing);

    // 其他金额：同样被前置拦住，不再走到服务端报别的错。
    await tester.tap(find.byKey(const Key('rechargePackageCustom')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('rechargeQuick_50')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('rechargeCustomSubmit')));
    await tester.pump();
    expect(find.text('仅月卡及以上会员可充值'), findsOneWidget);
    expect(find.text('已开通免密支付，无需验证密码'), findsNothing);
    expect(benefits.setDiamondsCalls, isEmpty);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });
}
