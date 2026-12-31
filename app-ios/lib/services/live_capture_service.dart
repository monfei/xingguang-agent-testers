import '../core/api_client.dart';
import '../core/app_config.dart';

class LiveCaptureService {
  LiveCaptureService({ApiClient? api})
      : _api = api ?? ApiClient(baseUrl: AppConfig.apiBaseUrl);

  final ApiClient _api;

  Future<Map<String, dynamic>> parseDouyinShare(
          {required String token, required String input}) =>
      _api.post('/api/v2/parse/douyin-share',
          token: token, body: {'input': input});

  Future<Map<String, dynamic>> fetchQuota(String token) =>
      _api.get('/api/v2/parse/quota', token: token);

  Future<Map<String, dynamic>> startDanmaku(
          {required String token, required String roomId}) =>
      _api.post('/api/v2/danmaku/start',
          token: token, body: {'roomId': roomId});

  Future<void> stopDanmaku({
    required String token,
    String? sessionId,
    String? roomId,
  }) =>
      _api.post('/api/v2/danmaku/stop', token: token, body: {
        if (sessionId != null && sessionId.isNotEmpty) 'sessionId': sessionId,
        if (roomId != null && roomId.isNotEmpty) 'roomId': roomId,
      });
}
