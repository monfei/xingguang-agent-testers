import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:xingguangzhilian/core/api_client.dart';
import 'package:xingguangzhilian/core/storage.dart';
import 'package:xingguangzhilian/models/gift.dart';
import 'package:xingguangzhilian/models/chat.dart';
import 'package:xingguangzhilian/models/membership_plan.dart';
import 'package:xingguangzhilian/services/agent_extra_models.dart';
import 'package:xingguangzhilian/services/agent_service.dart';
import 'package:xingguangzhilian/services/auth_service.dart';
import 'package:xingguangzhilian/services/chat_service.dart';
import 'package:xingguangzhilian/services/benefits_service.dart';
import 'package:xingguangzhilian/services/feedback_service.dart';
import 'package:xingguangzhilian/state/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_harness.dart';

class FakeBenefitsService extends BenefitsService {
  FakeBenefitsService({this.balance = 1000000});

  int balance;
  final List<Map<String, dynamic>> consumeCalls = [];
  final List<int> setDiamondsCalls = [];
  String purchaseUrl = '';
  final List<int?> purchasePlanIds = [];
  String partnerQr = '';
  bool failVideo = false;
  Map<String, dynamic> inviteInfo = const {
    'inviteCode': 'INV8X2',
    'isAgent': false,
    'invitedCount': 0,
  };

  @override
  Future<Map<String, dynamic>> fetchInviteCode(String token) async =>
      Map<String, dynamic>.from(inviteInfo);

  @override
  Future<int> setDiamonds(
      {required String token, required int diamonds}) async {
    setDiamondsCalls.add(diamonds);
    balance = diamonds;
    return diamonds;
  }

  @override
  Future<String> purchaseRedirectUrl(String token, {int? planId}) async {
    purchasePlanIds.add(planId);
    return purchaseUrl;
  }

  List<MembershipPlan> membershipPlans = const [
    MembershipPlan(id: 1, name: '月卡', days: 30, priceCents: 3000),
    MembershipPlan(id: 2, name: '季卡', days: 90, priceCents: 8800),
    MembershipPlan(id: 3, name: '年卡', days: 365, priceCents: 29800),
  ];
  final List<String> verifiedCards = [];

  @override
  Future<List<MembershipPlan>> fetchMembershipPlans({
    required String token,
  }) async =>
      membershipPlans;

  @override
  Future<Map<String, dynamic>> verifySvipCard({
    required String token,
    required String code,
  }) async {
    verifiedCards.add(code);
    if (code.trim().toUpperCase() == 'BAD') {
      throw const ApiException(
        'CARD_FORMAT',
        '卡密格式无法识别，请复制纯卡密，不要复制整段说明',
      );
    }
    return {
      'ok': true,
      'days': 30,
      'isSvip': true,
      'svipExpiresAt': '2027-01-30T00:00:00.000Z',
    };
  }

  @override
  Future<String> partnerContactQr(String token) async => partnerQr;

  @override
  Future<ConsumeReceipt> consumeGift({
    required String token,
    required String giftName,
    required int unitPrice,
    required int count,
    required String requestId,
  }) async {
    final amount = unitPrice * count;
    if (amount > balance) {
      throw const ApiException('INSUFFICIENT_DIAMONDS', '钻石余额不足',
          statusCode: 402);
    }
    balance -= amount;
    consumeCalls.add({
      'gift_name': giftName,
      'unit_price': unitPrice,
      'count': count,
      'request_id': requestId,
      'amount': amount,
      'after_balance': balance,
    });
    return ConsumeReceipt(
      requestId: requestId,
      giftName: giftName,
      count: count,
      unitPrice: unitPrice,
      amount: amount,
      afterBalance: balance,
      transactionId: consumeCalls.length,
    );
  }

  @override
  Future<String> fetchGiftVideo({
    required String token,
    required String giftName,
    String? category,
  }) async {
    if (failVideo) {
      throw const ApiException('RESOURCE_NOT_FOUND', '该礼物没有特效视频');
    }
    return 'https://example.test/media/gift_videos/$category/$giftName.mp4';
  }
}

class FakeFeedbackService extends FeedbackService {
  FakeFeedbackService({List<FeedbackPost>? initial})
      : posts = List.of(initial ?? const []);

  final List<FeedbackPost> posts;
  int _nextId = 100;

  @override
  Future<List<FeedbackPost>> fetchFeed(String token) async => List.of(posts);

