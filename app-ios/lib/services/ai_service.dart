import '../core/api_client.dart';
import '../core/app_config.dart';

class AiService {
  AiService({ApiClient? api})
      : _api = api ?? ApiClient(baseUrl: AppConfig.apiBaseUrl);

  final ApiClient _api;

  Future<String> chat({
    required String token,
    required String message,
    List<Map<String, String>> history = const [],
  }) async {
    final data = await _api.post('/api/ai/chat', token: token, body: {
      'message': message,
      'history': history,
    });
    return data['reply'] as String? ?? '';
  }
}
