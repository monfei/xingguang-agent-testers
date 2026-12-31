import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/pages/agent_page.dart';
import 'package:xingguangzhilian/services/agent_extra_models.dart';
import 'package:xingguangzhilian/services/agent_service.dart';
import 'package:xingguangzhilian/state/room_controller.dart';

import '../helpers/gift_fakes.dart';
import '../helpers/test_harness.dart';

Future<void> pumpAgent(
  WidgetTester tester,
  FakeAgentService service, {
  FakeChatService? chatService,
  FakeMediaService? mediaService,
  FakeBenefitsService? benefits,
}) async {
  configurePhoneView(tester);
  final session = await loggedInSession(diamonds: 100, isSvip: false);
  final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
  addTearDown(room.dispose);
  await tester.pumpWidget(
    buildTestApp(
      home: const AgentPage(),
      controller: room,
      session: session,
      benefits: benefits ?? FakeBenefitsService(),
      agentService: service,
      chatService: chatService ?? FakeChatService(),
      mediaService: mediaService,
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> scrollToWidget(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    220,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pump();
}

Future<void> tapAgentControl(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('non-agent sees agent application card and download share card', (
    tester,
  ) async {
    final service = FakeAgentService();
    await pumpAgent(
      tester,
      service,
      benefits: FakeBenefitsService()
        ..partnerQr = 'https://example.test/agent-qr.png',
    );
    expect(find.text('代理 / 金牌代理 · 仅代理价与返点不同'), findsOneWidget);
    expect(find.text('申请成为代理 · 点击联系客服'), findsOneWidget);
    expect(find.byKey(const Key('agentPartnerButton')), findsOneWidget);
    expect(find.textContaining('您还不是代理'), findsNothing);
    expect(find.textContaining('已邀请'), findsNothing);
    expect(find.byKey(const Key('partnerWechatQrCard')), findsOneWidget);
    expect(find.byKey(const Key('partnerWechatQrImage')), findsOneWidget);
    // 非代理也可以生成/分享自己的邀请码（无返点），卡片与代理一致：下载链接+我的邀请码+复制文案。
    expect(find.byKey(const Key('agentShareCard')), findsOneWidget);
    expect(find.text('下载链接:https://qunjitang.fun/down.html'), findsOneWidget);
    expect(find.text('我的邀请码:'), findsOneWidget);
    expect(find.text('INV8X2'), findsOneWidget);
    expect(find.byKey(const Key('agentCopyShareTextButton')), findsOneWidget);
    expect(find.byKey(const Key('agentInviteShareButton')), findsNothing);
    expect(find.byKey(const Key('agentWechatQrCard')), findsNothing);
    // 点击升级合伙人 → 直接进入用户↔平台客服聊天窗口（后台 APP 客服可回复）。
    await tester.tap(find.byKey(const Key('agentPartnerButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('chatInputField')), findsOneWidget);
    expect(find.text('我想申请成为代理'), findsOneWidget);
    expect(find.text('在线客服'), findsOneWidget);
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets(
    'gold agent sees balance, invite code, customers and can recharge',
    (tester) async {
      final service = FakeAgentService(
        me: const AgentMe(
          isAgent: true,
          level: 3,
          levelName: '金牌代理',
          isGold: true,
          profileComplete: true,
          shopComplete: true,
          dockCode: 'DOCK123',
          balanceCents: 5000,
          inviteCode: 'ABC234',
          boundUsersCount: 1,
          totalRebateCents: 600,
        ),
        plans: const [
          AgentPlan(
            id: 1,
            name: '月卡',
            days: 30,
            priceCents: 3000,
            agentPriceCents: 2400,
          ),
        ],
        customers: const [
          AgentCustomer(
            userId: 7,
            nickname: '客户A',
            phone: '13800001111',
            createdAt: '2026-12-20 10:00:00',
            lastMessage: '怎么开通？',
            unreadAgent: 2,
          ),
        ],
        wallet: const [
          WalletTransaction(
            id: 1,
            deltaCents: 600,
            balanceAfterCents: 5000,
            kind: 'admin_grant_rebate',
            note: '后台开通 月卡 返点',
            createdAt: '2026-12-18 10:00:00',
          ),
        ],
      );
      await pumpAgent(tester, service);
      expect(find.byKey(const Key('agentLevelLabel')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('agentLevelLabel'))).data,
        '金牌代理',
      );
      expect(find.byKey(const Key('agentLevelBadge_gold')), findsOneWidget);
      expect(find.text('绑定客户 1 人'), findsOneWidget);
      expect(find.byKey(const Key('agentShareCard')), findsOneWidget);
      expect(find.text('下载链接:https://qunjitang.fun/down.html'), findsOneWidget);
      expect(find.byKey(const Key('agentCopyShareTextButton')), findsOneWidget);
      expect(find.text('¥50'), findsOneWidget);
      expect(find.text('ABC234'), findsOneWidget);
      expect(find.byKey(const Key('agentWechatQrCard')), findsOneWidget);

      // 余额明细
      await tester.tap(find.byKey(const Key('agentWalletButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('余额明细'), findsWidgets);
      expect(find.text('后台开通 月卡 返点'), findsOneWidget);
      await tester.tap(find.byKey(const Key('agentWalletCloseButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // 金牌代理保留给客户开通会员：选择套餐 → 确认 → 扣余额
      await scrollToWidget(
        tester,
        find.byKey(const Key('agentCustomerRecharge_7')),
      );
      expect(find.text('客户A'), findsOneWidget);
      expect(find.text('注册时间：2026-12-20'), findsOneWidget);
      expect(find.textContaining('怎么开通'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      await tester.tap(find.byKey(const Key('agentCustomerRecharge_7')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('给 客户A 开通会员'), findsOneWidget);
      expect(find.textContaining('代理价 ¥24'), findsOneWidget);
      await tester.tap(find.byKey(const Key('agentRechargePlan_1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('确认开通'), findsWidgets);
      await tester.tap(find.byKey(const Key('agentRechargeConfirmButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(service.recharges, [
        {'userId': 7, 'planId': 1},
      ]);
      await scrollToWidget(tester, find.textContaining('SVIP到期：2027-01-30'));
      expect(find.textContaining('SVIP到期：2027-01-30'), findsOneWidget);
      // 回到顶部确认余额已刷新为扣款后的 ¥26。
      for (var i = 0; i < 30; i++) {
        if (find.byKey(const Key('agentBalanceText')).evaluate().isNotEmpty) {
          break;
        }
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 600));
        await tester.pump();
      }
      expect(find.text('¥26'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets(
    'agent share card copies share text and gold/bronze badges differ',
    (tester) async {
      final clipboardCalls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') clipboardCalls.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      final service = FakeAgentService(
        me: const AgentMe(
          isAgent: true,
          level: 3,
          levelName: '金牌代理',
          isGold: true,
          profileComplete: true,
          dockCode: 'DOCK123',
          balanceCents: 5000,
          inviteCode: 'ABC234',
          boundUsersCount: 5,
        ),
      );
      await pumpAgent(tester, service);
      expect(find.byKey(const Key('agentLevelBadge_gold')), findsOneWidget);
      expect(find.text('绑定客户 5 人'), findsOneWidget);
      expect(find.text('下载链接:https://qunjitang.fun/down.html'), findsOneWidget);
      await tester.tap(find.byKey(const Key('agentCopyShareTextButton')));
      await tester.pump();
      expect(clipboardCalls.length, 1);
      expect(
        (clipboardCalls.single.arguments as Map)['text'],
        '【极光之恋】注册请填写邀请码：ABC234，下载：https://qunjitang.fun/down.html',
      );
      expect(find.text('文案已复制'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));

      final bronze = FakeAgentService(
        me: const AgentMe(
          isAgent: true,
          level: 1,
          levelName: '代理',
          profileComplete: true,
          balanceCents: 5000,
          inviteCode: 'ABC234',
        ),
      );
      await pumpAgent(tester, bronze);
      expect(find.byKey(const Key('agentLevelBadge_bronze')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets('agent can view and update shop link', (tester) async {
    final service = FakeAgentService(
      me: const AgentMe(
        isAgent: true,
        level: 1,
        levelName: '代理',
        profileComplete: true,
        shopComplete: true,
        balanceCents: 0,
        inviteCode: 'ABC234',
        shopUrl: 'https://xingcenkj.com/shop/a',
      ),
    );
    await pumpAgent(tester, service);
    await scrollToWidget(tester, find.byKey(const Key('agentShopUrlButton')));
    expect(find.text('我的商铺链接'), findsOneWidget);
    expect(find.textContaining('输入总代对接码对接后'), findsOneWidget);
    expect(find.text('https://xingcenkj.com/shop/a'), findsOneWidget);
    await tester.tap(find.byKey(const Key('agentShopUrlButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    // 商铺链接弹窗同样要套浅色主题，否则输入框黑底黑字。
    expect(
      Theme.of(tester.element(find.byKey(const Key('agentShopUrlField'))))
          .brightness,
      Brightness.light,
    );
    await tester.enterText(
      find.byKey(const Key('agentShopUrlField')),
      'https://xingcenkj.com/shop/b',
    );
    await tester.tap(find.byKey(const Key('agentShopUrlSaveButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(service.shopUrlUpdates, ['https://xingcenkj.com/shop/b']);
    expect(find.text('https://xingcenkj.com/shop/b'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('agent can view and update shop product links', (tester) async {
    final service = FakeAgentService(
      me: const AgentMe(
        isAgent: true,
        level: 1,
        levelName: '代理',
        profileComplete: true,
        balanceCents: 0,
        inviteCode: 'ABC234',
      ),
      shopLinks: const [
        AgentShopLink(
          planId: 1,
          name: '天卡',
          days: 1,
          priceCents: 2000,
          platformUrl: 'https://xingcenkj.com/item/tttwfj',
          effectiveUrl: 'https://xingcenkj.com/item/tttwfj',
          check: AgentShopLinkCheck(
            available: true,
            stock: 20,
            priceCents: 2000,
            priceMatches: true,
            error: '',
            checkedAt: '2026-12-19 23:00:00',
          ),
        ),
      ],
    );
    await pumpAgent(tester, service);
    await scrollToWidget(
      tester,
      find.byKey(const Key('agentShopProductsButton')),
    );
    expect(find.text('商品链接'), findsOneWidget);
    expect(find.text('天卡（1天）'), findsOneWidget);
    // 没有自己填写商品链接时：列表显示「未设置链接/未设置」，不能用平台默认链接的状态冒充已设置。
    expect(find.text('未设置链接'), findsOneWidget);
    expect(find.text('有库存 20 张 · 价格一致'), findsNothing);
    await tester.tap(find.byKey(const Key('agentShopProductsButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    // 平台默认链接只作为 hint，不应被当成自定义链接写回。
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('agentShopProductField_1')))
          .controller!
          .text,
      '',
    );
    // hint 不再显示平台默认链接（否则代理会以为已经填好了）。
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('agentShopProductField_1')))
          .decoration
          ?.hintText,
      'https://xingcenkj.com/item/...',
    );
    // 弹窗里必须用代理页浅色主题，否则输入框是深色底 + 深色字（黑底黑字看不见）。
    expect(
      Theme.of(tester.element(find.byKey(const Key('agentShopProductField_1'))))
          .brightness,
      Brightness.light,
    );
    await tester.enterText(
      find.byKey(const Key('agentShopProductField_1')),
      'https://xingcenkj.com/item/agentday1',
    );
    await tester.tap(find.byKey(const Key('agentShopProductsSaveButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(service.shopProductUpdates, [
      {1: 'https://xingcenkj.com/item/agentday1'},
    ]);
    expect(find.text('https://xingcenkj.com/item/agentday1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 320));
  });

  testWidgets(
    'agent sees single level label, stats card, dock echo and no withdraw entry',
    (tester) async {
      final service = FakeAgentService(
        me: const AgentMe(
          isAgent: true,
          level: 1,
          levelName: '代理',
          profileComplete: true,
          balanceCents: 5000,
          inviteCode: 'ABC234',
          boundUsersCount: 2,
          totalRebateCents: 600,
        ),
        stats: const AgentStats(
          rangeDays: 30,
          customersCount: 2,
          allTimeSalesCount: 2,
          allTimeSalesCents: 3000,
          allTimeRebateCents: 600,
          rangeSalesCount: 2,
          rangeSalesCents: 3000,
          rangeRebateCents: 600,
          daily: [
            AgentDailyStat(
              date: '2026-12-18',
              salesCount: 2,
              salesCents: 3000,
              rebateCents: 600,
            ),
          ],
        ),
      );
      await pumpAgent(tester, service);

      // 「邀请二维码/分享」按钮已按要求移除。
      expect(find.byKey(const Key('agentInviteShareButton')), findsNothing);

      // 业绩报表已内嵌到商铺卡片下方的卡片中，不再弹窗、不显示“业绩报表”标题。
      await scrollToWidget(tester, find.byKey(const Key('agentStatsRange_7')));
      expect(find.byKey(const Key('agentStatsCard')), findsOneWidget);
      expect(find.byKey(const Key('agentStatsButton')), findsNothing);
      expect(find.text('我的业绩报表'), findsNothing);
      expect(find.text('业绩报表'), findsNothing);
      expect(find.text('近30天开单数'), findsOneWidget);
      expect(find.text('¥30'), findsWidgets);
      expect(find.text('¥6'), findsWidgets);
      await tester.tap(find.byKey(const Key('agentStatsRange_7')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('近7天开单数'), findsOneWidget);

      // 余额提示行已移除，也不提供提现入口。
      expect(find.byKey(const Key('agentWithdrawButton')), findsNothing);
      expect(find.byKey(const Key('agentBalanceNoWithdrawNote')), findsNothing);
      expect(find.text('代理余额可用于给客户开通会员，不支持提现'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets(
    'recharge retry after network failure reuses the same requestId',
    (tester) async {
      final service = FakeAgentService(
        me: const AgentMe(
          isAgent: true,
          level: 3,
          levelName: '金牌代理',
          isGold: true,
          profileComplete: true,
          balanceCents: 5000,
          inviteCode: 'ABC234',
          boundUsersCount: 1,
        ),
        plans: const [
          AgentPlan(
            id: 1,
            name: '月卡',
            days: 30,
            priceCents: 3000,
            agentPriceCents: 2400,
          ),
        ],
        customers: const [
          AgentCustomer(userId: 7, nickname: '客户A', phone: '13800001111'),
        ],
      )..failRechargeCount = 1;
      await pumpAgent(tester, service);
      await scrollToWidget(
        tester,
        find.byKey(const Key('agentCustomerRecharge_7')),
      );
      await tester.tap(find.byKey(const Key('agentCustomerRecharge_7')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.byKey(const Key('agentRechargePlan_1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.byKey(const Key('agentRechargeConfirmButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(service.rechargeRequestIds.length, 1);
      expect(service.recharges, isEmpty);
      expect(find.text('给 客户A 开通会员'), findsOneWidget);

      await tester.tap(find.byKey(const Key('agentRechargePlan_1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.byKey(const Key('agentRechargeConfirmButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(service.rechargeRequestIds.length, 2);
      expect(service.rechargeRequestIds[1], service.rechargeRequestIds[0]);
      expect(service.rechargeRequestIds[0], isNotNull);
      expect(service.recharges.length, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets(
    'ordinary agent hides balance recharge and shows QR/parent dock code',
    (tester) async {
      final service = FakeAgentService(
        me: const AgentMe(
          isAgent: true,
          level: 1,
          levelName: '代理',
          profileComplete: true,
          balanceCents: 5000,
          inviteCode: 'ABC234',
          parentAgentId: 9,
          parentNickname: '金牌甲',
          parentDockCode: 'DOCK999',
        ),
        customers: const [
          AgentCustomer(userId: 7, nickname: '客户A', phone: '13800001111'),
        ],
      );
      await pumpAgent(tester, service);
      expect(find.byKey(const Key('agentWechatQrCard')), findsOneWidget);
      expect(find.byKey(const Key('agentSalePricesCard')), findsOneWidget);
      expect(find.byKey(const Key('agentOpenCardCard')), findsNothing);
      expect(find.byKey(const Key('agentCardPoolCard')), findsNothing);
      expect(find.byKey(const Key('agentDockCodeCard')), findsNothing);
      await scrollToWidget(
        tester,
        find.byKey(const Key('agentParentDockCodeCard')),
      );
      expect(find.text('DOCK999'), findsOneWidget);
      expect(find.byKey(const Key('agentCustomerRecharge_7')), findsNothing);
      await scrollToWidget(
        tester,
        find.byKey(const Key('agentCustomerChat_7')),
      );
      expect(find.byKey(const Key('agentCustomerChat_7')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets('gold agent opens cards with balance and sees card pool', (
    tester,
  ) async {
    final service = FakeAgentService(
      me: const AgentMe(
        isAgent: true,
        level: 3,
        levelName: '金牌代理',
        isGold: true,
        profileComplete: true,
        dockCode: 'DOCK123',
        balanceCents: 10000,
        inviteCode: 'ABC234',
      ),
      plans: const [
        AgentPlan(
          id: 1,
          name: '月卡',
          days: 30,
          priceCents: 3000,
          agentPriceCents: 2400,
        ),
      ],
    );
    await pumpAgent(tester, service);
    await scrollToWidget(tester, find.byKey(const Key('agentOpenCardButton')));
    expect(find.byKey(const Key('agentOpenCardCard')), findsOneWidget);
    expect(find.byKey(const Key('agentCardPoolCard')), findsOneWidget);
    expect(find.byKey(const Key('agentDockCodeCard')), findsOneWidget);
    await tester.tap(find.byKey(const Key('agentOpenCardButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(service.cardPurchases.length, 1);
    expect(service.cardPurchases.single['planId'], 1);
    expect(service.cardPurchases.single['quantity'], 1);
    expect(find.byKey(const Key('agentOpenCardResultDialog')), findsOneWidget);
    expect(find.byKey(const Key('agentOpenCardCodesText')), findsOneWidget);
    await tester.tap(find.byKey(const Key('agentOpenCardResultCloseButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await scrollToWidget(tester, find.byKey(const Key('agentCardPoolStats')));
    expect(find.text('共 1 · 未售 1 · 已售 0'), findsOneWidget);
    expect(find.textContaining('JG-TEST'), findsWidgets);
    await scrollToWidget(tester, find.byKey(const Key('agentSubAgentsCard')));
    expect(find.byKey(const Key('agentSubAgentsCard')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('sale prices card edits price and enforces platform floor', (
    tester,
  ) async {
    final service = FakeAgentService(
      me: const AgentMe(
        isAgent: true,
        level: 1,
        levelName: '代理',
        profileComplete: true,
        balanceCents: 0,
        inviteCode: 'ABC234',
      ),
      salePrices: const [
        AgentSalePrice(
          planId: 1,
          name: '月卡',
          days: 30,
          platformPriceCents: 3000,
          salePriceCents: 0,
          effectivePriceCents: 3000,
        ),
      ],
    );
    await pumpAgent(tester, service);
    await scrollToWidget(
      tester,
      find.byKey(const Key('agentSalePricesEditButton')),
    );
    expect(find.text('平台默认价 ¥30'), findsOneWidget);
    await tester.tap(find.byKey(const Key('agentSalePricesEditButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.enterText(
      find.byKey(const Key('agentSalePriceField_1')),
      '20',
    );
    await tester.tap(find.byKey(const Key('agentSalePricesSaveButton')));
    await tester.pump();
    expect(find.text('月卡售价不能低于平台默认价 ¥30'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('agentSalePriceField_1')),
      '35',
    );
    await tester.tap(find.byKey(const Key('agentSalePricesSaveButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(service.salePriceUpdates, [
      {1: 3500},
    ]);
    expect(find.byKey(const Key('agentSalePriceValue_1')), findsOneWidget);
    expect(find.text('自设价 ¥35'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('incomplete profile shows completion popup only as a reminder', (
    tester,
  ) async {
    final service = FakeAgentService(
      me: const AgentMe(
        isAgent: true,
        level: 3,
        levelName: '金牌代理',
        isGold: true,
        profileComplete: false,
        shopComplete: false,
        missingItems: ['dockCode', 'shopUrl', 'productLinks'],
        balanceCents: 0,
        inviteCode: 'ABC234',
      ),
    );
    await pumpAgent(tester, service);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('agentCompleteProfileDialog')), findsOneWidget);
    expect(find.textContaining('总代对接码'), findsWidgets);
    await tester.tap(find.byKey(const Key('agentCompleteProfileLaterButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('agentCompleteProfileDialog')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('agent uploads WeChat QR image and shows it in card', (
    tester,
  ) async {
    final chat = FakeChatService();
    final media = FakeMediaService(
      nextImagePath: '/tmp/qr.png',
      bytes: Uint8List.fromList([1, 2, 3, 4]),
    );
    final service = FakeAgentService(
      me: const AgentMe(
        isAgent: true,
        level: 1,
        levelName: '代理',
        profileComplete: true,
        balanceCents: 0,
        inviteCode: 'ABC234',
      ),
    );
    await pumpAgent(tester, service, chatService: chat, mediaService: media);
    expect(find.byKey(const Key('agentWechatQrPlaceholder')), findsOneWidget);
    await tester.tap(find.byKey(const Key('agentWechatQrUploadButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(chat.uploadedImages.length, 1);
    expect(service.contactQrUpdates, [chat.uploadImageUrl]);
    expect(find.byKey(const Key('agentWechatQrImage')), findsOneWidget);
    expect(find.text('微信码已上传'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('gold agent dock code saves and echoes 你的对接码', (tester) async {
    final service = FakeAgentService(
      me: const AgentMe(
        isAgent: true,
        level: 3,
        levelName: '金牌代理',
        isGold: true,
        profileComplete: true,
        dockCode: '',
        inviteCode: 'ABC234',
      ),
      plans: const [
        AgentPlan(
          id: 1,
          name: '天卡',
          days: 1,
          priceCents: 2000,
          agentPriceCents: 700,
        ),
        AgentPlan(
          id: 2,
          name: '周卡',
          days: 7,
          priceCents: 4000,
          agentPriceCents: 1600,
        ),
        AgentPlan(
          id: 3,
          name: '月卡',
          days: 30,
          priceCents: 8000,
          agentPriceCents: 3200,
        ),
        AgentPlan(
          id: 4,
          name: '季卡',
          days: 90,
          priceCents: 16000,
          agentPriceCents: 7200,
        ),
        AgentPlan(
          id: 5,
          name: '年卡',
          days: 365,
          priceCents: 32000,
          agentPriceCents: 14400,
        ),
      ],
    );
    await pumpAgent(tester, service);
    // 代理页覆盖为白底黑字主题（输入框、胶囊、提示条均不再是黑底白字）。
    final cardContext = tester.element(
      find.byKey(const Key('agentOpenCardCard')),
    );
    final theme = Theme.of(cardContext);
    expect(theme.brightness, Brightness.light);
    expect(theme.inputDecorationTheme.fillColor, const Color(0xFFF6F6FA));
    expect(theme.snackBarTheme.backgroundColor, Colors.white);
    // 开卡套餐按钮并排成一排。
    final row = find.byKey(const Key('agentOpenCardPlansRow'));
    expect(row, findsOneWidget);
    final tops = <double>[];
    for (var id = 1; id <= 5; id++) {
      final f = find.byKey(Key('agentOpenPlan_$id'));
      expect(f, findsOneWidget);
      tops.add(tester.getTopLeft(f).dy);
    }
    for (final top in tops) {
      expect((top - tops.first).abs(), lessThan(1.5));
    }
    await scrollToWidget(tester, find.byKey(const Key('agentDockCodeCard')));
    expect(find.byKey(const Key('agentDockCodeSavedView')), findsNothing);
    await tester.enterText(
      find.byKey(const Key('agentDockCodeField')),
      'STAR_888',
    );
    await tapAgentControl(
      tester,
      find.byKey(const Key('agentDockCodeSaveButton')),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(service.dockCodeUpdates, ['STAR_888']);
    expect(find.byKey(const Key('agentDockCodeSavedView')), findsOneWidget);
    expect(find.text('你的对接码：'), findsOneWidget);
    expect(find.text('STAR_888'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('card pool filters by status and card type subcategory', (
    tester,
  ) async {
    final service = FakeAgentService(
      me: const AgentMe(
        isAgent: true,
        level: 3,
        levelName: '金牌代理',
        isGold: true,
        profileComplete: true,
        inviteCode: 'ABC234',
      ),
      cardPool: const AgentCardPool(
        stats: AgentCardStats(total: 3, unused: 2, used: 1),
        items: [
          AgentCardItem(
            code: 'JG-DAILY-UNSOLD',
            days: 1,
            cardTypeLabel: '天卡',
            batchNo: 'B1',
            note: '',
            used: false,
          ),
          AgentCardItem(
            code: 'JG-MONTHLY-UNSOLD',
            days: 30,
            cardTypeLabel: '月卡',
            batchNo: 'B1',
            note: '',
            used: false,
          ),
          AgentCardItem(
            code: 'JG-DAILY-USED',
            days: 1,
            cardTypeLabel: '天卡',
            batchNo: 'B1',
            note: '',
            used: true,
          ),
        ],
      ),
    );
    await pumpAgent(tester, service);
    await scrollToWidget(
      tester,
      find.byKey(const Key('agentCardTypeFilterRow')),
    );
    expect(find.byKey(const Key('agentCardTypeFilter_DAILY')), findsOneWidget);
    expect(find.byKey(const Key('agentCardTypeFilter_WEEKLY')), findsOneWidget);
    expect(
      find.byKey(const Key('agentCardTypeFilter_MONTHLY')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('agentCardTypeFilter_QUARTERLY')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('agentCardTypeFilter_YEARLY')), findsOneWidget);
    // 点击未售 → 只显示未售卡密
    await tapAgentControl(
      tester,
      find.byKey(const Key('agentCardFilter_unused')),
    );
    expect(find.textContaining('JG-DAILY-UNSOLD'), findsOneWidget);
    expect(find.textContaining('JG-MONTHLY-UNSOLD'), findsOneWidget);
    expect(find.textContaining('JG-DAILY-USED'), findsNothing);
    // 再点击天卡 → 只显示未售的天卡
    await tapAgentControl(
      tester,
      find.byKey(const Key('agentCardTypeFilter_DAILY')),
    );
    expect(find.textContaining('JG-DAILY-UNSOLD'), findsOneWidget);
    expect(find.textContaining('JG-MONTHLY-UNSOLD'), findsNothing);
    expect(find.textContaining('JG-DAILY-USED'), findsNothing);
    // 切到已售 + 天卡 → 只显示已售天卡
    await tapAgentControl(
      tester,
      find.byKey(const Key('agentCardFilter_used')),
    );
    expect(find.textContaining('JG-DAILY-USED'), findsOneWidget);
    expect(find.textContaining('JG-DAILY-UNSOLD'), findsNothing);
    // 已售 + 周卡 → 暂无已售周卡
    await tapAgentControl(
      tester,
      find.byKey(const Key('agentCardTypeFilter_WEEKLY')),
    );
    expect(find.byKey(const Key('agentCardPoolEmptyText')), findsOneWidget);
    expect(find.text('暂无已售周卡'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });
}