  @override
  Future<FeedbackPost> createPost(String token, String content) async {
    final post = FeedbackPost(
      id: _nextId++,
      alias: '我',
      content: content,
      createdAt: '2026-12-16 10:00:00',
      likeCount: 0,
      likedByMe: false,
      isAuthor: true,
      replies: const [],
    );
    posts.insert(0, post);
    return post;
  }

  @override
  Future<FeedbackPost> reply(String token, int postId, String content) async {
    final index = posts.indexWhere((p) => p.id == postId);
    final post = posts[index];
    final updated = FeedbackPost(
      id: post.id,
      alias: post.alias,
      content: post.content,
      createdAt: post.createdAt,
      likeCount: post.likeCount,
      likedByMe: post.likedByMe,
      isAuthor: post.isAuthor,
      replies: [
        ...post.replies,
        FeedbackReply(
          id: _nextId++,
          alias: '我',
          content: content,
          createdAt: '2026-12-16 10:01:00',
          isAuthor: true,
        ),
      ],
    );
    posts[index] = updated;
    return updated;
  }

  @override
  Future<({bool liked, int likeCount})> toggleLike(
      String token, int postId) async {
    final index = posts.indexWhere((p) => p.id == postId);
    final post = posts[index];
    final liked = !post.likedByMe;
    final count = post.likeCount + (liked ? 1 : -1);
    posts[index] = FeedbackPost(
      id: post.id,
      alias: post.alias,
      content: post.content,
      createdAt: post.createdAt,
      likeCount: count,
      likedByMe: liked,
      isAuthor: post.isAuthor,
      replies: post.replies,
    );
    return (liked: liked, likeCount: count);
  }

  @override
  Future<void> deletePost(String token, int postId) async {
    posts.removeWhere((p) => p.id == postId);
  }
}

