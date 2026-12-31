import '../core/api_client.dart';
import '../core/app_config.dart';
import '../models/membership_plan.dart';
import '../models/gift.dart';

class BenefitsService {
  BenefitsService({ApiClient? api})
      : _api = api ?? ApiClient(baseUrl: AppConfig.apiBaseUrl);

  final ApiClient _api;

  Future<int> setDiamonds({required String token, required int diamonds}) async {
    final data = await _api.post('/api/v2/user/set-diamonds',
        token: token, body: {'diamonds': diamonds});
    return (data['diamonds'] as num?)?.toInt() ?? diamonds;
  }

  Future<Map<String, dynamic>> fetchInviteCode(String token) =>
      _api.get('/api/v2/compat/invite-code', token: token);

  Future<Map<String, dynamic>> verifySvipCard(
          {required String token, required String code}) =>
      _api.post('/api/v2/verify-svip-card',
          token: token, body: {'cardCode': code});

  /// 用户端会员套餐列表（售价）。
  Future<List<MembershipPlan>> fetchMembershipPlans({required String token}) async {
    final data = await _api.get('/api/v2/membership/plans', token: token);
    final raw = data['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => MembershipPlan.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<String> purchaseRedirectUrl(String token, {int? planId}) async {
    final path = planId != null && planId > 0
        ? '/api/v2/user/purchase-redirect-url?planId=$planId'
        : '/api/v2/user/purchase-redirect-url';
    final data = await _api.get(path, token: token);
    return data['url'] as String? ?? '';
  }

  Future<String> partnerContactQr(String token) async {
    final data = await _api.get('/api/v2/user/partner-contact-qr', token: token);
    return data['url'] as String? ?? '';
  }

  Future<ConsumeReceipt> consumeGift({
    required String token,
    required String giftName,
    required int unitPrice,
    required int count,
    required String requestId,
  }) async {
    final data = await _api.post('/api/v2/consume-gift', token: token, body: {
      'gift_name': giftName,
      'unit_price': unitPrice,
      'count': count,
      'request_id': requestId,
    });
    if (data['outcome'] != 'succeeded' || data['request_id'] != requestId) {
      throw const ApiException('RECEIPT_INCOMPLETE', '送礼结果待确认，请稍后重试');
    }
    return ConsumeReceipt.fromJson(data);
  }

  /// Looks up an earlier consume-gift receipt by request id (回执核对).
  Future<ConsumeReceipt?> lookupConsumeGift({
    required String token,
    required String giftName,
    required int unitPrice,
    required int count,
    required String requestId,
  }) async {
    final data = await _api.post('/api/v2/consume-gift', token: token, body: {
      'gift_name': giftName,
      'unit_price': unitPrice,
      'count': count,
      'request_id': requestId,
      'lookup_only': true,
    });
    if (data['outcome'] == 'succeeded') {
      return ConsumeReceipt.fromJson(data);
    }
    if (data['outcome'] == 'missing') return null;
    throw const ApiException('RECEIPT_INCOMPLETE', '回执不完整，请刷新余额');
  }

  /// Resolves the effect video URL for a gift from the rebuild server.
  Future<String> fetchGiftVideo({
    required String token,
    required String giftName,
    String? category,
  }) async {
    final data = await _api.post('/api/v2/resource/gift-video',
        token: token,
        body: {
          'gift_name': giftName,
          if (category != null && category.isNotEmpty) 'category': category,
        });
    final url = (data['primary_url'] ?? data['backup_url_1'] ?? '') as String;
    if (url.isEmpty) {
      throw const ApiException('RESOURCE_NOT_FOUND', '该礼物没有特效视频');
    }
    return url;
  }
}
