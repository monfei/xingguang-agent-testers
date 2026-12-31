import '../core/api_client.dart';
import '../core/app_config.dart';

/// One wall-worthy background served by our backend (`/api/v2/wallpapers`).
class WallpaperItem {
  const WallpaperItem({
    required this.id,
    required this.name,
    required this.type,
    required this.url,
    required this.thumbUrl,
    this.tag = '',
    this.desc = '',
    this.users = 0,
  });

  final String id;
  final String name;

  /// `image` (jpg/png) or `video` (webm/mp4).
  final String type;
  final String url;
  final String thumbUrl;
  final String tag;
  final String desc;

  /// 使用人数（服务器按用户去重统计，APP 列表只显示数字）。
  final int users;

  bool get isVideo => type == 'video';
}

class WallpaperService {
  WallpaperService({ApiClient? api})
      : _api = api ?? ApiClient(baseUrl: AppConfig.apiBaseUrl);

  final ApiClient _api;

  /// 记录当前用户使用该服务器壁纸作为直播背景（服务器按用户去重统计使用人数）。
  Future<void> recordUse(String id, {required String token}) async {
    if (id.isEmpty || token.isEmpty) return;
    await _api.post(
      '/api/v2/wallpapers/${Uri.encodeComponent(id)}/use',
      token: token,
    );
  }

  Future<List<WallpaperItem>> fetchWallpapers() async {
    final data = await _api.get('/api/v2/wallpapers');
    final raw = data['items'];
    if (raw is! List) return const [];
    final base = AppConfig.apiBaseUrl;
    String resolve(Object? value) {
      final text = value is String ? value.trim() : '';
      if (text.isEmpty) return '';
      if (text.startsWith('http://') || text.startsWith('https://')) {
        return text;
      }
      if (text.startsWith('/')) return '$base$text';
      return '$base/$text';
    }

    final items = <WallpaperItem>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final map = entry.cast<String, dynamic>();
      final url = resolve(map['url']);
      if (url.isEmpty) continue;
      final thumb = resolve(map['thumbUrl']);
      items.add(
        WallpaperItem(
          id: '${map['id'] ?? url}',
          name: '${map['name'] ?? '长条壁纸'}',
          type: map['type'] == 'video' ? 'video' : 'image',
          url: url,
          thumbUrl: thumb.isEmpty ? url : thumb,
          tag: '${map['tag'] ?? ''}',
          desc: '${map['desc'] ?? ''}',
          users: map['users'] is num
              ? (map['users'] as num).toInt()
              : int.tryParse('${map['users'] ?? ''}') ?? 0,
        ),
      );
    }
    return items;
  }
}
