/// One parsed Douyin live room from 多直播解析 / 采集直播间.
class CapturedRoom {
  const CapturedRoom({
    required this.input,
    this.webRid = '',
    this.roomId = '',
    this.nickname = '',
    this.avatarUrl = '',
    this.title = '',
    this.streamUrl = '',
    this.hlsUrl = '',
    this.flvUrl = '',
    this.likes,
    this.userCount,
    this.viewerAvatars,
  });

  final String input;
  final String webRid;
  final String roomId;
  final String nickname;
  final String avatarUrl;
  final String title;
  final String streamUrl;

  /// Separate HLS/FLV candidates from the parse result (the server returns
  /// both when available). Web playback picks FLV for flv.js browsers and HLS
  /// for Safari/native HLS browsers.
  final String hlsUrl;
  final String flvUrl;

  /// Picks the best stream URL for the current web browser.
  String webStreamUrl({required bool preferHls}) {
    if (preferHls && hlsUrl.isNotEmpty) return hlsUrl;
    if (flvUrl.isNotEmpty) return flvUrl;
    if (hlsUrl.isNotEmpty) return hlsUrl;
    return streamUrl;
  }

  static bool looksLikeFlv(String url) {
    if (url.isEmpty) return false;
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
    return path.endsWith('.flv');
  }

  /// Picks the stream URL for native players. iOS AVPlayer cannot play FLV,
  /// so prefer HLS whenever it is available; Android (ExoPlayer/mpv) keeps the
  /// original preference order (streamUrl -> hls -> flv).
  String nativeStreamUrl({required bool isIOS}) {
    if (isIOS) {
      if (hlsUrl.isNotEmpty) return hlsUrl;
      if (streamUrl.isNotEmpty && !looksLikeFlv(streamUrl)) return streamUrl;
      if (flvUrl.isNotEmpty) return flvUrl;
      return streamUrl;
    }
    if (streamUrl.isNotEmpty) return streamUrl;
    if (hlsUrl.isNotEmpty) return hlsUrl;
    return flvUrl;
  }

  /// Anchor like count when the parse result provides it (原版 host_likes).
  final int? likes;

  /// Live viewer count when the parse result provides it (原版 viewer_count).
  final int? userCount;

  /// Top viewer avatars when the parse result provides them.
  final List<String?>? viewerAvatars;

  String get displayName {
    if (nickname.isNotEmpty) return nickname;
    if (webRid.isNotEmpty) return webRid;
    if (roomId.isNotEmpty) return roomId;
    return input.isNotEmpty ? input : '直播间';
  }

  static int? _intOrNull(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  static List<String?>? _avatarList(Object? value) {
    if (value is! List) return null;
    return value.map((e) => e is String && e.isNotEmpty ? e : null).toList();
  }

  factory CapturedRoom.fromParseData(String input, Map<String, dynamic> data) {
    final room = data['room'] is Map
        ? (data['room'] as Map).cast<String, dynamic>()
        : data;
    final nickname = room['nickname'] ?? room['anchor_name'] ?? room['host_nickname'];
    final avatar = room['avatarUrl'] ?? room['anchor_avatar'] ?? room['host_avatar'];
    final stream = room['streamUrl'] ?? room['play_url'];
    final hls = room['hlsUrl'] ?? room['hls_url'];
    final flv = room['flvUrl'] ?? room['flv_url'];
    return CapturedRoom(
      input: input,
      webRid: room['webRid']?.toString() ?? '',
      roomId: room['roomId']?.toString() ?? room['room_id']?.toString() ?? '',
      nickname: nickname is String ? nickname : '',
      avatarUrl: avatar is String ? avatar : '',
      title: room['title'] as String? ?? '',
      streamUrl: stream is String ? stream : '',
      hlsUrl: hls is String ? hls : '',
      flvUrl: flv is String ? flv : '',
      likes: _intOrNull(room['host_likes'] ?? room['likes']),
      userCount: _intOrNull(
        room['userCount'] ??
            room['viewer_count'] ??
            room['viewerCount'] ??
            room['viewers_count'],
      ),
      viewerAvatars: _avatarList(
        room['viewerAvatars'] ?? room['viewer_avatars'],
      ),
    );
  }
}
