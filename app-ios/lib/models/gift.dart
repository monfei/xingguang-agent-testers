/// Gift corner badge from the original `badge_config.json`.
///
/// Original rules: a badge with [category] applies to every gift in that
/// category directory; otherwise it matches when [giftNames] contains the gift
/// name. Badges with `show_badge: false` are skipped.
class GiftBadge {
  const GiftBadge({
    required this.text,
    required this.colors,
    required this.textColor,
    this.category = '',
    this.giftNames = const [],
    this.show = true,
    this.type = 'solid',
  });

  final String text;

  /// Badge background colours as ARGB ints.
  final List<int> colors;
  final int textColor;
  final String category;
  final List<String> giftNames;
  final bool show;
  final String type;
}

/// Gift catalog models loaded from the bundled original resource configs.
class GiftCategory {
  const GiftCategory({
    required this.id,
    required this.name,
    required this.directory,
    required this.order,
    this.visible = true,
  });

  final String id;
  final String name;
  final String directory;
  final int order;
  final bool visible;

  factory GiftCategory.fromJson(Map<String, dynamic> json) => GiftCategory(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    directory: json['directory'] as String? ?? '',
    order: (json['order'] as num?)?.toInt() ?? 0,
    visible: json['visible'] != false,
  );
}

class GiftItem {
  const GiftItem({
    required this.name,
    required this.directory,
    required this.imageFile,
    required this.price,
    required this.hasVideo,
    this.durationSeconds,
  });

  /// Display name (file name without extension), e.g. `比心`.
  final String name;

  /// Category directory, e.g. `exhibition`, `tuijian`.
  final String directory;

  /// Icon file name inside the category, e.g. `比心.png`.
  final String imageFile;

  /// Price in diamonds; null when the price map has no entry (`暂无价格`).
  final int? price;

  final bool hasVideo;
  final double? durationSeconds;

  String get key => '$directory/$name';

  /// Remote icon key `directory/imageFile` (loaded from server
  /// `/img/gifticon/...`; 原版不内置礼物图标).
  String get iconKey => '$directory/$imageFile';

  factory GiftItem.fromCatalog(
    String directory,
    Map<String, dynamic> json, {
    Map<String, int> prices = const {},
    Map<String, double> durations = const {},
  }) {
    final img = json['img'] as String? ?? '';
    final name = img.contains('.')
        ? img.substring(0, img.lastIndexOf('.'))
        : img;
    int? price = prices[name];
    if (price == null) {
      final fallback = json['diamond_count'] ?? json['price'];
      if (fallback is num) {
        price = fallback.toInt();
      } else if (fallback is String) {
        price = int.tryParse(fallback.trim());
      }
    }
    return GiftItem(
      name: name,
      directory: directory,
      imageFile: img,
      price: price,
      hasVideo: json['hasVideo'] == true,
      durationSeconds: durations[name],
    );
  }
}

class QuickSendOption {
  const QuickSendOption({required this.count, required this.desc});

  final int count;
  final String desc;
}

class GiftComboState {
  const GiftComboState({
    required this.gift,
    required this.comboCount,
    required this.deadline,
  });

  final GiftItem gift;

  /// Number of times the gift has been sent in the current combo.
  final int comboCount;
  final DateTime deadline;

  int get nextCount => comboCount + 1;
  bool get isExpired => DateTime.now().isAfter(deadline);

  GiftComboState next() => GiftComboState(
    gift: gift,
    comboCount: comboCount + 1,
    deadline: DateTime.now().add(GiftComboState.window),
  );

  /// 原版连击全局倒计时：3 秒（原版管理器定时器 3s；
  /// 房间连击按钮在剩余约 1.5s 时显示「2」，对应 3 秒窗口的 ceil 值）。
  static const Duration window = Duration(seconds: 3);
}

class GiftEffect {
  const GiftEffect({
    required this.id,
    required this.giftName,
    required this.imageAsset,
    required this.hasVideo,
    this.videoUrl,
    this.comboCount = 1,
    this.durationSeconds,
  });

  final int id;
  final String giftName;
  final String imageAsset;
  final bool hasVideo;
  final String? videoUrl;
  final int comboCount;
  final double? durationSeconds;
}

/// 原版「礼物连击横幅」状态（左侧椭圆横幅：昵称+送礼物+图标+xN）。
class GiftBannerState {
  const GiftBannerState({
    required this.id,
    required this.requestId,
    required this.channel,
    required this.giftName,
    required this.iconKey,
    required this.count,
    required this.unitPrice,
  });

  final int id;
  final String requestId;
  final int channel;
  final String giftName;
  final String iconKey;
  final int count;
  final int unitPrice;

  /// 原版 b4O：背景档位由礼物价值决定（100/520/1000/10000 分档，1..5）。
  int get backgroundTier {
    final total = unitPrice * count;
    if (total >= 10000) return 5;
    if (total >= 1000) return 4;
    if (total >= 520) return 3;
    if (total >= 100) return 2;
    return 1;
  }
}

class ConsumeReceipt {
  const ConsumeReceipt({
    required this.requestId,
    required this.giftName,
    required this.count,
    required this.unitPrice,
    required this.amount,
    required this.afterBalance,
    this.transactionId,
  });

  final String requestId;
  final String giftName;
  final int count;
  final int unitPrice;
  final int amount;
  final int afterBalance;
  final int? transactionId;

  factory ConsumeReceipt.fromJson(Map<String, dynamic> json) => ConsumeReceipt(
    requestId: json['request_id'] as String? ?? '',
    giftName: json['gift_name'] as String? ?? '',
    count: (json['count'] as num?)?.toInt() ?? 0,
    unitPrice: (json['unit_price'] as num?)?.toInt() ?? 0,
    amount: (json['amount'] as num?)?.toInt() ?? 0,
    afterBalance: (json['after_balance'] as num?)?.toInt() ?? 0,
    transactionId: (json['transaction_id'] as num?)?.toInt(),
  );
}

class GiftSentRecord {
  const GiftSentRecord({
    required this.giftName,
    required this.imageAsset,
    required this.count,
    required this.amount,
    required this.time,
  });

  final String giftName;
  final String imageAsset;
  final int count;
  final int amount;
  final DateTime time;
}
