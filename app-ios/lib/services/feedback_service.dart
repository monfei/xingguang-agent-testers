import '../core/api_client.dart';
import '../core/app_config.dart';

class FeedbackReply {
  const FeedbackReply({
    required this.id,
    required this.alias,
    required this.content,
    required this.createdAt,
    this.isAuthor = false,
  });

  final int id;
  final String alias;
  final String content;
  final String createdAt;
  final bool isAuthor;

  factory FeedbackReply.fromJson(Map<String, dynamic> json) => FeedbackReply(
        id: (json['id'] as num?)?.toInt() ?? 0,
        alias: json['alias'] as String? ?? '用户',
        content: json['content'] as String? ?? '',
        createdAt: json['created_at'] as String? ?? '',
        isAuthor: json['is_author'] == true,
      );
}

class FeedbackPost {
  const FeedbackPost({
    required this.id,
    required this.alias,
    required this.content,
    required this.createdAt,
    required this.likeCount,
    required this.likedByMe,
    required this.isAuthor,
    required this.replies,
    this.isPinned = false,
    this.isResolved = false,
  });

  final int id;
  final String alias;
  final String content;
  final String createdAt;
  final int likeCount;
  final bool likedByMe;
  final bool isAuthor;
  final List<FeedbackReply> replies;
  final bool isPinned;
  final bool isResolved;

  factory FeedbackPost.fromJson(Map<String, dynamic> json) {
    final rawReplies = json['replies'];
    return FeedbackPost(
      id: (json['id'] as num?)?.toInt() ?? 0,
      alias: json['alias'] as String? ?? '用户',
      content: json['content'] as String? ?? '',
      createdAt: json['created_at'] as String? ?? '',
      likeCount: (json['like_count'] as num?)?.toInt() ?? 0,
      likedByMe: json['liked_by_me'] == true,
      isAuthor: json['is_author'] == true,
      isPinned: json['is_pinned'] == true,
      isResolved: json['is_resolved'] == true,
      replies: rawReplies is List
          ? rawReplies
              .whereType<Map>()
              .map((r) => FeedbackReply.fromJson(Map<String, dynamic>.from(r)))
              .toList(growable: false)
          : const [],
    );
  }
}

class FeedbackService {
  FeedbackService({ApiClient? api})
      : _api = api ?? ApiClient(baseUrl: AppConfig.apiBaseUrl);

  final ApiClient _api;

  Future<List<FeedbackPost>> fetchFeed(String token) async {
    final data = await _api.post('/api/v2/compat/feedback/feed',
        token: token, body: const {});
    final items = data['items'];
    if (items is! List) return const [];
    return items
        .whereType<Map>()
        .map((p) => FeedbackPost.fromJson(Map<String, dynamic>.from(p)))
        .toList(growable: false);
  }

  Future<FeedbackPost> createPost(String token, String content) async {
    final data = await _api.post('/api/v2/compat/feedback/action',
        token: token, body: {'action': 'create', 'content': content});
    return FeedbackPost.fromJson(Map<String, dynamic>.from(data['post'] as Map));
  }

  Future<FeedbackPost> reply(
      String token, int postId, String content) async {
    final data = await _api.post('/api/v2/compat/feedback/action',
        token: token,
        body: {'action': 'reply', 'post_id': postId, 'content': content});
    return FeedbackPost.fromJson(Map<String, dynamic>.from(data['post'] as Map));
  }

  Future<({bool liked, int likeCount})> toggleLike(
      String token, int postId) async {
    final data = await _api.post('/api/v2/compat/feedback/action',
        token: token, body: {'action': 'like', 'post_id': postId});
    return (
      liked: data['liked'] == true,
      likeCount: (data['like_count'] as num?)?.toInt() ?? 0,
    );
  }

  Future<FeedbackPost> resolvePost(String token, int postId) async {
    final data = await _api.post('/api/v2/compat/feedback/action',
        token: token, body: {'action': 'resolve', 'post_id': postId});
    return FeedbackPost.fromJson(Map<String, dynamic>.from(data['post'] as Map));
  }

  Future<void> deletePost(String token, int postId) async {
    await _api.post('/api/v2/compat/feedback/action',
        token: token, body: {'action': 'delete', 'post_id': postId});
  }
}
