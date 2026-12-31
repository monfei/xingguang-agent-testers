import '../core/api_client.dart';
import '../core/app_config.dart';
import '../models/live_gift_ranking.dart';

/// 真实直播间礼物榜（1.1.55 对齐）：服务端代理
/// `giftstore.work/api/douyin/web/fetch_live_gift_ranking`，客户端用
/// `/api/v2/live-gift-ranking?source=<webRid/roomId/shareUrl>` 获取。
/// 规范化榜单来源（与 1.1.55 对齐）：只接受 web_rid / room_id / 分享链接中
/// 提取出的标识符，避免把用户粘贴的任意文本拼进请求 URL。
String sanitizeRankingSource(String raw) {
  final text = raw.trim();
  if (text.isEmpty || text.length > 512) return '';
  final url = RegExp(r'https?://[^\s]+').firstMatch(text)?.group(0);
  if (url != null) {
    final web = RegExp(r'live\.douyin\.com/([A-Za-z0-9_.-]{2,64})')
        .firstMatch(url)
        ?.group(1);
    if (web != null) return web;
    final room = RegExp(r'/(?:reflow|live)/(\d{6,20})').firstMatch(url)?.group(1);
    return room ?? '';
  }
  final kv = RegExp(r'web_?rid=([A-Za-z0-9_.-]{2,64})').firstMatch(text)?.group(1) ??
      RegExp(r'room_?id=(\d{6,20})').firstMatch(text)?.group(1);
  if (kv != null) return kv;
  return RegExp(r'^[A-Za-z0-9_-]{2,64}$').hasMatch(text) ? text : '';
}

class LiveGiftRankingService {
  LiveGiftRankingService({ApiClient? api})
      : _api = api ?? ApiClient(baseUrl: AppConfig.apiBaseUrl);

  /// 复用的默认实例，避免每次打开在线观众面板都新建 ApiClient/http.Client。
  static final LiveGiftRankingService instance = LiveGiftRankingService();

  final ApiClient _api;

  static const Duration cacheTtl = Duration(seconds: 30);
  static const int cacheLimit = 50;
  static final Map<String, _RankingCacheEntry> _cache = {};

  static void clearCache() => _cache.clear();

  Future<List<LiveGiftRankingEntry>> fetch({
    required String token,
    required String source,
    bool force = false,
  }) async {
    final key = sanitizeRankingSource(source);
    if (key.isEmpty || token.isEmpty) return const [];
    final now = DateTime.now();
    final cached = _cache[key];
    if (!force && cached != null && now.difference(cached.at) < cacheTtl) {
      return cached.items;
    }
    try {
      final data = await _api.get(
        '/api/v2/live-gift-ranking?source=${Uri.encodeQueryComponent(key)}',
        token: token,
      );
      final raw = data['items'];
      final items = <LiveGiftRankingEntry>[];
      if (raw is List) {
        for (final entry in raw) {
          if (entry is! Map) continue;
          final item =
              LiveGiftRankingEntry.fromJson(entry.cast<String, dynamic>());
          if (item.rank > 0) items.add(item);
        }
      }
      items.sort((a, b) => a.rank.compareTo(b.rank));
      _storeCache(key, items, now);
      return items;
    } on ApiException {
      return cached?.items ?? const [];
    } catch (_) {
      return cached?.items ?? const [];
    }
  }

  void _storeCache(String key, List<LiveGiftRankingEntry> items, DateTime now) {
    _cache.removeWhere(
      (_, entry) => now.difference(entry.at) >= cacheTtl,
    );
    while (_cache.length >= cacheLimit && !_cache.containsKey(key)) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = _RankingCacheEntry(List.unmodifiable(items), now);
  }
}

class _RankingCacheEntry {
  const _RankingCacheEntry(this.items, this.at);

  final List<LiveGiftRankingEntry> items;
  final DateTime at;
}