Future<SessionController> loggedInSession(
    {int diamonds = 1000000,
    bool isSvip = false,
    String? svipExpiresAt,
    bool? watermarkEnabled,
    bool watermarkExempt = false,
    String watermarkText = '开通SVIP去水印-极光之恋APP',
    List<String>? hideTabs}) async {
  SharedPreferences.setMockInitialValues({});
  mockSecureStore();
  final storage = AppStorage();
  final auth = AuthService(
    api: ApiClient(
      baseUrl: 'http://example.test',
      client: MockClient((request) async {
        final user = {
          'id': 1,
          'phone': '13800000000',
          'nickname': '测试用户',
          'diamonds': diamonds,
          'isSvip': isSvip,
          'svipExpiresAt': ?svipExpiresAt,
          'hideTabs': ?hideTabs,
        };
        if (request.url.path.endsWith('/api/v2/app/watermark-policy') &&
            watermarkEnabled != null) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'enabled': watermarkEnabled,
                'text': watermarkText,
                'exempt': watermarkExempt,
                'member': isSvip,
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.path.endsWith('/api/v2/login')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {'token': 'test-token', 'user': user},
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'user': user},
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    ),
  );
  final session = SessionController(auth: auth, storage: storage);
  await session.login('13800000000', 'secret1');
  return session;
}


class FakeChatService extends ChatService {
  FakeChatService({
    List<ChatMessage>? threadMessages,
    this.agent,
    this.escalated = false,
    List<ChatMessage>? agentMessages,
  })  : threadMessages = threadMessages ?? [],
        agentMessages = agentMessages ?? [];

  List<ChatMessage> threadMessages;
  List<ChatMessage> agentMessages;
  ChatAgent? agent;
  bool escalated;
  int _nextId = 1000;
  final List<String> sent = [];
  final List<String> agentSent = [];
  bool failFetch = false;

  String uploadImageUrl =
      '/api/chat/uploads/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee.png';
  final List<String> uploadedImages = [];

  @override
  Future<String?> createTicket({required String token}) async => null;

  @override
  Future<String> uploadImage({
    required String token,
    required String base64Data,
  }) async {
    uploadedImages.add(base64Data);
    return uploadImageUrl;
  }

  @override
  Future<Map<String, dynamic>> fetchUnread({required String token}) async =>
      {'unread': 0, 'escalated': false, 'agent': null};

  @override
  Future<ChatThread> fetchThread({required String token, int afterId = 0}) async {
    if (failFetch) throw const ApiException('NETWORK_ERROR', '网络异常');
    return ChatThread(
      messages: threadMessages.where((m) => m.id > afterId).toList(),
      agent: agent,
      escalated: escalated,
    );
  }

  @override
  Future<ChatMessage> sendMessage({
    required String token,
    required String content,
    String kind = 'text',
    String? requestId,
  }) async {
    sent.add(content);
    final msg = ChatMessage(
      id: _nextId++,
      senderRole: 'user',
      senderNickname: '我',
      content: content,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    threadMessages = [...threadMessages, msg];
    return msg;
  }

  @override
  Future<({List<ChatMessage> messages, bool escalated})> fetchAgentMessages({
    required String token,
    required int userId,
    int afterId = 0,
  }) async {
    if (failFetch) throw const ApiException('NETWORK_ERROR', '网络异常');
    return (
      messages: agentMessages.where((m) => m.id > afterId).toList(),
      escalated: escalated,
    );
  }

  @override
  Future<ChatMessage> sendAgentMessage({
    required String token,
    required int userId,
    required String content,
    String kind = 'text',
    String? requestId,
  }) async {
    agentSent.add(content);
    final msg = ChatMessage(
      id: _nextId++,
      senderRole: 'agent',
      senderNickname: '代理',
      content: content,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    agentMessages = [...agentMessages, msg];
    return msg;
  }
}

class FakeAgentService extends AgentService {
  FakeAgentService({
    this.me = const AgentMe(isAgent: false),
    this.plans = const [],
    this.customers = const [],
    this.wallet = const [],
    this.stats = const AgentStats(),
    this.withdrawals = const [],
    this.shopLinks = const [],
    this.salePrices = const [],
    this.cardPool = const AgentCardPool(),
    this.shopCheck = const AgentShopCheck(ok: false, error: 'SHOP_URL_EMPTY'),
    this.subAgents = const [],
    this.members = const AgentMembers(),
  });

  AgentMe me;
  List<AgentPlan> plans;
  List<AgentCustomer> customers;
  List<WalletTransaction> wallet;
  AgentStats stats;
  List<WithdrawalRecord> withdrawals;
  List<AgentShopLink> shopLinks;
  List<AgentSalePrice> salePrices;
  AgentCardPool cardPool;
  AgentShopCheck shopCheck;
  List<AgentSubAgent> subAgents;
  AgentMembers members;
  final List<Map<String, dynamic>> recharges = [];
  final List<String?> rechargeRequestIds = [];
  final List<Map<int, int?>> salePriceUpdates = [];
  final List<Map<String, dynamic>> cardPurchases = [];
  final List<Map<int, int?>> subAgentCostUpdates = [];
  final List<String> contactQrUpdates = [];
  final List<String> dockCodeUpdates = [];
  int shopCheckCalls = 0;
  int failRechargeCount = 0;
  int _nextCardId = 1;
  final List<Map<String, dynamic>> withdrawalRequests = [];
  final List<String> shopUrlUpdates = [];
  final List<Map<int, String>> shopProductUpdates = [];

  @override
  Future<AgentMe> fetchMe({required String token}) async => me;

  @override
  Future<String> updateContactQr({
    required String token,
    required String qrUrl,
  }) async {
    contactQrUpdates.add(qrUrl);
    me = me.copyWith(contactQrUrl: qrUrl);
    return qrUrl;
  }

  @override
  Future<String> updateDockCode({
    required String token,
    required String dockCode,
  }) async {
    dockCodeUpdates.add(dockCode);
    me = me.copyWith(dockCode: dockCode);
    return dockCode;
  }

  @override
  Future<AgentShopCheck> fetchShopCheck({required String token}) async {
    shopCheckCalls += 1;
    return shopCheck;
  }

  @override
  Future<List<AgentSalePrice>> fetchSalePrices({
    required String token,
  }) async {
    return salePrices;
  }

  @override
  Future<List<AgentSalePrice>> updateSalePrices({
    required String token,
    required Map<int, int?> prices,
  }) async {
    salePriceUpdates.add(Map<int, int?>.from(prices));
    salePrices = [
      for (final item in salePrices)
        if (prices.containsKey(item.planId))
          AgentSalePrice(
            planId: item.planId,
            name: item.name,
            days: item.days,
            platformPriceCents: item.platformPriceCents,
            salePriceCents: prices[item.planId] ?? 0,
            effectivePriceCents: (prices[item.planId] ?? 0) > 0
                ? prices[item.planId]!
                : item.platformPriceCents,
          )
        else
          item,
    ];
    return salePrices;
  }

  @override
  Future<AgentCardPool> fetchCards({
    required String token,
    String status = 'all',
    String cardType = '',
    String q = '',
    int page = 1,
    int pageSize = 50,
  }) async {
    String typeForDays(int days) {
      if (days <= 1) return 'DAILY';
      if (days <= 7) return 'WEEKLY';
      if (days <= 30) return 'MONTHLY';
      if (days <= 90) return 'QUARTERLY';
      return 'YEARLY';
    }

    final items = cardPool.items.where((c) {
      if (status == 'unused' && c.used) return false;
      if (status == 'used' && !c.used) return false;
      if (cardType.isNotEmpty && typeForDays(c.days) != cardType) return false;
      return true;
    }).toList();
    return AgentCardPool(
      items: items,
      total: items.length,
      stats: cardPool.stats,
      purchases: cardPool.purchases,
      balanceCents: me.balanceCents,
    );
  }

  @override
  Future<AgentCardPurchaseResult> purchaseCards({
    required String token,
    required int planId,
    required int quantity,
    String? requestId,
  }) async {
    final plan = plans.firstWhere((p) => p.id == planId);
    final unit = plan.agentPriceCents;
    final total = unit * quantity;
    if (me.balanceCents < total) {
      throw const ApiException('AGENT_BALANCE_INSUFFICIENT', '代理余额不足');
    }
    cardPurchases.add({
      'planId': planId,
      'quantity': quantity,
      'requestId': requestId,
    });
    final now = '2026-12-22 12:00:00';
    final purchase = AgentCardPurchase(
      id: _nextCardId++,
      planName: plan.name,
      days: plan.days,
      quantity: quantity,
      unitPriceCents: unit,
      totalCents: total,
      batchNo: 'BATCH$_nextCardId',
      createdAt: now,
    );
    final cards = [
      for (var i = 0; i < quantity; i++)
        AgentCardItem(
          code:
              'JG-TEST-20261222-${(_nextCardId * 100 + i).toString().padLeft(8, '0')}',
          days: plan.days,
          cardTypeLabel: plan.name,
          batchNo: purchase.batchNo,
          note: '',
          used: false,
          createdAt: now,
        ),
    ];
    me = me.copyWith(balanceCents: me.balanceCents - total);
    cardPool = AgentCardPool(
      items: [...cards, ...cardPool.items],
      total: cardPool.total + cards.length,
      stats: AgentCardStats(
        total: cardPool.stats.total + cards.length,
        unused: cardPool.stats.unused + cards.length,
        used: cardPool.stats.used,
      ),
      purchases: [purchase, ...cardPool.purchases],
      balanceCents: me.balanceCents,
    );
    return AgentCardPurchaseResult(
      purchase: purchase,
      cards: cards,
      balanceCents: me.balanceCents,
      duplicate: false,
    );
  }

  @override
  Future<List<AgentSubAgent>> fetchSubAgents({required String token}) async {
    return subAgents;
  }

  @override
  Future<List<AgentCostPrice>> updateSubAgentCostPrices({
    required String token,
    required int userId,
    required Map<int, int?> prices,
  }) async {
    subAgentCostUpdates.add(Map<int, int?>.from(prices));
    var updated = <AgentCostPrice>[];
    subAgents = [
      for (final sub in subAgents)
        if (sub.userId == userId)
          AgentSubAgent(
            userId: sub.userId,
            nickname: sub.nickname,
            phone: sub.phone,
            level: sub.level,
            levelName: sub.levelName,
            isActive: sub.isActive,
            balanceCents: sub.balanceCents,
            shopComplete: sub.shopComplete,
            prices: updated = [
              for (final p in sub.prices)
                AgentCostPrice(
                  planId: p.planId,
                  name: p.name,
                  days: p.days,
                  platformPriceCents: p.platformPriceCents,
                  defaultCostCents: p.defaultCostCents,
                  overrideCostCents: prices[p.planId] ?? 0,
                  effectiveCostCents: (prices[p.planId] ?? 0) > 0
                      ? prices[p.planId]!
                      : p.defaultCostCents,
                ),
            ],
          )
        else
          sub,
    ];
    return updated;
  }

  @override
  Future<AgentMembers> fetchMembers({required String token}) async => members;

  @override
  Future<List<AgentShopLink>> fetchShopProducts({
    required String token,
  }) async {
    return shopLinks;
  }

  @override
  Future<List<AgentShopLink>> updateShopProducts({
    required String token,
    required Map<int, String> links,
  }) async {
    shopProductUpdates.add(Map<int, String>.from(links));
    shopLinks = [
      for (final item in shopLinks)
        () {
          final nextUrl = links[item.planId] ?? item.url;
          final effective = nextUrl.isNotEmpty ? nextUrl : item.platformUrl;
          return AgentShopLink(
            planId: item.planId,
            name: item.name,
            days: item.days,
            priceCents: item.priceCents,
            url: nextUrl,
            platformUrl: item.platformUrl,
            effectiveUrl: effective,
            isCustom: nextUrl.isNotEmpty,
            check: item.check,
          );
        }(),
    ];
    return shopLinks;
  }

  @override
  Future<String> updateShopUrl({
    required String token,
    required String shopUrl,
  }) async {
    shopUrlUpdates.add(shopUrl);
    me = me.copyWith(shopUrl: shopUrl);
    return shopUrl;
  }

  @override
  Future<List<AgentPlan>> fetchPlans({required String token}) async => plans;

  @override
  Future<({List<AgentCustomer> items, int unread})> fetchChats({
    required String token,
  }) async {
    return (items: customers, unread: 0);
  }

  @override
  Future<({List<WalletTransaction> items, int balanceCents})> fetchWallet({
    required String token,
  }) async {
    return (items: wallet, balanceCents: me.balanceCents);
  }

  @override
  Future<AgentStats> fetchStats({
    required String token,
    int days = 30,
  }) async {
    return stats;
  }

  @override
  Future<List<WithdrawalRecord>> fetchWithdrawals({
    required String token,
  }) async {
    return withdrawals;
  }

  @override
  Future<({WithdrawalRecord withdrawal, int balanceCents})> requestWithdrawal({
    required String token,
    required int amountCents,
    required String accountType,
    required String accountNo,
    String accountName = '',
    String? requestId,
  }) async {
    if (me.balanceCents < amountCents) {
      throw const ApiException('AGENT_BALANCE_INSUFFICIENT', '代理余额不足');
    }
    withdrawalRequests.add({
      'amountCents': amountCents,
      'accountType': accountType,
      'accountNo': accountNo,
      'accountName': accountName,
    });
    final record = WithdrawalRecord(
      id: withdrawals.length + 1,
      amountCents: amountCents,
      accountType: accountType,
      accountTypeLabel: switch (accountType) {
        'alipay' => '支付宝',
        'bank' => '银行卡',
        _ => '微信',
      },
      accountNo: accountNo,
      accountName: accountName,
      status: 'pending',
      note: '',
      adminNote: '',
      createdAt: '2026-12-18 12:00:00',
    );
    withdrawals = [record, ...withdrawals];
    final nextBalance = me.balanceCents - amountCents;
    me = AgentMe(
      isAgent: true,
      level: me.level,
      levelName: me.levelName,
      balanceCents: nextBalance,
      inviteCode: me.inviteCode,
      boundUsersCount: me.boundUsersCount,
      totalRebateCents: me.totalRebateCents,
      status: me.status,
      shopUrl: me.shopUrl,
    );
    return (withdrawal: record, balanceCents: nextBalance);
  }

  @override
  Future<AgentRechargeResult> recharge({
    required String token,
    required int userId,
    required int planId,
    String? requestId,
  }) async {
    final plan = plans.firstWhere((p) => p.id == planId);
    if (me.balanceCents < plan.agentPriceCents) {
      throw const ApiException('AGENT_BALANCE_INSUFFICIENT', '代理余额不足，请联系管理员充值');
    }
    rechargeRequestIds.add(requestId);
    if (failRechargeCount > 0) {
      failRechargeCount -= 1;
      throw const ApiException('NETWORK_ERROR', '网络异常，请检查网络连接');
    }
    recharges.add({'userId': userId, 'planId': planId});
    me = me.copyWith(balanceCents: me.balanceCents - plan.agentPriceCents);
    customers = [
      for (final c in customers)
        if (c.userId == userId)
          AgentCustomer(
            userId: c.userId,
            nickname: c.nickname,
            phone: c.phone,
            svipExpiresAt: '2027-01-30T00:00:00.000Z',
            lastMessage: c.lastMessage,
            lastMessageAt: c.lastMessageAt,
            lastSenderRole: c.lastSenderRole,
            unreadAgent: c.unreadAgent,
            escalated: c.escalated,
          )
        else
          c,
    ];
    return AgentRechargeResult(
      balanceCents: me.balanceCents,
      isSvip: true,
      expiresAt: '2027-01-30T00:00:00.000Z',
      planName: plan.name,
      priceCents: plan.agentPriceCents,
    );
  }
}
