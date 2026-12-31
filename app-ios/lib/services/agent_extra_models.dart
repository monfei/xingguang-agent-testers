int _asInt(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

String _asStr(Object? v, [String fallback = '']) =>
    v is String ? v : fallback;

bool _asBool(Object? v) => v == true;

class AgentSalePrice {
  const AgentSalePrice({
    required this.planId,
    required this.name,
    required this.days,
    required this.platformPriceCents,
    required this.salePriceCents,
    required this.effectivePriceCents,
  });

  final int planId;
  final String name;
  final int days;
  final int platformPriceCents;

  /// 代理自设售价（0 表示未设置，使用平台默认价）。
  final int salePriceCents;
  final int effectivePriceCents;

  factory AgentSalePrice.fromJson(Map<String, dynamic> json) => AgentSalePrice(
        planId: _asInt(json['planId']),
        name: _asStr(json['name']),
        days: _asInt(json['days']),
        platformPriceCents: _asInt(json['platformPriceCents']),
        salePriceCents: _asInt(json['salePriceCents']),
        effectivePriceCents: _asInt(json['effectivePriceCents']),
      );
}

class AgentCostPrice {
  const AgentCostPrice({
    required this.planId,
    required this.name,
    required this.days,
    required this.platformPriceCents,
    required this.defaultCostCents,
    required this.overrideCostCents,
    required this.effectiveCostCents,
  });

  final int planId;
  final String name;
  final int days;
  final int platformPriceCents;
  final int defaultCostCents;
  final int overrideCostCents;
  final int effectiveCostCents;

  factory AgentCostPrice.fromJson(Map<String, dynamic> json) => AgentCostPrice(
        planId: _asInt(json['planId']),
        name: _asStr(json['name']),
        days: _asInt(json['days']),
        platformPriceCents: _asInt(json['platformPriceCents']),
        defaultCostCents: _asInt(json['defaultCostCents']),
        overrideCostCents: _asInt(json['overrideCostCents']),
        effectiveCostCents: _asInt(json['effectiveCostCents']),
      );
}

class AgentCardItem {
  const AgentCardItem({
    required this.code,
    required this.days,
    required this.cardTypeLabel,
    required this.batchNo,
    required this.note,
    required this.used,
    this.usedBy,
    this.buyerNickname = '',
    this.buyerPhone = '',
    this.usedAt,
    this.usedAgentId,
    this.usedAgentNickname = '',
    this.usedAgentPhone = '',
    this.usedPriceCents = 0,
    this.revoked = false,
    this.createdAt,
  });

  final String code;
  final int days;
  final String cardTypeLabel;
  final String batchNo;
  final String note;
  final bool used;
  final int? usedBy;
  final String buyerNickname;
  final String buyerPhone;
  final String? usedAt;
  final int? usedAgentId;
  final String usedAgentNickname;
  final String usedAgentPhone;
  final int usedPriceCents;
  final bool revoked;
  final String? createdAt;

  factory AgentCardItem.fromJson(Map<String, dynamic> json) => AgentCardItem(
        code: _asStr(json['code']),
        days: _asInt(json['days']),
        cardTypeLabel: _asStr(json['cardTypeLabel']),
        batchNo: _asStr(json['batchNo']),
        note: _asStr(json['note']),
        used: _asBool(json['used']),
        usedBy: json['usedBy'] is num ? (json['usedBy'] as num).toInt() : null,
        buyerNickname: _asStr(json['buyerNickname']),
        buyerPhone: _asStr(json['buyerPhone']),
        usedAt: json['usedAt'] is String ? json['usedAt'] as String : null,
        usedAgentId: json['usedAgentId'] is num
            ? (json['usedAgentId'] as num).toInt()
            : null,
        usedAgentNickname: _asStr(json['usedAgentNickname']),
        usedAgentPhone: _asStr(json['usedAgentPhone']),
        usedPriceCents: _asInt(json['usedPriceCents']),
        revoked: _asBool(json['revoked']),
        createdAt:
            json['createdAt'] is String ? json['createdAt'] as String : null,
      );
}

class AgentCardPurchase {
  const AgentCardPurchase({
    required this.id,
    required this.planName,
    required this.days,
    required this.quantity,
    required this.unitPriceCents,
    required this.totalCents,
    required this.batchNo,
    required this.createdAt,
  });

  final int id;
  final String planName;
  final int days;
  final int quantity;
  final int unitPriceCents;
  final int totalCents;
  final String batchNo;
  final String createdAt;

  factory AgentCardPurchase.fromJson(Map<String, dynamic> json) =>
      AgentCardPurchase(
        id: _asInt(json['id']),
        planName: _asStr(json['planName']),
        days: _asInt(json['days']),
        quantity: _asInt(json['quantity']),
        unitPriceCents: _asInt(json['unitPriceCents']),
        totalCents: _asInt(json['totalCents']),
        batchNo: _asStr(json['batchNo']),
        createdAt: _asStr(json['createdAt']),
      );
}

class AgentCardStats {
  const AgentCardStats({this.total = 0, this.unused = 0, this.used = 0});

  final int total;
  final int unused;
  final int used;

  factory AgentCardStats.fromJson(Map<String, dynamic> json) => AgentCardStats(
        total: _asInt(json['total']),
        unused: _asInt(json['unused']),
        used: _asInt(json['used']),
      );
}

class AgentCardPool {
  const AgentCardPool({
    this.items = const [],
    this.total = 0,
    this.stats = const AgentCardStats(),
    this.purchases = const [],
    this.balanceCents = 0,
  });

  final List<AgentCardItem> items;
  final int total;
  final AgentCardStats stats;
  final List<AgentCardPurchase> purchases;
  final int balanceCents;

  factory AgentCardPool.fromJson(Map<String, dynamic> data) {
    final rawItems = data['items'];
    final rawPurchases = data['purchases'];
    return AgentCardPool(
      items: rawItems is List
          ? rawItems
              .whereType<Map>()
              .map((e) => AgentCardItem.fromJson(e.cast<String, dynamic>()))
              .toList()
          : const [],
      total: _asInt(data['total']),
      stats: data['stats'] is Map
          ? AgentCardStats.fromJson(
              (data['stats'] as Map).cast<String, dynamic>())
          : const AgentCardStats(),
      purchases: rawPurchases is List
          ? rawPurchases
              .whereType<Map>()
              .map((e) =>
                  AgentCardPurchase.fromJson(e.cast<String, dynamic>()))
              .toList()
          : const [],
      balanceCents: _asInt(data['balanceCents']),
    );
  }
}

class AgentCardPurchaseResult {
  const AgentCardPurchaseResult({
    required this.purchase,
    required this.cards,
    required this.balanceCents,
    required this.duplicate,
  });

  final AgentCardPurchase? purchase;
  final List<AgentCardItem> cards;
  final int balanceCents;
  final bool duplicate;

  factory AgentCardPurchaseResult.fromJson(Map<String, dynamic> data) {
    final rawCards = data['cards'];
    return AgentCardPurchaseResult(
      purchase: data['purchase'] is Map
          ? AgentCardPurchase.fromJson(
              (data['purchase'] as Map).cast<String, dynamic>())
          : null,
      cards: rawCards is List
          ? rawCards
              .whereType<Map>()
              .map((e) => AgentCardItem.fromJson(e.cast<String, dynamic>()))
              .toList()
          : const [],
      balanceCents: _asInt(data['balanceCents']),
      duplicate: _asBool(data['duplicate']),
    );
  }
}

class AgentSubAgent {
  const AgentSubAgent({
    required this.userId,
    required this.nickname,
    required this.phone,
    required this.level,
    required this.levelName,
    required this.isActive,
    required this.balanceCents,
    required this.shopComplete,
    required this.prices,
  });

  final int userId;
  final String nickname;
  final String phone;
  final int level;
  final String levelName;
  final bool isActive;
  final int balanceCents;
  final bool shopComplete;
  final List<AgentCostPrice> prices;

  factory AgentSubAgent.fromJson(Map<String, dynamic> json) {
    final rawPrices = json['prices'];
    return AgentSubAgent(
      userId: _asInt(json['userId']),
      nickname: _asStr(json['nickname']),
      phone: _asStr(json['phone']),
      level: _asInt(json['level']),
      levelName: _asStr(json['levelName']),
      isActive: _asBool(json['isActive']),
      balanceCents: _asInt(json['balanceCents']),
      shopComplete: _asBool(json['shopComplete']),
      prices: rawPrices is List
          ? rawPrices
              .whereType<Map>()
              .map((e) => AgentCostPrice.fromJson(e.cast<String, dynamic>()))
              .toList()
          : const [],
    );
  }
}

class AgentMemberRecord {
  const AgentMemberRecord({
    required this.id,
    required this.memberId,
    required this.memberName,
    required this.memberPhone,
    required this.planName,
    required this.days,
    required this.amountCents,
    required this.agentId,
    required this.agentNickname,
    required this.source,
    required this.createdAt,
  });

  final int id;
  final int memberId;
  final String memberName;
  final String memberPhone;
  final String planName;
  final int days;
  final int amountCents;
  final int? agentId;
  final String agentNickname;
  final String source;
  final String createdAt;

  factory AgentMemberRecord.fromJson(Map<String, dynamic> json) =>
      AgentMemberRecord(
        id: _asInt(json['id']),
        memberId: _asInt(json['memberId']),
        memberName: _asStr(json['memberName']),
        memberPhone: _asStr(json['memberPhone']),
        planName: _asStr(json['planName']),
        days: _asInt(json['days']),
        amountCents: _asInt(json['amountCents']),
        agentId:
            json['agentId'] is num ? (json['agentId'] as num).toInt() : null,
        agentNickname: _asStr(json['agentNickname']),
        source: _asStr(json['source']),
        createdAt: _asStr(json['createdAt']),
      );
}

class AgentMemberSummary {
  const AgentMemberSummary({
    required this.agentId,
    required this.agentNickname,
    required this.count,
    required this.amountCents,
  });

  final int? agentId;
  final String agentNickname;
  final int count;
  final int amountCents;

  factory AgentMemberSummary.fromJson(Map<String, dynamic> json) =>
      AgentMemberSummary(
        agentId:
            json['agentId'] is num ? (json['agentId'] as num).toInt() : null,
        agentNickname: _asStr(json['agentNickname']),
        count: _asInt(json['count']),
        amountCents: _asInt(json['amountCents']),
      );
}

class AgentMembers {
  const AgentMembers({this.items = const [], this.byAgent = const []});

  final List<AgentMemberRecord> items;
  final List<AgentMemberSummary> byAgent;

  factory AgentMembers.fromJson(Map<String, dynamic> data) {
    final rawItems = data['items'];
    final rawByAgent = data['byAgent'];
    return AgentMembers(
      items: rawItems is List
          ? rawItems
              .whereType<Map>()
              .map((e) =>
                  AgentMemberRecord.fromJson(e.cast<String, dynamic>()))
              .toList()
          : const [],
      byAgent: rawByAgent is List
          ? rawByAgent
              .whereType<Map>()
              .map((e) =>
                  AgentMemberSummary.fromJson(e.cast<String, dynamic>()))
              .toList()
          : const [],
    );
  }
}

class AgentShopProductInfo {
  const AgentShopProductInfo({
    required this.goodsKey,
    required this.name,
    required this.goodsType,
    required this.priceCents,
    required this.stock,
    required this.categoryName,
    required this.description,
    required this.isOurProduct,
  });

  final String goodsKey;
  final String name;
  final String goodsType;
  final int priceCents;
  final int stock;
  final String categoryName;
  final String description;
  final bool isOurProduct;

  factory AgentShopProductInfo.fromJson(Map<String, dynamic> json) =>
      AgentShopProductInfo(
        goodsKey: _asStr(json['goodsKey']),
        name: _asStr(json['name']),
        goodsType: _asStr(json['goodsType']),
        priceCents: _asInt(json['priceCents']),
        stock: _asInt(json['stock']),
        categoryName: _asStr(json['categoryName']),
        description: _asStr(json['description']),
        isOurProduct: _asBool(json['isOurProduct']),
      );
}

class AgentShopCheck {
  const AgentShopCheck({
    required this.ok,
    this.url = '',
    this.token = '',
    this.products = const [],
    this.ourProducts = const [],
    this.hasOurProducts = false,
    this.productCount = 0,
    this.error = '',
    this.stale = false,
  });

  final bool ok;
  final String url;
  final String token;
  final List<AgentShopProductInfo> products;
  final List<AgentShopProductInfo> ourProducts;
  final bool hasOurProducts;
  final int productCount;
  final String error;
  final bool stale;

  factory AgentShopCheck.fromJson(Map<String, dynamic> data) {
    final rawProducts = data['products'];
    final rawOur = data['ourProducts'];
    return AgentShopCheck(
      ok: _asBool(data['ok']),
      url: _asStr(data['url']),
      token: _asStr(data['token']),
      products: rawProducts is List
          ? rawProducts
              .whereType<Map>()
              .map((e) =>
                  AgentShopProductInfo.fromJson(e.cast<String, dynamic>()))
              .toList()
          : const [],
      ourProducts: rawOur is List
          ? rawOur
              .whereType<Map>()
              .map((e) =>
                  AgentShopProductInfo.fromJson(e.cast<String, dynamic>()))
              .toList()
          : const [],
      hasOurProducts: _asBool(data['hasOurProducts']),
      productCount: _asInt(data['productCount']),
      error: _asStr(data['error']),
      stale: _asBool(data['stale']),
    );
  }
}
