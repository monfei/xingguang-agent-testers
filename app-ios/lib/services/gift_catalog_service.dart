import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/gift.dart';

enum GiftSort { defaultOrder, priceAsc, priceDesc }

extension GiftSortLabel on GiftSort {
  String get label => switch (this) {
    GiftSort.defaultOrder => '默认排序',
    GiftSort.priceAsc => '价格升序（便宜→贵）',
    GiftSort.priceDesc => '价格降序（贵→便宜）',
  };
}

class GiftCatalog {
  GiftCatalog({
    required this.version,
    required this.categories,
    required this.itemsByDirectory,
    required this.prices,
    required this.durations,
    required this.quickSendConfig,
    required this.diamondRules,
    this.displayRules = const {},
    this.badges = const [],
  });

  final String version;
  final List<GiftCategory> categories;
  final Map<String, List<GiftItem>> itemsByDirectory;
  final Map<String, int> prices;
  final Map<String, double> durations;
  final List<Map<String, dynamic>> quickSendConfig;
  final List<({int min, int max, List<QuickSendOption> options})> diamondRules;

  /// `display_rules` from original badge_config.json
  /// (`show_badges_in_<dir>_tab`: false hides badges on that tab).
  final Map<String, bool> displayRules;

  /// Badge rules from original badge_config.json (order matters).
  final List<GiftBadge> badges;

  /// Original badge lookup: `show_badges_in_<dir>_tab == false` hides all
  /// badges on that category tab; otherwise the first non-hidden badge whose
  /// `category` matches the directory or whose `gift_names` contains the gift.
  GiftBadge? badgeFor(GiftItem gift, String categoryDir) {
    if (displayRules['show_badges_in_${categoryDir}_tab'] == false) {
      return null;
    }
    for (final badge in badges) {
      if (!badge.show) continue;
      final matchesCategory =
          badge.category.isNotEmpty && badge.category == categoryDir;
      final matchesName = badge.giftNames.contains(gift.name);
      if (matchesCategory || matchesName) return badge;
    }
    return null;
  }

  List<GiftCategory> get visibleCategories =>
      categories.where((c) => c.visible).toList(growable: false);

  Iterable<GiftItem> get allItems sync* {
    for (final category in visibleCategories) {
      if (category.id == 'common') continue;
      final items = itemsByDirectory[category.directory];
      if (items == null) continue;
      yield* items;
    }
  }

  List<GiftItem> itemsForCategory(
    GiftCategory category,
    List<String> commonKeys,
  ) {
    if (category.id == 'common') {
      final result = <GiftItem>[];
      for (final key in commonKeys) {
        final item = findByKey(key);
        if (item != null) result.add(item);
      }
      return result;
    }
    return itemsByDirectory[category.directory] ?? const [];
  }

  GiftItem? findByKey(String key) {
    final slash = key.indexOf('/');
    if (slash <= 0) return null;
    final dir = key.substring(0, slash);
    final name = key.substring(slash + 1);
    final items = itemsByDirectory[dir];
    if (items == null) return null;
    for (final item in items) {
      if (item.name == name) return item;
    }
    return null;
  }

  GiftItem? findByName(String name, {String? preferDirectory}) {
    if (preferDirectory != null) {
      final list = itemsByDirectory[preferDirectory] ?? const [];
      for (final item in list) {
        if (item.name == name) return item;
      }
    }
    for (final item in allItems) {
      if (item.name == name) return item;
    }
    return null;
  }

  /// 按礼物名称过滤并按名称去重（同名礼物只保留第一个）。
  /// 分类内搜索直接传该分类列表；全局搜索使用 [search]。
  List<GiftItem> filterItems(
    List<GiftItem> source,
    String query,
    GiftSort sort,
  ) {
    final q = query.trim().toLowerCase();
    final items = <GiftItem>[];
    if (q.isNotEmpty) {
      final seenNames = <String>{};
      for (final item in source) {
        final key = item.name.trim().toLowerCase();
        if (item.name.toLowerCase().contains(q) && seenNames.add(key)) {
          items.add(item);
        }
      }
    }
    return sortGifts(items, sort);
  }

  /// 全局搜索：遍历所有可见分类（不含常用），同名礼物按分类顺序去重。
  List<GiftItem> search(String query, GiftSort sort) {
    return filterItems(allItems.toList(growable: false), query, sort);
  }

