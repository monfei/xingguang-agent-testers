import '../core/api_client.dart';
import '../core/app_config.dart';
import '../models/user.dart';
import 'device_info_service.dart';
import 'device_security_service.dart';

class AuthResult {
  final String token;
  final User user;

  const AuthResult({required this.token, required this.user});
}

class AuthService {
  AuthService({ApiClient? api})
    : _api = api ?? ApiClient(baseUrl: AppConfig.apiBaseUrl);

  final ApiClient _api;

  Future<void> _prepareDevice() async {
    if (DeviceSecurityService.instance.isAndroid) {
      try {
        await DeviceSecurityService.instance.load();
      } catch (_) {
        // Device storage may be unavailable; login continues without it.
      }
    }
  }

  Future<void> _enrollDevice(String token, {bool strict = false}) async {
    if (!DeviceSecurityService.instance.supportsDeviceProof) return;
    try {
      final installed = await DeviceSecurityService.instance.ensureEnrolled(
        token: token,
        api: _api,
        throwOnFailure: strict,
      );
      if (strict && (installed == null || installed.isEmpty)) {
        throw const ApiException('CLIENT_PROOF_INVALID', '设备安全认证失败，请重试');
      }
    } on ApiException {
      if (strict) rethrow;
    } catch (_) {
      if (strict) {
        throw const ApiException('CLIENT_PROOF_INVALID', '设备安全认证失败，请重试');
      }
    }
  }

  /// 启动恢复登录态时确保当前设备已完成安全认证注册。
  Future<void> ensureDeviceEnrolled(String token) => _enrollDevice(token);

  Future<AuthResult> login(String phone, String password) async {
    DeviceSecurityService.instance.resetActiveAccount();
    await _prepareDevice();
    final data = await _api.post(
      '/api/v2/login',
      body: {'phone': phone, 'password': password},
    );
    final result = _parseAuth(data);
    // 设备安全认证只在登录时检查：认证不通过直接让登录失败（抛出 API 错误，
    // 不保存登录态），不再等到送礼等后续操作才报设备认证失败。
    await _enrollDevice(result.token, strict: true);
    return result;
  }

  Future<AuthResult> register(
    String phone,
    String password, {
    String? inviteCode,
  }) async {
    DeviceSecurityService.instance.resetActiveAccount();
    await _prepareDevice();
    final deviceInfo = await DeviceInfoService.collect();
    final data = await _api.post(
      '/api/register',
      body: {
        'phone': phone,
        'password': password,
        'inviteCode': (inviteCode ?? '').trim(),
        'deviceInfo': deviceInfo,
      },
    );
    final result = _parseAuth(data);
    await _enrollDevice(result.token, strict: true);
    return result;
  }

  Future<Map<String, dynamic>> watermarkPolicy(String token) async =>
      _api.get('/api/v2/app/watermark-policy', token: token);

  Future<bool> giftTrayDisabled(String token) async {
    final data = await _api.get('/api/v2/gift-tray-policy', token: token);
    return data['disabled'] == true;
  }

  Future<User> userInfo(String token) async {
    final data = await _api.get('/api/v2/user-info', token: token);
    final user = data['user'];
    return User.fromJson(user is Map ? user.cast<String, dynamic>() : {});
  }

  /// Changes the password for a logged-in user. Returns a fresh token because
  /// the server invalidates older tokens after a password change.
  Future<String> changePassword({
    required String token,
    required String oldPassword,
    required String newPassword,
  }) async {
    final data = await _api.post(
      '/api/v2/change-password',
      token: token,
      body: {'oldPassword': oldPassword, 'newPassword': newPassword},
    );
    final newToken = data['token'];
    if (newToken is! String || newToken.isEmpty) {
      throw const ApiException('BAD_RESPONSE', '服务返回数据异常');
    }
    return newToken;
  }

  /// 修改用户名/头像（头像地址需先通过 [uploadAvatar] 上传）。
  Future<User> updateProfile({
    required String token,
    String? nickname,
    String? avatar,
  }) async {
    final data = await _api.post(
      '/api/v2/user/profile',
      token: token,
      body: {'nickname': ?nickname, 'avatar': ?avatar},
    );
    final user = data['user'];
    return User.fromJson(user is Map ? user.cast<String, dynamic>() : {});
  }

  Future<String> uploadAvatar({
    required String token,
    required String base64Data,
  }) async {
    final data = await _api.post(
      '/api/v2/chat/upload',
      token: token,
      body: {'data': base64Data},
    );
    final url = data['url'];
    if (url is! String || url.isEmpty) {
      throw const ApiException('BAD_RESPONSE', '服务返回数据异常');
    }
    return url;
  }

  Future<void> deleteAccount(String token, String password) async {
    await _api.post(
      '/api/v2/account/delete',
      token: token,
      body: {'password': password},
    );
  }

  AuthResult _parseAuth(Map<String, dynamic> data) {
    final token = data['token'];
    if (token is! String || token.isEmpty) {
      throw const ApiException('BAD_RESPONSE', '服务返回数据异常');
    }
    final user = data['user'];
    return AuthResult(
      token: token,
      user: User.fromJson(user is Map ? user.cast<String, dynamic>() : {}),
    );
  }
}
