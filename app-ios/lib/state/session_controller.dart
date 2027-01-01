import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../core/storage.dart';
import '../models/user.dart';
import '../services/auth_service.dart';
import '../services/capture_log_service.dart';
import '../services/crash_report_service.dart';
import '../services/device_security_service.dart';

class SessionController extends ChangeNotifier {
  SessionController({required this.auth, required this.storage});

  final AuthService auth;
  final AppStorage storage;

  String? _token;
  User? _user;
  Timer? _svipWatchdog;
  int _sessionGeneration = 0;
  bool _initializing = true;
  // 非会员水印默认隐藏；服务端策略返回开启时再显示。
  bool _watermarkEnabled = false;
  bool _watermarkExempt = false;
  bool _giftTrayDisabled = false;
  String _watermarkText = '开通SVIP去水印-极光之恋APP';
  // 后台开通/续费会员后，刷新用户信息时检测到会员状态变化，记录待展示的
  // 「会员已开通/续费」弹窗提示（到期时间 ISO 与是否续费）。
  String? _svipGrantedUntil;
  bool _svipGrantedRenewal = false;

  String? get token => _token;
  User? get user => _user;
  bool get isLoggedIn => _token != null;
  bool get initializing => _initializing;
  bool get watermarkEnabled => _watermarkEnabled;
  bool get watermarkExempt => _watermarkExempt;
  String get watermarkText => _watermarkText;

  /// 服务端按账号下发的「禁用礼物托盘」开关（如审核账号）：静默生效，
  /// 不弹提示、也不在用户信息里返回。
  bool get giftTrayDisabled => _giftTrayDisabled;
  String? get svipGrantedUntil => _svipGrantedUntil;
  bool get svipGrantedRenewal => _svipGrantedRenewal;

  /// 弹窗已展示：清除待提示标记（不触发重建，避免弹窗循环）。
  void consumeSvipGrantedNotice() {
    _svipGrantedUntil = null;
    _svipGrantedRenewal = false;
  }

  /// 比较刷新前后的会员状态：从非会员变为有效会员（开通）或有效会员到期
  /// 时间被延长（续费）时，记录一次待弹窗提示；账号/状态没变则不提示。
  bool _detectSvipGrant(User? before, User after) {
    if (before == null || before.id == 0 || after.id == 0) return false;
    if (before.id != after.id) return false;
    final newRaw = after.svipExpiresAt;
    if (newRaw == null || newRaw.isEmpty) return false;
    final newExpiry = DateTime.tryParse(newRaw);
    if (newExpiry == null || !newExpiry.isAfter(DateTime.now())) return false;
    final oldRaw = before.svipExpiresAt;
    final oldExpiry = oldRaw == null || oldRaw.isEmpty
        ? null
        : DateTime.tryParse(oldRaw);
    if (oldExpiry != null && oldExpiry.isAtSameMomentAs(newExpiry)) {
      return false;
    }
    final wasActive = oldExpiry != null && oldExpiry.isAfter(DateTime.now());
    if (wasActive && !newExpiry.isAfter(oldExpiry)) {
      return false;
    }
    _svipGrantedUntil = newRaw;
    _svipGrantedRenewal = wasActive;
    return true;
  }

  /// 有效 SVIP 状态：服务端 isSvip 且本地按到期时间二次校验（到期立即失效）。
  bool get isSvipActive {
    final current = _user;
    if (current == null || !current.isSvip) return false;
    final raw = current.svipExpiresAt;
    if (raw == null || raw.isEmpty) return true;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return true;
    return parsed.isAfter(DateTime.now());
  }

  /// Web 端 setTimeout 对超过 32 位毫秒上限（约 24.85 天）的延时会计数溢出，
  /// 因此看门狗单次最多等待 24 小时，到点未到期时再重新计算剩余时间。
  static const Duration maxSvipWatchdogDelay = Duration(hours: 24);

  @visibleForTesting
  static Duration svipWatchdogDelay(Duration remaining) {
    if (remaining <= Duration.zero) return Duration.zero;
    return remaining > maxSvipWatchdogDelay ? maxSvipWatchdogDelay : remaining;
  }