  List<GiftItem> sortGifts(List<GiftItem> items, GiftSort sort) {
    if (sort == GiftSort.defaultOrder) return items;
    final copy = List<GiftItem>.of(items);
    copy.sort((a, b) {
      final pa = a.price;
      final pb = b.price;
      if (pa == null && pb == null) return 0;
      if (pa == null) return 1;
      if (pb == null) return -1;
      return sort == GiftSort.priceAsc ? pa.compareTo(pb) : pb.compareTo(pa);
    });
    return copy;
  }

  static final RegExp dressPattern = RegExp(
    r'战袍|衣|换装|套装|礼服|裙|天使|甜酷|红妆|大花袄|白纱|逍遥八戒',
  );
  static final RegExp decorPattern = RegExp(
    r'头|帽|眼镜|耳|发箍|花环|装扮|面具|胡子|墨镜|项链|头饰|皇冠|翅膀|眼罩|耳机|蝴蝶仙子|小恶魔',
  );
  static final RegExp lovePattern = RegExp(
    r'爱|心|喜欢|吻|表白|玫瑰|告白|浪漫|抱抱|情书|亲亲|想你|恋|陪伴',
  );

  static bool isDressGift(String name) => dressPattern.hasMatch(name);
  static bool isDecorGift(String name) => decorPattern.hasMatch(name);
  static bool isLoveGift(String name) => lovePattern.hasMatch(name);

  /// Gameplay sub-tabs: 0=换装玩法, 1=造型装扮, 2=趣味互动.
  List<GiftItem> gameplayItems(int subIndex) {
    final base = itemsByDirectory['gameplay'] ?? const <GiftItem>[];
    if (subIndex == 2) {
      return base
          .where((g) => !isDressGift(g.name) && !isDecorGift(g.name))
          .toList(growable: false);
    }
    final matcher = subIndex == 0 ? isDressGift : isDecorGift;
    final result = <GiftItem>[];
    final seen = <String>{};
    for (final gift in base) {
      if (matcher(gift.name) && seen.add(gift.key)) result.add(gift);
    }
    for (final dir in const ['discover', 'tuijian', 'backpack']) {
      for (final gift in itemsByDirectory[dir] ?? const <GiftItem>[]) {
        if (matcher(gift.name) && seen.add(gift.name)) result.add(gift);
      }
    }
    return result;
  }

  /// Discover sub-tabs: 0=全部, 1=装饰互动, 2=新奇趣味, 3=爱意表达.
  List<GiftItem> filterDiscover(List<GiftItem> items, int subIndex) {
    switch (subIndex) {
      case 1:
        return items.where((g) => isDecorGift(g.name)).toList(growable: false);
      case 2:
        return items
            .where((g) => !isDecorGift(g.name) && !isLoveGift(g.name))
            .toList(growable: false);
      case 3:
        return items.where((g) => isLoveGift(g.name)).toList(growable: false);
      default:
        return items;
    }
  }

  List<QuickSendOption> quickSendOptions(GiftItem gift) {
    for (final rule in quickSendConfig) {
      final names = (rule['giftNames'] as List?)?.cast<String>() ?? const [];
      if (names.contains(gift.name)) {
        final options = _parseOptions(rule['sendRule']);
        if (options.isNotEmpty) return options;
      }
    }
    final price = gift.price;
    if (price != null) {
      for (final rule in diamondRules) {
        if (price >= rule.min && price <= rule.max && rule.options.isNotEmpty) {
          return rule.options;
        }
      }
    }
    return const [
      QuickSendOption(count: 10, desc: 'x10'),
      QuickSendOption(count: 66, desc: 'x66'),
      QuickSendOption(count: 188, desc: 'x188'),
      QuickSendOption(count: 520, desc: 'x520'),
    ];
  }

  static List<QuickSendOption> _parseOptions(dynamic raw) {
    if (raw is! List) return const [];
    final options = <QuickSendOption>[];
    final seen = <int>{};
    for (final entry in raw) {
      if (entry is! Map) continue;
      final count = (entry['count'] as num?)?.toInt();
      if (count == null || count <= 0 || !seen.add(count)) continue;
      options.add(
        QuickSendOption(
          count: count,
          desc: entry['desc'] as String? ?? 'x$count',
        ),
      );
    }
    return options;
  }
}

