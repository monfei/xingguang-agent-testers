/// 1.1.55 对齐：采集到真实直播间后，从抖音礼物榜接口
/// （giftstore.work fetch_live_gift_ranking）读取的真实榜单条目。
/// 接口字段：rank / avatar_url / pay_level / fans_level。
class LiveGiftRankingEntry {
  const LiveGiftRankingEntry({
    required this.rank,
    this.avatarUrl = '',
    this.payLevel = 0,
    this.fansLevel = 0,
  });

  final int rank;
  final String avatarUrl;
  final int payLevel;
  final int fansLevel;

  /// 抖音/字节 CDN 头像域名白名单（与服务端 sanitizeRankingAvatarUrl 对齐）。
  static const List<String> avatarHostSuffixes = [
    'douyinpic.com',
    'douyincdn.com',
    'douyin.com',
    'byteimg.com',
    'bytedance.com',
    'byted.org',
    'ibytedtos.com',
    'bytecdn.cn',
    'pstatp.com',
    'amemv.com',
    'snssdk.com',
  ];

  /// 远程头像只接受 https + 白名单域名，其余返回 null（用本地默认头像兜底）。
  static String? sanitizeAvatarUrl(Object? raw) {
    if (raw is! String) return null;
    final text = raw.trim();
    if (text.isEmpty || text.length > 512) return null;
    final uri = Uri.tryParse(text);
    if (uri == null || uri.scheme != 'https' || uri.userInfo.isNotEmpty) {
      return null;
    }
    final host = uri.host.toLowerCase();
    final allowed = avatarHostSuffixes.any(
      (suffix) => host == suffix || host.endsWith('.$suffix'),
    );
    return allowed ? text : null;
  }

  factory LiveGiftRankingEntry.fromJson(Map<String, dynamic> json) {
    int clampInt(Object? v, int fallback, int min, int max) {
      num? n;
      if (v is num) {
        n = v;
      } else if (v is String) {
        n = num.tryParse(v.trim());
      }
      if (n == null || !n.isFinite) return fallback;
      final value = n.truncate();
      if (value < min) return min;
      if (value > max) return max;
      return value;
    }

    return LiveGiftRankingEntry(
      rank: clampInt(json['rank'], 0, 0, 1000),
      avatarUrl: sanitizeAvatarUrl(
        json['avatarUrl'] is String ? json['avatarUrl'] : json['avatar_url'],
      ) ??
          '',
      payLevel: clampInt(json['payLevel'] ?? json['pay_level'], 0, 0, 75),
      fansLevel: clampInt(json['fansLevel'] ?? json['fans_level'], 0, 0, 20),
    );
  }
}
