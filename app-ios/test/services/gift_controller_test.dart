import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/core/api_client.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/models/gift.dart';
import 'package:xingguangzhilian/models/room_state.dart';
import 'package:xingguangzhilian/services/gift_catalog_service.dart';
import 'package:xingguangzhilian/services/gift_controller.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/gift_fakes.dart';
import '../helpers/test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('GiftCatalogService loads bundled catalog, prices and quick rules', () async {
    SharedPreferences.setMockInitialValues({});
    final service = GiftCatalogService();
    final catalog = await service.load();
    final names = catalog.visibleCategories.map((c) => c.name).toList();
    expect(names, containsAll(['常用', '推荐', '跨年', '展馆', '发现', '背包']));
    expect(names.contains('神秘'), isFalse);

    final heart = catalog.findByName('小心心')!;
    expect(heart.price, 1);
    expect(heart.hasVideo, isFalse);
    expect(catalog.findByName('比心', preferDirectory: 'exhibition')?.price, 199);
    expect(catalog.findByKey('backpack/LL')?.hasVideo, isTrue);

    final options = catalog.quickSendOptions(heart);
    expect(options.any((o) => o.count == 1314 && o.desc == 'Dou是你'), isTrue);

    final exhibition = catalog.visibleCategories.firstWhere(
      (c) => c.id == 'exhibition',
    );
    expect(catalog.itemsForCategory(exhibition, const []).length, 31);

    // 背包只显示全站所有带音效的视频特效礼物并去重（1.1.55 最新资源补齐 3 个音效特效：乘风破浪/典藏版景泰蓝嘉年华/鹊之恋，共 146 个）。
    final backpackCategory = catalog.visibleCategories.firstWhere(
      (c) => c.id == 'backpack',
    );
    final backpackItems = catalog.itemsForCategory(backpackCategory, const []);
    final mergedBackpackNames = backpackItems.map((g) => g.name).toList();
    expect(mergedBackpackNames.length, mergedBackpackNames.toSet().length);
    expect(backpackItems.length, 146);
    expect(backpackItems.every((g) => g.hasVideo), isTrue);
    expect(
      mergedBackpackNames,
      containsAll(['丹青化龙', '鹊游仙宫', '荣耀之巅', '钻石嘉年华', 'LL']),
    );
    // 无声视频特效（如比心、小心心）不出现在背包。
    expect(mergedBackpackNames, isNot(contains('比心')));
    expect(mergedBackpackNames, isNot(contains('小心心')));

    // 原版排序：gift_orders 置顶；其余按钻石价格升序（无价格排最后）。
    final updateItems = catalog.itemsByDirectory['update']!;
    // 1.1.55「跨年」分类（horse_year / update）：10 个跨年礼物按 gift_orders 置顶。
    expect(updateItems.map((g) => g.name).toList(), [
      '你好2027',
      '一束烟花',
      '烟火星辰',
      '新年心愿',
      '花火誓约',
      '浪漫永恒',
      '欢聚跨年夜',
      '无尽光年',
      '天问苍穹',
      '陪你跨年',
    ]);
    expect(updateItems.map((g) => g.price).toList(), [
      9,
      99,
      299,
      1888,
      5200,
      8999,
      13140,
      20000,
      30000,
      5200,
    ]);
    final exhibitionItems = catalog.itemsForCategory(exhibition, const []);
    final exhibitionPrices = exhibitionItems
        .map((g) => g.price ?? 0x7fffffff)
        .toList();
    final sortedPrices = [...exhibitionPrices]..sort();
    expect(exhibitionPrices, sortedPrices);

    final priceFallback = GiftItem.fromCatalog('x', {
      'img': 'a.png',
      'diamond_count': 12,
    });
    expect(priceFallback.price, 12);
    final priceFallback2 = GiftItem.fromCatalog('x', {
      'img': 'b.png',
      'price': '34',
    });
    expect(priceFallback2.price, 34);

    // 原版搜索只在当前分类内搜索：推荐分类搜「荣耀」只出现推荐里的荣耀礼物（新增 1.1.55 的荣耀战袍）
    final recommend = catalog.visibleCategories.firstWhere(
      (c) => c.id == 'recommend',
    );
    final recommendGifts = catalog.itemsForCategory(recommend, const []);
    final rongYao = catalog.filterItems(
      recommendGifts,
      '荣耀',
      GiftSort.defaultOrder,
    );
    expect(rongYao.map((g) => g.name).toSet(), {'荣耀之巅', '荣耀战袍'});
    // 背包分类里搜「荣耀」才出现背包中的荣耀礼物
    final backpack = catalog.visibleCategories.firstWhere(
      (c) => c.id == 'backpack',
    );
    final bagRongYao = catalog.filterItems(
      catalog.itemsForCategory(backpack, const []),
      '荣耀',
      GiftSort.defaultOrder,
    );
    expect(bagRongYao.map((g) => g.name).toList(), contains('荣耀凤冕'));
    final sorted = catalog.search('比心', GiftSort.priceDesc);
    expect(sorted.map((g) => g.name), contains('比心'));
    expect(sorted.length, greaterThan(1));
    for (var i = 1; i < sorted.length; i++) {
      expect(sorted[i].price ?? 0, lessThanOrEqualTo(sorted[i - 1].price ?? 0));
    }
    expect(catalog.search('', GiftSort.defaultOrder), isEmpty);
    expect(catalog.search('不存在的礼物名字', GiftSort.defaultOrder), isEmpty);
  });

  test(
    'sendGift deducts balance, starts combo and resolves effect video',
    () async {
      SharedPreferences.setMockInitialValues({});
      final session = await loggedInSession(diamonds: 1000);
      final benefits = FakeBenefitsService(balance: 1000);
      final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
      addTearDown(room.dispose);
      final initialVotes = room.state.ranks.entries[0].votes;
      final gc = GiftController(
        session: session,
        benefits: benefits,
        catalogService: GiftCatalogService(),
        roomController: room,
      );
      addTearDown(gc.dispose);
      await gc.init();
      final gift = gc.catalog!.findByKey('exhibition/比心')!;

      final receipt = await gc.sendGift(gift, count: 2);
      expect(receipt.amount, 398);
      expect(receipt.afterBalance, 602);
      expect(session.user!.diamonds, 602);
      expect(room.state.ranks.entries[0].votes, initialVotes + 398);
      expect(benefits.consumeCalls.single['gift_name'], '比心');
      expect(benefits.consumeCalls.single['unit_price'], 199);
      expect(benefits.consumeCalls.single['count'], 2);
      expect(
        (benefits.consumeCalls.single['request_id'] as String).length,
        greaterThan(8),
      );
      expect(gc.combo?.comboCount, 1);
      expect(gc.combo?.gift.key, 'exhibition/比心');
      expect(gc.sentRecords.length, 1);
      expect(gc.sentRecords.first.giftName, '比心');
      expect(gc.sentRecords.first.count, 2);
      expect(gc.sentRecords.first.amount, 398);
      expect(gc.isCollected(gift), isTrue);
      expect(gc.collectedCount, 1);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(gc.effect?.giftName, '比心');
      expect(gc.effect?.comboCount, 1);
      expect(gc.effect?.videoUrl, contains('gift_videos/exhibition'));
      expect(gc.effect?.videoUrl, contains('比心.mp4'));

      await gc.sendCombo();
      expect(gc.combo?.comboCount, 2);
      expect(gc.sentRecords.length, 2);
      expect(gc.sentRecords.first.count, 1);
      expect(benefits.consumeCalls.length, 2);
      expect(session.user!.diamonds, 403);
      expect(room.state.ranks.entries[0].votes, initialVotes + 398 + 199);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      // 原版串行特效队列：第一个特效播放中，第二个特效排在队列后面。
      expect(gc.effect?.comboCount, 1);
      final firstEffectId = gc.effect!.id;
      gc.dismissEffect(firstEffectId);
      expect(gc.effect?.comboCount, 2);

      gc.cancelCombo();
      expect(gc.combo, isNull);
      gc.dismissEffect(gc.effect!.id);
      expect(gc.effect, isNull);
    },
  );

  test('combo is global across gifts with a 3 second window', () async {
    SharedPreferences.setMockInitialValues({});
    final session = await loggedInSession(diamonds: 1000);
    final benefits = FakeBenefitsService(balance: 1000);
    final gc = GiftController(
      session: session,
      benefits: benefits,
      catalogService: GiftCatalogService(),
    );
    addTearDown(gc.dispose);
    await gc.init();
    expect(GiftComboState.window, const Duration(seconds: 3));
    final rose = gc.catalog!.findByKey('tuijian/玫瑰')!;
    final beer = gc.catalog!.findByKey('tuijian/大啤酒')!;
    await gc.sendGift(rose);
    expect(gc.combo?.comboCount, 1);
    await gc.sendCombo();
    expect(gc.combo?.comboCount, 2);
    final beforeSwitch = DateTime.now();
    await gc.sendGift(beer);
    final combo = gc.combo!;
    expect(combo.gift.key, beer.key);
    // 切换礼物后全局连击计数继续累加，不重置为 1。
    expect(combo.comboCount, 3);
    expect(gc.banners.single.giftName, '大啤酒');
    expect(gc.banners.single.count, 3);
    expect(
      combo.deadline.difference(beforeSwitch).inMilliseconds,
      greaterThanOrEqualTo(2900),
    );
    expect(
      combo.deadline.difference(beforeSwitch).inMilliseconds,
      lessThanOrEqualTo(3100),
    );
    gc.cancelCombo();
    gc.clearBanners();
  });

  test('insufficient diamonds throws and leaves balance untouched', () async {
    SharedPreferences.setMockInitialValues({});
    final session = await loggedInSession(diamonds: 150);
    final benefits = FakeBenefitsService(balance: 100);
    final gc = GiftController(
      session: session,
      benefits: benefits,
      catalogService: GiftCatalogService(),
    );
    addTearDown(gc.dispose);
    await gc.init();
    final gift = gc.catalog!.findByKey('exhibition/比心')!;
    await expectLater(
      gc.sendGift(gift),
      throwsA(
        isA<ApiException>().having(
          (e) => e.code,
          'code',
          'INSUFFICIENT_DIAMONDS',
        ),
      ),
    );
    expect(gc.combo, isNull);
    expect(benefits.consumeCalls, isEmpty);
    // Session balance only changes on a confirmed receipt.
    expect(session.user!.diamonds, 150);
  });

  test(
    'clearEffects drops playing and queued effects and ignores stale fetches',
    () async {
      SharedPreferences.setMockInitialValues({});
      final session = await loggedInSession(diamonds: 5000);
      final benefits = _DelayedVideoBenefits(balance: 5000);
      final gc = GiftController(
        session: session,
        benefits: benefits,
        catalogService: GiftCatalogService(),
      );
      addTearDown(gc.dispose);
      await gc.init();
      final gift = gc.catalog!.findByKey('exhibition/比心')!;

      // 两次送礼的取视频请求都还在途时离开直播间。
      await gc.sendGift(gift);
      await gc.sendGift(gift);
      // 同一礼物的视频解析请求会去重合并为一个在途请求。
      expect(benefits.pending.length, 1);
      gc.clearEffects();
      for (final completer in benefits.pending) {
        completer.complete('https://example.test/media/gift_videos/x.mp4');
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(gc.effect, isNull);

      // 离开直播间后，在途送礼请求返回也不再启动特效。
      await gc.clearEffectCache();
      await gc.sendGift(gift);
      expect(benefits.pending.length, 2);
      gc.setRoomActive(false);
      benefits.pending.last.complete(
        'https://example.test/media/gift_videos/x.mp4',
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(gc.effect, isNull);
      // 重新进入直播间后可正常播放（取到的视频地址仍可复用）。
      gc.setRoomActive(true);
      await gc.sendGift(gift);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(gc.effect, isNotNull);
      gc.clearEffects();

      // 正在播放 + 队列中的特效同时被清空，dismiss 不会让旧队列复活。
      final immediate = FakeBenefitsService(balance: 5000);
      final gc2 = GiftController(
        session: session,
        benefits: immediate,
        catalogService: GiftCatalogService(),
      );
      addTearDown(gc2.dispose);
      await gc2.init();
      final gift2 = gc2.catalog!.findByKey('exhibition/比心')!;
      await gc2.sendGift(gift2);
      await gc2.sendGift(gift2);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(gc2.effect, isNotNull);
      final playingId = gc2.effect!.id;
      gc2.clearEffects();
      expect(gc2.effect, isNull);
      gc2.dismissEffect(playingId);
      expect(gc2.effect, isNull);
    },
  );

  test(
    'switching to another effect gift drops old queue and restarts combo at 1',
    () async {
      SharedPreferences.setMockInitialValues({});
      final session = await loggedInSession(diamonds: 100000);
      final benefits = FakeBenefitsService(balance: 100000);
      final gc = GiftController(
        session: session,
        benefits: benefits,
        catalogService: GiftCatalogService(),
      );
      addTearDown(gc.dispose);
      await gc.init();
      final first = gc.catalog!.findByKey('exhibition/比心')!;
      final second = gc.catalog!.findByKey('tuijian/一束花开')!;
      expect(first.hasVideo, isTrue);
      expect(second.hasVideo, isTrue);

      // 第一个有特效礼物连击 3 次：当前播第 1 次，队列里还有 2 次。
      await gc.sendGift(first);
      await gc.sendCombo();
      await gc.sendCombo();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(gc.combo?.gift.key, first.key);
      expect(gc.combo?.comboCount, 3);
      expect(gc.effect?.giftName, first.name);
      expect(gc.banners.single.count, 3);
      final firstEffectId = gc.effect!.id;

      // 还没播完就送另一个有特效礼物：旧连击与旧特效队列全部作废，
      // 新礼物立即播放，次数从 1 开始，横幅也重置为 x1。
      await gc.sendGift(second);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(gc.combo?.gift.key, second.key);
      expect(gc.combo?.comboCount, 1);
      expect(gc.banners.single.giftName, second.name);
      expect(gc.banners.single.count, 1);
      expect(gc.effect?.giftName, second.name);
      expect(gc.effect!.id, greaterThan(firstEffectId));

      // 播放完当前新特效后，不应再冒出旧礼物排队的特效。
      gc.dismissEffect(gc.effect!.id);
      expect(gc.effect, isNull);

      // 同一有特效礼物继续连击时仍累加计数并排队。
      await gc.sendGift(second);
      await gc.sendCombo();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(gc.combo?.comboCount, 3);
      gc.clearEffects();
      gc.cancelCombo();
    },
  );

  test(
    'gift without video creates no full-screen effect but shows combo banner',
    () async {
      SharedPreferences.setMockInitialValues({});
      final session = await loggedInSession(diamonds: 500);
      final benefits = FakeBenefitsService(balance: 500)..failVideo = true;
      final gc = GiftController(
        session: session,
        benefits: benefits,
        catalogService: GiftCatalogService(),
      );
      addTearDown(gc.dispose);
      await gc.init();
      final gift = gc.catalog!.findByKey('tuijian/玫瑰')!;
      await gc.sendGift(gift);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      // 原版：无视频礼物（如玫瑰/小心心）不创建全屏特效。
      expect(gc.effect, isNull);
      expect(gc.banners.single.giftName, '玫瑰');
      expect(gc.banners.single.count, 1);
      expect(gc.banners.single.backgroundTier, 1);
      gc.clearBanners();
    },
  );

  test('common gifts and exhibition progress persist to preferences', () async {
    SharedPreferences.setMockInitialValues({});
    final session = await loggedInSession(diamonds: 1000000);
    final benefits = FakeBenefitsService(balance: 1000000);
    final gc = GiftController(
      session: session,
      benefits: benefits,
      catalogService: GiftCatalogService(),
    );
    addTearDown(gc.dispose);
    await gc.init();

    final rose = gc.catalog!.findByKey('tuijian/玫瑰')!;
    await gc.toggleCommon(rose);
    expect(gc.isCommon(rose), isTrue);
    expect(gc.commonKeys, ['tuijian/玫瑰']);
    final commonCategory = gc.catalog!.visibleCategories.firstWhere(
      (c) => c.id == 'common',
    );
    expect(
      gc.catalog!.itemsForCategory(commonCategory, gc.commonKeys).single.name,
      '玫瑰',
    );

    final floorItems = gc.floorItems(0);
    expect(floorItems.length, 4);
    final floorCost = gc.floorCost(0);
    expect(
      floorCost,
      floorItems.fold<int>(0, (sum, g) => sum + (g.price ?? 0)),
    );
    final spent = await gc.lightExhibit(floorIndex: 0);
    expect(spent, floorCost);
    expect(floorItems.every(gc.isExhibitLit), isTrue);
    expect(gc.exhibitLitTotal, floorItems.length);
    expect(gc.lowestIncompleteFloor, 1);

    final reloaded = GiftController(
      session: session,
      benefits: benefits,
      catalogService: GiftCatalogService(),
    );
    addTearDown(reloaded.dispose);
    await reloaded.init();
    expect(reloaded.isCommon(rose), isTrue);
    expect(reloaded.exhibitLitTotal, floorItems.length);

    // Removing from common updates persisted keys.
    await reloaded.toggleCommon(rose);
    expect(reloaded.isCommon(rose), isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(GiftController.commonPrefsKey), isEmpty);
    expect(gc.exhibitLitTotal, floorItems.length);
  });

  test('lightExhibitGift lights a single gift and ignores lit ones', () async {
    SharedPreferences.setMockInitialValues({});
    final session = await loggedInSession(diamonds: 1000000);
    final benefits = FakeBenefitsService(balance: 1000000);
    final gc = GiftController(
      session: session,
      benefits: benefits,
      catalogService: GiftCatalogService(),
    );
    addTearDown(gc.dispose);
    await gc.init();
    final gift = gc.exhibitionItems.first;
    final spent = await gc.lightExhibitGift(gift);
    expect(spent, gift.price);
    expect(gc.isExhibitLit(gift), isTrue);
    expect(gc.exhibitLitTotal, 1);
    expect(benefits.consumeCalls.single['gift_name'], gift.name);
    expect(benefits.consumeCalls.single['count'], 1);

    // Already lit gifts are a no-op.
    expect(await gc.lightExhibitGift(gift), 0);
    expect(benefits.consumeCalls.length, 1);
  });

  test(
    'optimistic effect survives confirmation with startEffect false',
    () async {
      SharedPreferences.setMockInitialValues({});
      final session = await loggedInSession(diamonds: 1000);
      final benefits = FakeBenefitsService(balance: 1000);
      final gc = GiftController(
        session: session,
        benefits: benefits,
        catalogService: GiftCatalogService(),
      );
      addTearDown(gc.dispose);
      await gc.init();
      final gift = gc.catalog!.findByKey('exhibition/比心')!;
      final optimistic = gc.startOptimisticEffect(gift, comboCount: 1);
      final effectId = await optimistic;
      expect(effectId, isNotNull);
      expect(gc.effect?.id, effectId);
      await gc.sendGift(gift, count: 1, startEffect: false);
      expect(gc.effect?.id, effectId);
      expect(gc.effect?.giftName, gift.name);
      // 撤销只影响对应 id。
      gc.cancelEffectById(effectId!);
      expect(gc.effect, isNull);
    },
  );

  test(
    'sendGift retries the same request_id on network error and confirms combo',
    () async {
      SharedPreferences.setMockInitialValues({});
      final session = await loggedInSession(diamonds: 1000);
      final benefits = _FlakyConsumeBenefits(balance: 1000, failAttempts: 1);
      final gc = GiftController(
        session: session,
        benefits: benefits,
        catalogService: GiftCatalogService(),
      );
      addTearDown(gc.dispose);
      await gc.init();
      final gift = gc.catalog!.findByKey('exhibition/比心')!;

      final receipt = await gc.sendGift(gift);
      expect(receipt.amount, 199);
      expect(benefits.attempts.length, 2);
      // 重试复用同一 request_id（服务端幂等，不会重复扣钻）。
      expect(benefits.attempts.toSet().length, 1);
      expect(session.user!.diamonds, 801);
      expect(gc.combo?.gift.key, gift.key);
      expect(gc.combo?.comboCount, 1);
    },
  );

  test(
    'sending a gift raises red PK bar score with 2x bonus during first 15s',
    () async {
      SharedPreferences.setMockInitialValues({});
      final session = await loggedInSession(diamonds: 100000);
      final benefits = FakeBenefitsService(balance: 100000);
      final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
      addTearDown(room.dispose);
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      room.update(
        (s) => s.copyWith(
          pkMode: PkMode.liveDouble,
          pkStartedAtMs: nowMs,
          teamPk: const TeamPkState(leftScore: 0, rightScore: 500),
        ),
      );
      final gc = GiftController(
        session: session,
        benefits: benefits,
        catalogService: GiftCatalogService(),
        roomController: room,
      );
      addTearDown(gc.dispose);
      await gc.init();
      final gift = gc.catalog!.findByKey('exhibition/比心')!;

      await gc.sendGift(gift, count: 1);
      // 首次送礼在 15 秒加成窗口内：红色血条 + 礼物价值的 2 倍。
      expect(room.state.teamPk.leftScore, 398);
      expect(room.state.pkBonusConsumed, isTrue);

      await gc.sendCombo();
      // 加成用掉后恢复普通 1 倍；蓝色血条不受送礼影响。
      expect(room.state.teamPk.leftScore, 597);
      expect(room.state.teamPk.rightScore, 500);

      // 倒计时结束后再送礼，血条冻结不动。
      room.update(
        (s) =>
            s.copyWith(pkStartedAtMs: nowMs - room.state.pkDurationMs - 1000),
      );
      await gc.sendCombo();
      expect(room.state.teamPk.leftScore, 597);
    },
  );

  test(
    'rapid combo taps are batched and counted while sends are in flight',
    () async {
      SharedPreferences.setMockInitialValues({});
      final session = await loggedInSession(diamonds: 10000);
      final benefits = _DelayedConsumeBenefits(balance: 10000);
      final gc = GiftController(
        session: session,
        benefits: benefits,
        catalogService: GiftCatalogService(),
      );
      addTearDown(gc.dispose);
      await gc.init();
      final gift = gc.catalog!.findByKey('tuijian/玫瑰')!;
      expect(gift.hasVideo, isFalse);

      await gc.sendGift(gift);
      expect(gc.combo?.comboCount, 1);

      benefits.holdSends = true;
      // 用户快速连点 8 次：不等回执连续触发（模拟连击按钮快速点击）。
      final taps = [for (var i = 0; i < 8; i++) gc.sendCombo()];
      // 点击立刻累计次数（1 + 8 = 9），不依赖服务器回执。
      expect(gc.combo?.comboCount, 9);
      // 本地先扣钻石：服务器一个都没回执，余额已经先扣掉 8 钻。
      expect(session.user!.diamonds, 9991);
      expect(gc.isComboSending, isTrue);
      // 让出一轮微任务让这一波点击合并成一批发出。
      await Future<void>.delayed(const Duration(milliseconds: 1));
      // 同一波 8 次点击合并成 1 个在途的 consume-gift 请求。
      expect(benefits.pending.length, 1);
      expect(benefits.maxInFlight, 1);
      expect(benefits.consumeCalls.length, 1);
      benefits.pending[0].complete();
      final results = await Future.wait(taps);
      expect(results.every((r) => r), isTrue);
      expect(benefits.maxInFlight, 1);
      // 首次送礼 1 次 + 批处理连击 1 次（count=8），不是 8 个请求。
      expect(benefits.consumeCalls.length, 2);
      expect(benefits.consumeCalls.last['count'], 8);
      expect(benefits.consumeCalls.last['amount'], 8);
      expect(gc.combo?.comboCount, 9);
      expect(gc.isComboSending, isFalse);
      expect(session.user!.diamonds, 9991);
      expect(gc.banners.single.giftName, '玫瑰');
      expect(gc.banners.single.count, 9);
      gc.cancelCombo();
      gc.clearBanners();
    },
  );

  test('combo deducts diamonds locally and stops when local balance is insufficient', () async {
    SharedPreferences.setMockInitialValues({});
    final session = await loggedInSession(diamonds: 250);
    final benefits = FakeBenefitsService(balance: 250);
    final gc = GiftController(
      session: session,
      benefits: benefits,
      catalogService: GiftCatalogService(),
    );
    addTearDown(gc.dispose);
    await gc.init();
    final gift = gc.catalog!.findByKey('exhibition/比心')!;
    expect(gift.price, 199);

    await gc.sendGift(gift);
    // 250 - 199 = 51，不够再连击一次。
    expect(session.user!.diamonds, 51);
    expect(gc.combo?.comboCount, 1);

    await expectLater(
      gc.sendCombo(),
      throwsA(
        isA<ApiException>().having(
          (e) => e.code,
          'code',
          'INSUFFICIENT_DIAMONDS',
        ),
      ),
    );
    // 本地余额不足：不发请求、不扣钻石、连击直接结束。
    expect(benefits.consumeCalls.length, 1);
    expect(session.user!.diamonds, 51);
    expect(gc.combo, isNull);
    expect(gc.isComboSending, isFalse);
    gc.clearEffects();
    gc.clearBanners();
  });

  test(
    'sendGift keeps local deduction and combo when server sync fails',
    () async {
      SharedPreferences.setMockInitialValues({});
      final session = await loggedInSession(diamonds: 1000);
      final benefits = _FlakyConsumeBenefits(balance: 1000, failAttempts: 99);
      final gc = GiftController(
        session: session,
        benefits: benefits,
        catalogService: GiftCatalogService(),
      );
      addTearDown(gc.dispose);
      await gc.init();
      final gift = gc.catalog!.findByKey('exhibition/比心')!;

      // 本地优先：服务器同步失败不回滚本地扣钻/连击/横幅，点击照常生效。
      final receipt = await gc.sendGift(gift);
      expect(receipt.amount, 199);
      expect(receipt.afterBalance, 801);
      expect(benefits.attempts.length, 3);
      expect(benefits.attempts.toSet().length, 1);
      expect(gc.combo?.gift.key, gift.key);
      expect(gc.combo?.comboCount, 1);
      expect(session.user!.diamonds, 801);
      expect(gc.banners, isNotEmpty);
      gc.cancelCombo();
      gc.clearBanners();
      gc.clearEffects();
    },
  );
}

class _FlakyConsumeBenefits extends FakeBenefitsService {
  _FlakyConsumeBenefits({super.balance, required this.failAttempts});

  int failAttempts;
  final List<String> attempts = [];

  @override
  Future<ConsumeReceipt> consumeGift({
    required String token,
    required String giftName,
    required int unitPrice,
    required int count,
    required String requestId,
  }) async {
    attempts.add(requestId);
    if (failAttempts > 0) {
      failAttempts -= 1;
      throw const ApiException('NETWORK_ERROR', '网络连接超时，请稍后重试');
    }
    return super.consumeGift(
      token: token,
      giftName: giftName,
      unitPrice: unitPrice,
      count: count,
      requestId: requestId,
    );
  }

  @override
  Future<ConsumeReceipt?> lookupConsumeGift({
    required String token,
    required String giftName,
    required int unitPrice,
    required int count,
    required String requestId,
  }) async {
    return null;
  }
}

class _DelayedVideoBenefits extends FakeBenefitsService {
  _DelayedVideoBenefits({super.balance});

  final List<Completer<String>> pending = [];

  @override
  Future<String> fetchGiftVideo({
    required String token,
    required String giftName,
    String? category,
  }) {
    final completer = Completer<String>();
    pending.add(completer);
    return completer.future;
  }
}

class _DelayedConsumeBenefits extends FakeBenefitsService {
  _DelayedConsumeBenefits({super.balance});

  final List<Completer<void>> pending = [];
  int inFlight = 0;
  int maxInFlight = 0;
  bool holdSends = false;

  @override
  Future<ConsumeReceipt> consumeGift({
    required String token,
    required String giftName,
    required int unitPrice,
    required int count,
    required String requestId,
  }) async {
    if (holdSends) {
      inFlight++;
      if (inFlight > maxInFlight) maxInFlight = inFlight;
      final completer = Completer<void>();
      pending.add(completer);
      await completer.future;
      inFlight--;
    }
    return super.consumeGift(
      token: token,
      giftName: giftName,
      unitPrice: unitPrice,
      count: count,
      requestId: requestId,
    );
  }
}