class GiftCatalogService {
  GiftCatalogService({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  Future<GiftCatalog>? _pending;

  Future<GiftCatalog> load() => _pending ??= _load();

  Future<GiftCatalog> _load() async {
    final categoriesRaw = jsonDecode(
      await _bundle.loadString('assets/config/gift_categories.json'),
    );
    final categories = <GiftCategory>[];
    if (categoriesRaw is Map && categoriesRaw['categories'] is List) {
      for (final entry in categoriesRaw['categories'] as List) {
        if (entry is Map) {
          categories.add(
            GiftCategory.fromJson(Map<String, dynamic>.from(entry)),
          );
        }
      }
    }
    categories.sort((a, b) => a.order.compareTo(b.order));

    final prices = <String, int>{};
    try {
      final raw = jsonDecode(
        await _bundle.loadString('assets/config/resource_db.json'),
      );
      if (raw is Map) {
        raw.forEach((key, value) {
          final price = (value as num?)?.toInt();
          if (price != null) prices['$key'] = price;
        });
      }
    } catch (_) {
      // Price map missing: gifts show as 暂无价格.
    }

    final durations = <String, double>{};
    final audioGiftNames = <String>{};
    try {
      final raw = jsonDecode(
        await _bundle.loadString('assets/config/video_time.json'),
      );
      if (raw is Map) {
        raw.forEach((key, value) {
          if (value is Map) {
            final duration = (value['duration'] as num?)?.toDouble();
            if (duration != null) durations['$key'] = duration;
            if (value['has_audio_stream'] == true) {
              audioGiftNames.add('$key');
            }
          }
        });
      }
    } catch (_) {
      // Video durations are optional.
    }

    final itemsByDirectory = <String, List<GiftItem>>{};
    for (final category in categories) {
      if (category.directory.isEmpty || category.id == 'common') continue;
      try {
        final raw = jsonDecode(
          await _bundle.loadString(
            'assets/config/files_list/${category.directory}.json',
          ),
        );
        if (raw is List) {
          final items = <GiftItem>[];
          for (final entry in raw) {
            if (entry is Map) {
              items.add(
                GiftItem.fromCatalog(
                  category.directory,
                  Map<String, dynamic>.from(entry),
                  prices: prices,
                  durations: durations,
                ),
              );
            }
          }
          itemsByDirectory[category.directory] = items;
        }
      } catch (_) {
        itemsByDirectory[category.directory] = const [];
      }
    }

    final quickConfig = <Map<String, dynamic>>[];
    final diamondRules =
        <({int min, int max, List<QuickSendOption> options})>[];
    try {
      final raw = jsonDecode(
        await _bundle.loadString('assets/gift_quick_send_rules.json'),
      );
      if (raw is Map) {
        final giftConfig = raw['giftConfig'];
        if (giftConfig is List) {
          for (final entry in giftConfig) {
            if (entry is Map) {
              quickConfig.add(Map<String, dynamic>.from(entry));
            }
          }
        }
        final diamondRule = raw['diamondRule'];
        if (diamondRule is List) {
          final rangePattern = RegExp(r'(\d+)\s*钻');
          for (final entry in diamondRule) {
            if (entry is! Map) continue;
            final range = entry['range'] as String? ?? '';
            final nums = rangePattern
                .allMatches(range)
                .map((m) => int.parse(m.group(1)!))
                .toList();
            if (nums.length < 2) continue;
            diamondRules.add((
              min: nums[0],
              max: nums[1],
              options: GiftCatalog._parseOptions(entry['sendRule']),
            ));
          }
        }
      }
    } catch (_) {
      // Quick-send rules are optional.
    }

    final displayRules = <String, bool>{};
    final badges = <GiftBadge>[];
    final giftOrders = <String, List<String>>{};
    try {
      final raw = jsonDecode(
        await _bundle.loadString('assets/config/badge_config.json'),
      );
      if (raw is Map) {
        final rules = raw['display_rules'];
        if (rules is Map) {
          rules.forEach((k, v) {
            if (v is bool) displayRules['$k'] = v;
          });
        }
        final badgeList = raw['badges'];
        if (badgeList is List) {
          for (final entry in badgeList) {
            if (entry is! Map) continue;
            final colors = <int>[];
            final rawColors = entry['colors'];
            if (rawColors is List) {
              for (final c in rawColors) {
                final v = _parseHexColor('$c');
                if (v != null) colors.add(v);
              }
            }
            badges.add(
              GiftBadge(
                text: '${entry['text'] ?? ''}',
                colors: colors,
                textColor:
                    _parseHexColor('${entry['text_color'] ?? ''}') ??
                    0xFFFFFFFF,
                category: '${entry['category'] ?? ''}',
                giftNames:
                    (entry['gift_names'] as List?)
                        ?.map((e) => '$e')
                        .toList(growable: false) ??
                    const [],
                show: entry['show_badge'] != false,
                type: '${entry['type'] ?? 'solid'}',
              ),
            );
          }
        }
        final orders = raw['gift_orders'];
        if (orders is Map) {
          orders.forEach((dir, names) {
            if (names is! List) return;
            giftOrders['$dir'] = names.map((e) => '$e').toList();
          });
        }
      }
    } catch (_) {
      // Badge config is optional.
    }

    // 「背包」分类只显示全站所有带音效的视频特效礼物（同名礼物去重，
    // 保留原分类目录以保证图标/视频地址不变）；原有背包里的无声礼物不再显示。
    final existingBackpack = itemsByDirectory['backpack'] ?? const <GiftItem>[];
    final backpackNames = <String>{};
    final mergedBackpack = <GiftItem>[];
    void addAudioVideoGift(GiftItem gift) {
      if (!gift.hasVideo || !audioGiftNames.contains(gift.name)) return;
      final nameKey = gift.name.trim().toLowerCase();
      if (!backpackNames.add(nameKey)) return;
      mergedBackpack.add(gift);
    }

    for (final gift in existingBackpack) {
      addAudioVideoGift(gift);
    }
    for (final category in categories) {
      if (!category.visible ||
          category.id == 'common' ||
          category.id == 'backpack') {
        continue;
      }
      final items = itemsByDirectory[category.directory] ?? const <GiftItem>[];
      for (final gift in items) {
        addAudioVideoGift(gift);
      }
    }
    itemsByDirectory['backpack'] = mergedBackpack;

    // 原版礼物排序规则（除「常用」分类外）：
    // 1. badge_config.json 中 gift_orders 指定的礼物按配置顺序置顶；
    // 2. 其余礼物按钻石价格从低到高排序（无价格的排最后）；
    // 3. 同价礼物保持资源列表原有顺序。
    for (final entry in itemsByDirectory.entries.toList()) {
      final dir = entry.key;
      if (dir == 'common') continue;
      final items = entry.value;
      if (items.isEmpty) continue;
      final order = giftOrders[dir] ?? const <String>[];
      final rank = <String, int>{
        for (var i = 0; i < order.length; i++) order[i]: i,
      };
      final indexed = items.asMap().entries.toList();
      indexed.sort((a, b) {
        final ra = rank[a.value.name];
        final rb = rank[b.value.name];
        if (ra != null || rb != null) {
          final va = ra ?? order.length;
          final vb = rb ?? order.length;
          if (va != vb) return va.compareTo(vb);
        } else {
          final pa = a.value.price ?? 0x7fffffff;
          final pb = b.value.price ?? 0x7fffffff;
          if (pa != pb) return pa.compareTo(pb);
        }
        return a.key.compareTo(b.key);
      });
      itemsByDirectory[dir] = indexed
          .map((e) => e.value)
          .toList(growable: false);
    }

    return GiftCatalog(
      version:
          '${categoriesRaw is Map ? categoriesRaw['version'] ?? '1.0.9' : '1.0.9'}',
      categories: categories,
      itemsByDirectory: itemsByDirectory,
      prices: prices,
      durations: durations,
      quickSendConfig: quickConfig,
      diamondRules: diamondRules,
      displayRules: displayRules,
      badges: badges,
    );
  }
}

int? _parseHexColor(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return null;
  if (s.startsWith('#')) s = s.substring(1);
  if (s.length == 6) s = 'FF$s';
  if (s.length != 8) return null;
  return int.tryParse(s, radix: 16);
}
