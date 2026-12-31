import '../core/api_client.dart';
import '../core/app_config.dart';
import 'agent_extra_models.dart';

int _asInt(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

String _asStr(Object? v, [String fallback = '']) =>
    v is String ? v : fallback;

class AgentMe {
  const AgentMe({
    required this.isAgent,
    this.level = 0,
    this.levelName = '',
    this.balanceCents = 0,
    this.inviteCode = '',
    this.boundUsersCount = 0,
    this.totalRebateCents = 0,
    this.status = '',
    this.expired = false,
    this.expiresAt,
    this.contactWechat = '',
    this.contactPhone = '',
    this.contactQrUrl = '',
    this.shopUrl = '',
    this.parentAgentId,
    this.parentNickname = '',
    this.parentDockCode = '',
    this.dockCode = '',
    this.shopComplete = false,
    this.profileComplete = false,
    this.missingItems = const [],
    this.isGold = false,
  });

  final bool isAgent;
  final int level;
  final String levelName;
  final int balanceCents;
  final String inviteCode;
  final int boundUsersCount;
  final int totalRebateCents;
  final String status;
  final bool expired;
  final String? expiresAt;
  final String contactWechat;
  final String contactPhone;
  final String contactQrUrl;
  final String shopUrl;
  final int? parentAgentId;
  final String parentNickname;
  final String parentDockCode;
  final String dockCode;
  final bool shopComplete;
  final bool profileComplete;
  final List<String> missingItems;
  final bool isGold;

  AgentMe copyWith({
    int? balanceCents,
    String? contactQrUrl,
    String? dockCode,
    String? shopUrl,
    bool? shopComplete,
    bool? profileComplete,
    List<String>? missingItems,
  }) => AgentMe(
        isAgent: isAgent,
        level: level,
        levelName: levelName,
        balanceCents: balanceCents ?? this.balanceCents,
        inviteCode: inviteCode,
        boundUsersCount: boundUsersCount,
        totalRebateCents: totalRebateCents,
        status: status,
        expired: expired,
        expiresAt: expiresAt,
        contactWechat: contactWechat,
        contactPhone: contactPhone,
        contactQrUrl: contactQrUrl ?? this.contactQrUrl,
        shopUrl: shopUrl ?? this.shopUrl,
        parentAgentId: parentAgentId,
        parentNickname: parentNickname,
        parentDockCode: parentDockCode,
        dockCode: dockCode ?? this.dockCode,
        shopComplete: shopComplete ?? this.shopComplete,
        profileComplete: profileComplete ?? this.profileComplete,
        missingItems: missingItems ?? this.missingItems,
        isGold: isGold,
      );

  factory AgentMe.fromJson(Map<String, dynamic> json) {
    final rawMissing = json['missingItems'];
    return AgentMe(
      isAgent: json['isAgent'] == true,
      level: _asInt(json['level']),
      levelName: _asStr(json['levelName']),
      balanceCents: _asInt(json['balanceCents']),
      inviteCode: _asStr(json['inviteCode']),
      boundUsersCount: _asInt(json['boundUsersCount']),
      totalRebateCents: _asInt(json['totalRebateCents']),
      status: _asStr(json['status']),
      expired: json['expired'] == true,
      expiresAt:
          json['expiresAt'] is String ? json['expiresAt'] as String : null,
      contactWechat: _asStr(json['contactWechat']),
      contactPhone: _asStr(json['contactPhone']),
      contactQrUrl: _asStr(json['contactQrUrl']),
      shopUrl: _asStr(json['shopUrl']),
      parentAgentId: json['parentAgentId'] is num
          ? (json['parentAgentId'] as num).toInt()
          : null,
      parentNickname: _asStr(json['parentNickname']),
      parentDockCode: _asStr(json['parentDockCode']),
      dockCode: _asStr(json['dockCode']),
      shopComplete: json['shopComplete'] == true,
      profileComplete: json['profileComplete'] == true,
      missingItems: rawMissing is List
          ? rawMissing.whereType<String>().toList()
          : const [],
      isGold: json['isGold'] == true,
    );
  }
}

class AgentShopLinkCheck {
  const AgentShopLinkCheck({
    required this.available,
    required this.stock,
    required this.priceCents,
    required this.priceMatches,
    required this.error,
    required this.checkedAt,
    this.stale = false,
  });

  final bool available;
  final int stock;
  final int priceCents;
  final bool priceMatches;
  final String error;
  final String checkedAt;
  final bool stale;

  factory AgentShopLinkCheck.fromJson(Map<String, dynamic> json) =>
      AgentShopLinkCheck(
        available: json['available'] == true,
        stock: _asInt(json['stock']),
        priceCents: _asInt(json['priceCents']),
        priceMatches: json['priceMatches'] == true,
        error: _asStr(json['error']),
        checkedAt: _asStr(json['checkedAt']),
        stale: json['stale'] == true,
      );
}

class AgentShopLink {
  const AgentShopLink({
    required this.planId,
    required this.name,
    required this.days,
    required this.priceCents,
    this.url = '',
    this.platformUrl = '',
    this.effectiveUrl = '',
    this.isCustom = false,
    this.check,
  });

  final int planId;
  final String name;
  final int days;
  final int priceCents;
  final String url;
  final String platformUrl;
  final String effectiveUrl;
  final bool isCustom;
  final AgentShopLinkCheck? check;

  factory AgentShopLink.fromJson(Map<String, dynamic> json) {
    final rawCheck = json['check'];
    return AgentShopLink(
      planId: _asInt(json['planId']),
      name: _asStr(json['name']),
      days: _asInt(json['days']),
      priceCents: _asInt(json['priceCents']),
      url: _asStr(json['url']),
      platformUrl: _asStr(json['platformUrl']),
      effectiveUrl: _asStr(json['effectiveUrl']),
      isCustom: json['isCustom'] == true,
      check: rawCheck is Map
          ? AgentShopLinkCheck.fromJson(rawCheck.cast<String, dynamic>())
          : null,
    );
  }
}

class AgentDailyStat {
  const AgentDailyStat({
    required this.date,
    required this.salesCount,
    required this.salesCents,
    required this.rebateCents,
  });

  final String date;
  final int salesCount;
  final int salesCents;
  final int rebateCents;

  factory AgentDailyStat.fromJson(Map<String, dynamic> json) => AgentDailyStat(
        date: _asStr(json['date']),
        salesCount: _asInt(json['salesCount']),
        salesCents: _asInt(json['salesCents']),
        rebateCents: _asInt(json['rebateCents']),
      );
}

class AgentStats {
  const AgentStats({
    this.rangeDays = 30,
    this.customersCount = 0,
    this.allTimeSalesCount = 0,
    this.allTimeSalesCents = 0,
    this.allTimeRebateCents = 0,
    this.rangeSalesCount = 0,
    this.rangeSalesCents = 0,
    this.rangeRebateCents = 0,
    this.daily = const [],
  });

  final int rangeDays;
  final int customersCount;
  final int allTimeSalesCount;
  final int allTimeSalesCents;
  final int allTimeRebateCents;
  final int rangeSalesCount;
  final int rangeSalesCents;
  final int rangeRebateCents;
  final List<AgentDailyStat> daily;

  factory AgentStats.fromJson(Map<String, dynamic> json) {
    final all = (json['allTime'] as Map?)?.cast<String, dynamic>() ?? const {};
    final range = (json['range'] as Map?)?.cast<String, dynamic>() ?? const {};
    final rawDaily = json['daily'];
    return AgentStats(
      rangeDays: _asInt(json['rangeDays']) == 0 ? 30 : _asInt(json['rangeDays']),
      customersCount: _asInt(json['customersCount']),
      allTimeSalesCount: _asInt(all['salesCount']),
      allTimeSalesCents: _asInt(all['salesCents']),
      allTimeRebateCents: _asInt(all['rebateCents']),
      rangeSalesCount: _asInt(range['salesCount']),
      rangeSalesCents: _asInt(range['salesCents']),
      rangeRebateCents: _asInt(range['rebateCents']),
      daily: rawDaily is List
          ? rawDaily
              .whereType<Map>()
              .map((e) => AgentDailyStat.fromJson(e.cast<String, dynamic>()))
              .toList()
          : const [],
    );
  }
}

class WithdrawalRecord {
  const WithdrawalRecord({
    required this.id,
    required this.amountCents,
    required this.accountType,
    required this.accountTypeLabel,
    required this.accountNo,
    required this.accountName,
    required this.status,
    required this.note,
    required this.adminNote,
    required this.createdAt,
  });

  final int id;
  final int amountCents;
  final String accountType;
  final String accountTypeLabel;
  final String accountNo;
  final String accountName;
  final String status;
  final String note;
  final String adminNote;
  final String createdAt;

  String get statusLabel => switch (status) {
        'approved' => '已通过',
        'rejected' => '已驳回',
        _ => '待审核',
      };

  factory WithdrawalRecord.fromJson(Map<String, dynamic> json) =>
      WithdrawalRecord(
        id: _asInt(json['id']),
        amountCents: _asInt(json['amountCents']),
        accountType: _asStr(json['accountType']),
        accountTypeLabel: _asStr(json['accountTypeLabel']),
        accountNo: _asStr(json['accountNo']),
        accountName: _asStr(json['accountName']),
        status: _asStr(json['status'], 'pending'),
        note: _asStr(json['note']),
        adminNote: _asStr(json['adminNote']),
        createdAt: _asStr(json['createdAt']),
      );
}

class AgentPlan {
  const AgentPlan({
    required this.id,
    required this.name,
    required this.days,
    required this.priceCents,
    required this.agentPriceCents,
  });

  final int id;
  final String name;
  final int days;
  final int priceCents;
  final int agentPriceCents;

  factory AgentPlan.fromJson(Map<String, dynamic> json) => AgentPlan(
        id: _asInt(json['id']),
        name: _asStr(json['name']),
        days: _asInt(json['days']),
        priceCents: _asInt(json['priceCents']),
        agentPriceCents: _asInt(json['agentPriceCents']),
      );
}

class AgentCustomer {
  const AgentCustomer({
    required this.userId,
    required this.nickname,
    required this.phone,
    this.svipExpiresAt,
    this.createdAt = '',
    this.lastMessage = '',
    this.lastMessageAt,
    this.lastSenderRole,
    this.unreadAgent = 0,
    this.escalated = false,
  });

  final int userId;
  final String nickname;
  final String phone;
  final String? svipExpiresAt;
  final String createdAt;
  final String lastMessage;
  final int? lastMessageAt;
  final String? lastSenderRole;
  final int unreadAgent;
  final bool escalated;

  factory AgentCustomer.fromJson(Map<String, dynamic> json) => AgentCustomer(
        userId: _asInt(json['userId']),
        nickname: _asStr(json['nickname'], '客户'),
        phone: _asStr(json['phone']),
        svipExpiresAt: json['svipExpiresAt'] is String
            ? json['svipExpiresAt'] as String
            : null,
        createdAt: _asStr(json['createdAt']),
        lastMessage: _asStr(json['lastMessage']),
        lastMessageAt: (json['lastMessageAt'] is num)
            ? (json['lastMessageAt'] as num).toInt()
            : int.tryParse('${json['lastMessageAt'] ?? ''}'),
        lastSenderRole: json['lastSenderRole'] is String
            ? json['lastSenderRole'] as String
            : null,
        unreadAgent: _asInt(json['unreadAgent']),
        escalated: json['escalated'] == true,
      );
}

class WalletTransaction {
  const WalletTransaction({
    required this.id,
    required this.deltaCents,
    required this.balanceAfterCents,
    required this.kind,
    required this.note,
    required this.createdAt,
  });

  final int id;
  final int deltaCents;
  final int balanceAfterCents;
  final String kind;
  final String note;
  final String createdAt;

  factory WalletTransaction.fromJson(Map<String, dynamic> json) =>
      WalletTransaction(
        id: _asInt(json['id']),
        deltaCents: _asInt(json['deltaCents']),
        balanceAfterCents: _asInt(json['balanceAfterCents']),
        kind: _asStr(json['kind']),
        note: _asStr(json['note']),
        createdAt: _asStr(json['createdAt']),
      );
}

class AgentQuote {
  const AgentQuote({
    required this.userId,
    required this.nickname,
    required this.phone,
    required this.isSvip,
    this.svipExpiresAt,
    required this.planId,
    required this.planName,
    required this.days,
    required this.agentPriceCents,
    required this.balanceCents,
    required this.enough,
    required this.boundToMe,
    required this.boundToOther,
  });

  final int userId;
  final String nickname;
  final String phone;
  final bool isSvip;
  final String? svipExpiresAt;
  final int planId;
  final String planName;
  final int days;
  final int agentPriceCents;
  final int balanceCents;
  final bool enough;
  final bool boundToMe;
  final bool boundToOther;

  factory AgentQuote.fromJson(Map<String, dynamic> json) {
    final user = (json['user'] as Map?)?.cast<String, dynamic>() ?? const {};
    final plan = (json['plan'] as Map?)?.cast<String, dynamic>() ?? const {};
    return AgentQuote(
      userId: _asInt(user['id']),
      nickname: _asStr(user['nickname']),
      phone: _asStr(user['phone']),
      isSvip: user['isSvip'] == true,
      svipExpiresAt:
          user['svipExpiresAt'] is String ? user['svipExpiresAt'] as String : null,
      planId: _asInt(plan['id']),
      planName: _asStr(plan['name']),
      days: _asInt(plan['days']),
      agentPriceCents: _asInt(plan['agentPriceCents']),
      balanceCents: _asInt(json['balanceCents']),
      enough: json['enough'] == true,
      boundToMe: user['boundToMe'] == true,
      boundToOther: user['boundToOther'] == true,
    );
  }
}

class AgentRechargeResult {
  const AgentRechargeResult({
    required this.balanceCents,
    required this.isSvip,
    required this.expiresAt,
    required this.planName,
    required this.priceCents,
  });

  final int balanceCents;
  final bool isSvip;
  final String? expiresAt;
  final String planName;
  final int priceCents;
}

/// 代理接口封装：我的代理信息、套餐代理价、客户会话、余额流水、给客户开通会员。
class AgentService {
  AgentService({ApiClient? api})
      : _api = api ?? ApiClient(baseUrl: AppConfig.apiBaseUrl);

  final ApiClient _api;

  Future<AgentMe> fetchMe({required String token}) async {
    final data = await _api.get('/api/v2/agent/me', token: token);
    return AgentMe.fromJson(data);
  }

  Future<String> updateShopUrl({
    required String token,
    required String shopUrl,
  }) async {
    final data = await _api.put(
      '/api/v2/agent/shop-url',
      token: token,
      body: {'shopUrl': shopUrl},
    );
    return _asStr(data['shopUrl'], shopUrl);
  }

  Future<List<AgentShopLink>> fetchShopProducts({
    required String token,
  }) async {
    final data = await _api.get('/api/v2/agent/shop-products', token: token);
    return _parseShopLinks(data);
  }

  Future<List<AgentShopLink>> updateShopProducts({
    required String token,
    required Map<int, String> links,
  }) async {
    final data = await _api.put(
      '/api/v2/agent/shop-products',
      token: token,
      body: {
        'items': [
          for (final entry in links.entries)
            {'planId': entry.key, 'url': entry.value},
        ],
      },
    );
    return _parseShopLinks(data);
  }

  List<AgentShopLink> _parseShopLinks(Map<String, dynamic> data) {
    final raw = data['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => AgentShopLink.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<List<AgentPlan>> fetchPlans({required String token}) async {
    final data = await _api.get('/api/v2/agent/plans', token: token);
    final raw = data['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => AgentPlan.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<({List<AgentCustomer> items, int unread})> fetchChats({
    required String token,
  }) async {
    final data = await _api.get('/api/v2/agent/chats', token: token);
    final raw = data['items'];
    final items = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => AgentCustomer.fromJson(e.cast<String, dynamic>()))
            .toList()
        : <AgentCustomer>[];
    final unreadRaw = data['unread'];
    final unread = unreadRaw is Map ? _asInt(unreadRaw['unread']) : 0;
    return (items: items, unread: unread);
  }

  Future<({List<WalletTransaction> items, int balanceCents})> fetchWallet({
    required String token,
  }) async {
    final data = await _api.get('/api/v2/agent/wallet', token: token);
    final raw = data['items'];
    final items = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => WalletTransaction.fromJson(e.cast<String, dynamic>()))
            .toList()
        : <WalletTransaction>[];
    return (items: items, balanceCents: _asInt(data['balanceCents']));
  }

  Future<AgentQuote> fetchQuote({
    required String token,
    required int userId,
    required int planId,
  }) async {
    final data = await _api.get(
      '/api/v2/agent/quote?userId=$userId&planId=$planId',
      token: token,
    );
    return AgentQuote.fromJson(data);
  }

  Future<AgentStats> fetchStats({
    required String token,
    int days = 30,
  }) async {
    final data = await _api.get(
      '/api/v2/agent/stats?days=$days',
      token: token,
    );
    return AgentStats.fromJson(data);
  }

  Future<({WithdrawalRecord withdrawal, int balanceCents})> requestWithdrawal({
    required String token,
    required int amountCents,
    required String accountType,
    required String accountNo,
    String accountName = '',
    String? requestId,
  }) async {
    final data = await _api.post('/api/v2/agent/withdrawals', token: token, body: {
      'amountCents': amountCents,
      'accountType': accountType,
      'accountNo': accountNo,
      if (accountName.isNotEmpty) 'accountName': accountName,
      'requestId': ?requestId,
    });
    final wd = (data['withdrawal'] as Map?)?.cast<String, dynamic>() ?? const {};
    return (
      withdrawal: WithdrawalRecord.fromJson(wd),
      balanceCents: _asInt(data['balanceCents']),
    );
  }

  Future<List<WithdrawalRecord>> fetchWithdrawals({
    required String token,
  }) async {
    final data = await _api.get('/api/v2/agent/withdrawals', token: token);
    final raw = data['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => WithdrawalRecord.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<AgentRechargeResult> recharge({
    required String token,
    required int userId,
    required int planId,
    String? requestId,
  }) async {
    final data = await _api.post('/api/v2/agent/recharge', token: token, body: {
      'userId': userId,
      'planId': planId,
      'requestId': ?requestId,
    });
    final order = (data['order'] as Map?)?.cast<String, dynamic>() ?? const {};
    final user = (data['user'] as Map?)?.cast<String, dynamic>() ?? const {};
    return AgentRechargeResult(
      balanceCents: _asInt(data['balanceCents']),
      isSvip: data['isSvip'] == true,
      expiresAt:
          user['svipExpiresAt'] is String ? user['svipExpiresAt'] as String : null,
      planName: _asStr(order['planName']),
      priceCents: _asInt(order['priceCents']),
    );
  }

  Future<String> updateContactQr({
    required String token,
    required String qrUrl,
  }) async {
    final data = await _api.put(
      '/api/v2/agent/contact-qr',
      token: token,
      body: {'contactQrUrl': qrUrl},
    );
    return _asStr(data['contactQrUrl'], qrUrl);
  }

  Future<String> updateDockCode({
    required String token,
    required String dockCode,
  }) async {
    final data = await _api.put(
      '/api/v2/agent/dock-code',
      token: token,
      body: {'dockCode': dockCode},
    );
    return _asStr(data['dockCode'], dockCode);
  }

  Future<AgentShopCheck> fetchShopCheck({required String token}) async {
    final data = await _api.get('/api/v2/agent/shop-check', token: token);
    return AgentShopCheck.fromJson(data);
  }

  Future<List<AgentSalePrice>> fetchSalePrices({required String token}) async {
    final data = await _api.get('/api/v2/agent/sale-prices', token: token);
    final raw = data['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => AgentSalePrice.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<List<AgentSalePrice>> updateSalePrices({
    required String token,
    required Map<int, int?> prices,
  }) async {
    final data = await _api.put(
      '/api/v2/agent/sale-prices',
      token: token,
      body: {
        'items': [
          for (final entry in prices.entries)
            {
              'planId': entry.key,
              'priceCents': entry.value,
            },
        ],
      },
    );
    final raw = data['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => AgentSalePrice.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<AgentCardPool> fetchCards({
    required String token,
    String status = 'all',
    String cardType = '',
    String q = '',
    int page = 1,
    int pageSize = 50,
  }) async {
    final query =
        'status=$status&cardType=${Uri.encodeQueryComponent(cardType)}'
        '&q=${Uri.encodeQueryComponent(q)}&page=$page&pageSize=$pageSize';
    final data = await _api.get('/api/v2/agent/cards?$query', token: token);
    return AgentCardPool.fromJson(data);
  }

  Future<AgentCardPurchaseResult> purchaseCards({
    required String token,
    required int planId,
    required int quantity,
    String? requestId,
  }) async {
    final data = await _api.post(
      '/api/v2/agent/cards/purchase',
      token: token,
      body: {
        'planId': planId,
        'quantity': quantity,
        'requestId': ?requestId,
      },
    );
    return AgentCardPurchaseResult.fromJson(data);
  }

  Future<List<AgentSubAgent>> fetchSubAgents({required String token}) async {
    final data = await _api.get('/api/v2/agent/sub-agents', token: token);
    final raw = data['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => AgentSubAgent.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<List<AgentCostPrice>> updateSubAgentCostPrices({
    required String token,
    required int userId,
    required Map<int, int?> prices,
  }) async {
    final data = await _api.put(
      '/api/v2/agent/sub-agents/$userId/cost-prices',
      token: token,
      body: {
        'items': [
          for (final entry in prices.entries)
            {
              'planId': entry.key,
              'priceCents': entry.value,
            },
        ],
      },
    );
    final raw = data['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => AgentCostPrice.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<AgentMembers> fetchMembers({required String token}) async {
    final data = await _api.get('/api/v2/agent/members', token: token);
    return AgentMembers.fromJson(data);
  }
}