  /// 会员到期看门狗：到点后立刻通知界面掉会员并关闭会员功能，再向服务器
  /// 静默核对一次最新状态（续费后重新计时）。
  void _armSvipWatchdog() {
    _svipWatchdog?.cancel();
    _svipWatchdog = null;
    if (!hasListeners) return;
    final current = _user;
    if (current == null) return;
    final raw = current.svipExpiresAt;
    if (raw == null || raw.isEmpty) return;
    final expiry = DateTime.tryParse(raw);
    if (expiry == null) return;
    final remaining = expiry.difference(DateTime.now());
    if (remaining <= Duration.zero) return;
    final delay = svipWatchdogDelay(remaining);
    _svipWatchdog = Timer(delay + const Duration(seconds: 1), () {
      _svipWatchdog = null;
      final latest = _user;
      if (latest == null) return;
      final latestRaw = latest.svipExpiresAt;
      final latestExpiry = latestRaw == null || latestRaw.isEmpty
          ? null
          : DateTime.tryParse(latestRaw);
      if (latestExpiry != null && latestExpiry.isAfter(DateTime.now())) {
        _armSvipWatchdog();
        return;
      }
      notifyListeners();
      unawaited(refreshUserSilently());
    });
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (_svipWatchdog == null) _armSvipWatchdog();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) {
      _svipWatchdog?.cancel();
      _svipWatchdog = null;
    }
  }

  void _syncCaptureLogToken() {
    CaptureLogService.instance.setToken(_token);
    if (_token != null && _token!.isNotEmpty) {
      // 登录/恢复会话拿到 token 后，把上次原生闪退记录补报服务器。
      unawaited(CrashReportService.instance.reportPendingNativeCrash());
    }
  }

  Future<void> _loadWatermark(String token) async {
    try {
      final data = await auth.watermarkPolicy(token);
      final enabled = data['enabled'];
      if (enabled is bool) _watermarkEnabled = enabled;
      _watermarkExempt = data['exempt'] == true;
      final text = data['text'];
      if (text is String && text.isNotEmpty) _watermarkText = text;
      notifyListeners();
    } catch (_) {
      // Keep the default watermark policy when the endpoint is unavailable.
    }
  }

  Future<void> _loadGiftTrayPolicy(String token) async {
    try {
      final disabled = await auth.giftTrayDisabled(token);
      if (_token != token) return;
      if (_giftTrayDisabled != disabled) {
        _giftTrayDisabled = disabled;
        notifyListeners();
      }
    } catch (_) {
      // 接口不可用时保持当前值（默认 false）。
    }
  }

  Future<void> restore() async {
    _initializing = true;
    final generation = ++_sessionGeneration;
    notifyListeners();
    try {
      final token = await storage.readToken();
      if (token == null || token.isEmpty) {
        return;
      }
      // 有本地缓存账号时先用缓存立即进入首页（避免打开 App 停在启动蓝屏
      // 2-3 秒等网络），再在后台校验设备/刷新用户信息。
      final cached = await storage.readUser();
      if (cached != null) {
        if (_sessionGeneration != generation) return;
        _token = token;
        _user = cached;
        _sessionGeneration++;
        _armSvipWatchdog();
        _syncCaptureLogToken();
        _initializing = false;
        notifyListeners();
        unawaited(_refreshRestoredSession(token, _sessionGeneration));
        return;
      }
      try {
        await auth.ensureDeviceEnrolled(token);
        final user = _keepLocalDiamonds(await auth.userInfo(token));
        if (_sessionGeneration != generation) return;
        _token = token;
        _user = user;
        _sessionGeneration++;
        _armSvipWatchdog();
        _syncCaptureLogToken();
        unawaited(_loadWatermark(token));
        unawaited(_loadGiftTrayPolicy(token));
      } on ApiException catch (e) {
        if (e.statusCode == 401) {
          await storage.clearSession();
        }
      }
    } catch (_) {
      // Startup restore failures leave the app on the login page.
    } finally {
      if (_initializing) {
        _initializing = false;
        notifyListeners();
      }
    }
  }

  /// 后台校验并刷新已缓存登录态；网络失败保留缓存，401 才退出登录。
  Future<void> _refreshRestoredSession(String token, int generation) async {
    try {
      await auth.ensureDeviceEnrolled(token);
      final before = _user;
      final user = _keepLocalDiamonds(await auth.userInfo(token));
      if (_token != token || _sessionGeneration != generation) return;
      _user = user;
      _detectSvipGrant(before, user);
      _armSvipWatchdog();
      await storage.saveSession(token, user);
      if (_token != token || _sessionGeneration != generation) return;
      unawaited(_loadWatermark(token));
      unawaited(_loadGiftTrayPolicy(token));
      notifyListeners();
    } on ApiException catch (e) {
      if (_token != token || _sessionGeneration != generation) return;
      if (e.statusCode == 401) {
        await logout();
      }
    } catch (_) {
      // Offline/transient error: keep cached session and retry next launch.
    }
  }

  Future<void> login(String phone, String password) async {
    final result = await auth.login(phone, password);
    _sessionGeneration++;
    _token = result.token;
    _user = result.user;
    consumeSvipGrantedNotice();
    _armSvipWatchdog();
    _syncCaptureLogToken();
    await storage.saveSession(result.token, result.user);
    notifyListeners();
    unawaited(_loadWatermark(result.token));
    unawaited(_loadGiftTrayPolicy(result.token));
  }

  Future<void> register(
    String phone,
    String password, {
    String? inviteCode,
  }) async {
    final result = await auth.register(phone, password, inviteCode: inviteCode);
    _sessionGeneration++;
    _token = result.token;
    _user = result.user;
    consumeSvipGrantedNotice();
    _armSvipWatchdog();
    _syncCaptureLogToken();
    await storage.saveSession(result.token, result.user);
    notifyListeners();
  }

  /// Applies a server-confirmed diamond balance (e.g. after consume-gift).
  Future<void> applyDiamonds(int diamonds) async {
    final user = _user;
    if (user == null || user.diamonds == diamonds) return;
    final updated = user.copyWith(diamonds: diamonds);
    _user = updated;
    final token = _token;
    if (token != null) {
      await storage.saveSession(token, updated);
    }
    notifyListeners();
  }

  /// 钻石数本地为准：服务器资料刷新只合并昵称/会员等信息，不用服务器
  /// 余额覆盖本地已扣减的钻石（充值/后台改钻时会先 applyDiamonds 再刷新）。
  User _keepLocalDiamonds(User fresh) {
    final local = _user;
    if (local == null) return fresh;
    if (local.id != 0 && fresh.id != 0 && local.id != fresh.id) return fresh;
    if (local.diamonds == fresh.diamonds) return fresh;
    return fresh.copyWith(diamonds: local.diamonds);
  }

  Future<void> refreshUser() async {
    final token = _token;
    if (token == null) return;
    final generation = _sessionGeneration;
    final before = _user;
    final user = _keepLocalDiamonds(await auth.userInfo(token));
    // 请求期间若已退出登录或切换账号，丢弃本次响应，避免“复活”旧会话。
    if (_token != token || _sessionGeneration != generation) return;
    _user = user;
    _detectSvipGrant(before, user);
    _armSvipWatchdog();
    // 会员状态变化后立刻重新拉取水印策略（开通会员自动免水印），无需重启 App。
    unawaited(_loadWatermark(token));
    unawaited(_loadGiftTrayPolicy(token));
    await storage.saveSession(token, user);
    if (_token != token || _sessionGeneration != generation) return;
    notifyListeners();
  }

  /// 静默刷新用户信息（定时/回到前台时调用）；401 时仅对当前会话退出登录，
  /// 网络失败时也通知一次界面以便本地到期判断即时生效。
  /// [announceSvipGrant] 为 true 时检测后台开通/续费并弹窗提示；卡密兑换等
  /// 已有自己成功弹窗的流程传 false 避免重复提示。
  Future<void> refreshUserSilently({bool announceSvipGrant = true}) async {
    final token = _token;
    if (token == null) return;
    final generation = _sessionGeneration;
    try {
      final before = _user;
      final user = _keepLocalDiamonds(await auth.userInfo(token));
      if (_token != token || _sessionGeneration != generation) return;
      _user = user;
      if (announceSvipGrant) _detectSvipGrant(before, user);
      _armSvipWatchdog();
      // 会员状态变化后立刻重新拉取水印策略（如卡密兑换开通会员后即时去水印）。
      unawaited(_loadWatermark(token));
      unawaited(_loadGiftTrayPolicy(token));
      await storage.saveSession(token, user);
      if (_token != token || _sessionGeneration != generation) return;
      notifyListeners();
    } on ApiException catch (e) {
      if (e.statusCode == 401 &&
          _token == token &&
          _sessionGeneration == generation) {
        await logout();
      } else {
        notifyListeners();
      }
    } catch (_) {
      // 网络异常时保留本地缓存状态，但仍通知界面刷新到期状态。
      notifyListeners();
    }
  }

  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    final token = _token;
    if (token == null) {
      throw const ApiException('UNAUTHORIZED', '请先登录');
    }
    final newToken = await auth.changePassword(
      token: token,
      oldPassword: oldPassword,
      newPassword: newPassword,
    );
    _sessionGeneration++;
    _token = newToken;
    _syncCaptureLogToken();
    final user = _user;
    if (user != null) {
      await storage.saveSession(newToken, user);
    } else {
      await storage.saveSession(
        newToken,
        const User(id: 0, phone: '', nickname: ''),
      );
    }
    notifyListeners();
  }

  Future<String> uploadAvatar({required String base64Data}) async {
    final token = _token;
    if (token == null) {
      throw const ApiException('UNAUTHORIZED', '请先登录');
    }
    return auth.uploadAvatar(token: token, base64Data: base64Data);
  }

  Future<void> updateProfile({String? nickname, String? avatar}) async {
    final token = _token;
    if (token == null) {
      throw const ApiException('UNAUTHORIZED', '请先登录');
    }
    final generation = _sessionGeneration;
    final user = _keepLocalDiamonds(
      await auth.updateProfile(
        token: token,
        nickname: nickname,
        avatar: avatar,
      ),
    );
    if (_token != token || _sessionGeneration != generation) return;
    _user = user;
    _armSvipWatchdog();
    await storage.saveSession(token, user);
    if (_token != token || _sessionGeneration != generation) return;
    notifyListeners();
  }

  Future<void> deleteAccount(String password) async {
    final token = _token;
    if (token == null) return;
    await auth.deleteAccount(token, password);
    await logout();
  }

  Future<void> logout() async {
    _sessionGeneration++;
    _svipWatchdog?.cancel();
    _svipWatchdog = null;
    _token = null;
    _user = null;
    _giftTrayDisabled = false;
    consumeSvipGrantedNotice();
    DeviceSecurityService.instance.resetActiveAccount();
    _syncCaptureLogToken();
    await storage.clearSession();
    notifyListeners();
  }

  @override
  void dispose() {
    _svipWatchdog?.cancel();
    _svipWatchdog = null;
    super.dispose();
  }
}
