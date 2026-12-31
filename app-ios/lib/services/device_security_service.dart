import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import '../core/api_client.dart';
import '../core/storage.dart';
import 'device_info_service.dart';
import 'web_security_backend_stub.dart'
    if (dart.library.js_interop) 'web_security_backend_web.dart';

/// Device security (original `client-security` protocol): P-256 Android
/// Keystore enrollment + per-request proof headers.
class DeviceSecurityService {
  DeviceSecurityService._();

  static final DeviceSecurityService instance = DeviceSecurityService._();

  static const MethodChannel channel = MethodChannel(
    'com.liveroom.client_security',
  );
  static const _kInstallation = 'dev_installation_id';
  static const _kDeviceId = 'dev_device_id';
  static const _kProofType = 'dev_proof_type';
  static const _kWebKeySpki = 'dev_web_key_spki';

  String? _installationId;
  String? _deviceId;
  String? _proofType;
  String? _accountKey;
  bool _loaded = false;

  String? get installationId => _installationId;
  String? get proofType => _proofType;

  bool get isAndroid => !kIsWeb && Platform.isAndroid;
  bool get isWeb => kIsWeb;
  bool get supportsDeviceProof => isAndroid || kIsWeb;

  static String enrollmentCanonical({
    required String challengeId,
    required String attestationChallenge,
    required String deviceId,
    required String platform,
    required String proofType,
    required String publicKeySpki,
  }) => [
    'enrollment:v1',
    challengeId,
    attestationChallenge,
    deviceId,
    platform,
    proofType,
    publicKeySpki,
  ].join('\n');

  static String requestCanonical({
    required String method,
    required String path,
    required String timestamp,
    required String nonce,
    required String bodySha256,
    required String installationId,
  }) => [
    'request:v2',
    method.toUpperCase(),
    path,
    timestamp,
    nonce,
    bodySha256,
    installationId,
  ].join('\n');

  static String nonce() {
    final random = Random.secure();
    final bytes = List<int>.generate(12, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// Reads the `sub` claim from a user JWT without verifying it. The server
  /// still verifies the token; this only keys browser-side installation state
  /// per account so a shared browser does not reuse another user's device id.
  static String? tokenSubject(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final decoded = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (decoded is Map && decoded['sub'] != null) {
        final sub = '${decoded['sub']}'.trim();
        return sub.isEmpty ? null : sub;
      }
    } catch (_) {
      // Malformed token payload; caller falls back to no enrollment.
    }
    return null;
  }

  Future<void> load() async {
    if (_loaded) return;
    if (isWeb) {
      // Web installation state is per-account and loaded during enrollment.
      _loaded = true;
      return;
    }
    // 安卓设备安装 ID / 认证类型改为按账号分键存储（见 ensureEnrolled），
    // 这里只加载不区分账号的设备 ID；切换账号时不会复用旧账号的安装 ID。
    _deviceId = await SecureStore.read(_kDeviceId);
    _loaded = true;
  }

  /// 退出/切换账号时清除内存中当前账号的设备认证状态，避免把旧账号的
  /// installation_id / keyScope 用到新账号请求上。
  void resetActiveAccount() {
    _accountKey = null;
    _installationId = null;
    _proofType = null;
  }

  Future<String> _ensureDeviceId() async {
    await load();
    final existing = _deviceId;
    if (existing != null && existing.isNotEmpty) return existing;
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    final id =
        'android-${bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
    _deviceId = id;
    await SecureStore.write(_kDeviceId, id);
    return id;
  }

  /// Returns (generating if needed) the persistent app install id used for
  /// registration device fingerprinting. Android only.
  Future<String?> ensureDeviceId() async {
    if (!isAndroid) return null;
    await load();
    return _ensureDeviceId();
  }

  Future<String?> _signingCertSha256() async {
    try {
      final value = await channel.invokeMethod<String>('getSigningCertSha256');
      if (value == null) return null;
      final normalized = value.trim().toLowerCase();
      return RegExp(r'^[0-9a-f]{64}$').hasMatch(normalized) ? normalized : null;
    } catch (_) {
      return null;
    }
  }

  /// Registers this device with the server after login. Returns the
  /// installation id or null when unavailable (non-Android / no plugin).
  /// 安卓端按账号独立保存安装 ID，并使用该账号独立的 Keystore 密钥别名；
  /// 每次登录/启动都会用当前账号的安装记录刷新公钥，确保切换账号
  /// （如 A -> B -> A）后设备证明仍然有效。
  Future<String?> ensureEnrolled({
    required String token,
    required ApiClient api,
    bool throwOnFailure = false,
  }) async {
    if (isWeb) {
      return _ensureWebEnrolled(
        token: token,
        api: api,
        throwOnFailure: throwOnFailure,
      );
    }
    if (!isAndroid) return null;
    await load();
    final userId = tokenSubject(token);
    if (userId == null || userId.isEmpty) return null;
    _accountKey = userId;
    final suffix = '_u$userId';
    final installationKey = '$_kInstallation$suffix';
    final proofKey = '$_kProofType$suffix';
    final storedInstallation = await SecureStore.read(installationKey);
    final storedProof = await SecureStore.read(proofKey);
    final legacyInstallation = await SecureStore.read(_kInstallation);
    final String? candidate;
    final bool storedIsEmpty =
        storedInstallation == null || storedInstallation.isEmpty;
    if (!storedIsEmpty) {
      candidate = storedInstallation;
    } else if (legacyInstallation != null && legacyInstallation.isNotEmpty) {
      candidate = legacyInstallation;
    } else {
      candidate = null;
    }
    try {
      final deviceId = await _ensureDeviceId();
      final challengeResp = await api.post(
        '/api/v2/client-security/android/challenges',
        body: {'device_id': deviceId, 'platform': 'android'},
      );
      final challengeId = challengeResp['challenge_id'] as String?;
      final challengeB64 = challengeResp['attestation_challenge'] as String?;
      if (challengeId == null || challengeB64 == null) return null;
      final challengeBytes = base64Decode(challengeB64);

      Map<dynamic, dynamic>? keyInfo;
      String proofType;
      try {
        keyInfo = await channel.invokeMapMethod<dynamic, dynamic>(
          'createMediaEnrollmentKey',
          {
            'attestationChallenge': Uint8List.fromList(challengeBytes),
            'keyScope': userId,
          },
        );
        proofType = 'android-p256';
      } on PlatformException {
        keyInfo = await channel.invokeMapMethod<dynamic, dynamic>(
          'createMediaSoftwareEnrollmentKey',
          {'keyScope': userId},
        );
        proofType = 'android-software-p256';
      }
      Future<String?> signingProof(String type, String spki) {
        final canonical = enrollmentCanonical(
          challengeId: challengeId,
          attestationChallenge: challengeB64,
          deviceId: deviceId,
          platform: 'android',
          proofType: type,
          publicKeySpki: spki,
        );
        return channel.invokeMethod<String>('createMediaRequestProof', {
          'canonicalBytes': Uint8List.fromList(utf8.encode(canonical)),
          'proofType': type,
          'keyScope': userId,
        });
      }

      var publicKeySpki = keyInfo?['publicKeySpki'] as String?;
      if (publicKeySpki == null) return null;
      var signature = await signingProof(proofType, publicKeySpki);
      if (signature == null) return null;
      final rawChain = keyInfo?['certificateChain'];
      var chain = rawChain is List
          ? rawChain.whereType<String>().toList(growable: false)
          : const <String>[];
      var hardwareBacked = keyInfo?['hardwareBacked'] == true;
      final apkCertSha256 = await _signingCertSha256();
      Map<String, dynamic>? deviceInfo;
      try {
        deviceInfo = await DeviceInfoService.collect();
      } catch (_) {
        deviceInfo = null;
      }
      Future<Map<String, dynamic>> enroll([String? requestedId]) => api.post(
        '/api/v2/client-security/android/enrollments',
        token: token,
        body: {
          'challenge_id': challengeId,
          'device_id': deviceId,
          'device_name': 'Android',
          'platform': 'android',
          'proof_type': proofType,
          'public_key_spki': publicKeySpki,
          'certificate_chain': chain,
          'hardware_backed': hardwareBacked,
          'challenge_signature': signature,
          'apk_certificate_sha256': ?apkCertSha256,
          'deviceInfo': ?deviceInfo,
          if (requestedId != null && requestedId.isNotEmpty)
            'installation_id': requestedId,
        },
      );
      Future<Map<String, dynamic>> enrollWithFallback() async {
        try {
          return await enroll(candidate);
        } on ApiException catch (e) {
          if (candidate != null &&
              candidate.isNotEmpty &&
              e.code == 'INSTALLATION_MISMATCH') {
            // 旧版全局键可能属于另一个账号：改用当前账号重新注册安装记录。
            return enroll();
          }
          if (e.code == 'ANDROID_CERTIFICATE_INVALID' &&
              proofType == 'android-p256') {
            // 服务端硬件证书链校验未通过时降级为软件证明，避免原生设备被锁在登录外。
            final softwareInfo = await channel
                .invokeMapMethod<dynamic, dynamic>(
                  'createMediaSoftwareEnrollmentKey',
                  {'keyScope': userId},
                );
            final softwareSpki = softwareInfo?['publicKeySpki'] as String?;
            if (softwareSpki == null) rethrow;
            final softwareSignature = await signingProof(
              'android-software-p256',
              softwareSpki,
            );
            if (softwareSignature == null) rethrow;
            keyInfo = softwareInfo;
            proofType = 'android-software-p256';
            publicKeySpki = softwareSpki;
            signature = softwareSignature;
            chain = const <String>[];
            hardwareBacked = false;
            return enroll(candidate);
          }
          rethrow;
        }
      }

      final resp = await enrollWithFallback();
      final installationId = resp['installation_id'] as String?;
      if (installationId == null || installationId.isEmpty) return null;
      _installationId = installationId;
      _proofType = proofType;
      await SecureStore.write(installationKey, installationId);
      await SecureStore.write(proofKey, proofType);
      if (storedIsEmpty &&
          legacyInstallation != null &&
          legacyInstallation == candidate &&
          legacyInstallation == installationId) {
        // 旧版单账号键已成功迁移到当前账号。
        await SecureStore.remove(_kInstallation);
        await SecureStore.remove(_kProofType);
      }
      return installationId;
    } on MissingPluginException {
      _installationId = storedInstallation;
      _proofType = storedProof;
      if (throwOnFailure) {
        throw const ApiException('CLIENT_PROOF_INVALID', '设备安全认证失败，请重试');
      }
      return null;
    } on ApiException {
      _installationId = storedInstallation;
      _proofType = storedProof;
      if (throwOnFailure) rethrow;
      return null;
    } catch (_) {
      _installationId = storedInstallation;
      _proofType = storedProof;
      if (throwOnFailure) {
        throw const ApiException('CLIENT_PROOF_INVALID', '设备安全认证失败，请重试');
      }
      return null;
    }
  }

  /// Web enrollment: a WebCrypto P-256 key persisted in IndexedDB signs the
  /// enrollment challenge, then per-request proofs use the `web-p256` type.
  Future<String?> _ensureWebEnrolled({
    required String token,
    required ApiClient api,
    bool throwOnFailure = false,
  }) async {
    await load();
    try {
      final userId = tokenSubject(token);
      if (userId == null || userId.isEmpty) return null;
      _accountKey = userId;
      final suffix = '_u$userId';
      final installationKey = '$_kInstallation$suffix';
      final proofKey = '$_kProofType$suffix';
      final spkiKey = '$_kWebKeySpki$suffix';
      final key = await WebSecurityBackend.instance.loadOrCreateKey();
      final storedInstallation = await SecureStore.read(installationKey);
      final storedSpki = await SecureStore.read(spkiKey);
      final storedProof = await SecureStore.read(proofKey);
      _installationId = storedInstallation;
      _proofType = storedProof;
      final existing = storedInstallation;
      if (existing != null &&
          existing.isNotEmpty &&
          storedSpki == key.spkiBase64) {
        return existing;
      }
      final challengeResp = await api.post(
        '/api/v2/client-security/android/challenges',
        body: {'device_id': key.deviceId, 'platform': 'web'},
      );
      final challengeId = challengeResp['challenge_id'] as String?;
      final challengeB64 = challengeResp['attestation_challenge'] as String?;
      if (challengeId == null || challengeB64 == null) return null;
      const proofType = 'web-p256';
      final canonical = enrollmentCanonical(
        challengeId: challengeId,
        attestationChallenge: challengeB64,
        deviceId: key.deviceId,
        platform: 'web',
        proofType: proofType,
        publicKeySpki: key.spkiBase64,
      );
      final signature = await WebSecurityBackend.instance.signCanonical(
        canonical,
      );
      Map<String, dynamic>? deviceInfo;
      try {
        deviceInfo = await DeviceInfoService.collect();
      } catch (_) {
        deviceInfo = null;
      }
      final resp = await api.post(
        '/api/v2/client-security/android/enrollments',
        token: token,
        body: {
          'challenge_id': challengeId,
          'device_id': key.deviceId,
          'device_name': 'Web Browser',
          'platform': 'web',
          'proof_type': proofType,
          'public_key_spki': key.spkiBase64,
          'certificate_chain': <String>[],
          'hardware_backed': false,
          'challenge_signature': signature,
          'deviceInfo': ?deviceInfo,
          if (existing != null && existing.isNotEmpty)
            'installation_id': existing,
        },
      );
      final installationId = resp['installation_id'] as String?;
      if (installationId == null || installationId.isEmpty) return null;
      _installationId = installationId;
      _proofType = proofType;
      await SecureStore.write(installationKey, installationId);
      await SecureStore.write(proofKey, proofType);
      await SecureStore.write(spkiKey, key.spkiBase64);
      return installationId;
    } on ApiException {
      if (throwOnFailure) rethrow;
      return null;
    } catch (_) {
      if (throwOnFailure) {
        throw const ApiException('CLIENT_PROOF_INVALID', '设备安全认证失败，请重试');
      }
      return null;
    }
  }

  Future<Map<String, String>> _signWebHeaders({
    required String method,
    required String path,
    required String body,
  }) async {
    await load();
    final installationId = _installationId;
    if (installationId == null || installationId.isEmpty) return const {};
    try {
      final timestamp = (DateTime.now().millisecondsSinceEpoch ~/ 1000)
          .toString();
      final reqNonce = nonce();
      final bodySha = sha256Hex(utf8.encode(body));
      final canonical = requestCanonical(
        method: method,
        path: path,
        timestamp: timestamp,
        nonce: reqNonce,
        bodySha256: bodySha,
        installationId: installationId,
      );
      final proof = await WebSecurityBackend.instance.signCanonical(canonical);
      if (proof.isEmpty) return const {};
      return {
        'X-Client-Security-Version': '2',
        'X-Installation-Id': installationId,
        'X-Request-Timestamp': timestamp,
        'X-Request-Nonce': reqNonce,
        'X-Body-SHA256': bodySha,
        'X-Device-Proof-Type': _proofType ?? 'web-p256',
        'X-Device-Proof': proof,
      };
    } catch (_) {
      return const {};
    }
  }

  /// Builds the signed X-Client-Security-* headers for one request.
  Future<Map<String, String>> signHeaders({
    required String method,
    required String path,
    required String body,
  }) async {
    if (isWeb) {
      return _signWebHeaders(method: method, path: path, body: body);
    }
    if (!isAndroid) return const {};
    await load();
    final installationId = _installationId;
    if (installationId == null || installationId.isEmpty) return const {};
    final proofType = _proofType ?? 'android-p256';
    try {
      final timestamp = (DateTime.now().millisecondsSinceEpoch ~/ 1000)
          .toString();
      final reqNonce = nonce();
      final bodySha = sha256Hex(utf8.encode(body));
      final canonical = requestCanonical(
        method: method,
        path: path,
        timestamp: timestamp,
        nonce: reqNonce,
        bodySha256: bodySha,
        installationId: installationId,
      );
      final proof = await channel.invokeMethod<String>(
        'createMediaRequestProof',
        {
          'canonicalBytes': Uint8List.fromList(utf8.encode(canonical)),
          'proofType': proofType,
          'keyScope': _accountKey ?? '',
        },
      );
      if (proof == null) return const {};
      return {
        'X-Client-Security-Version': '2',
        'X-Installation-Id': installationId,
        'X-Request-Timestamp': timestamp,
        'X-Request-Nonce': reqNonce,
        'X-Body-SHA256': bodySha,
        'X-Device-Proof-Type': proofType,
        'X-Device-Proof': proof,
      };
    } on MissingPluginException {
      return const {};
    } catch (_) {
      return const {};
    }
  }

  static const List<int> _k = [
    0x428a2f98,
    0x71374491,
    0xb5c0fbcf,
    0xe9b5dba5,
    0x3956c25b,
    0x59f111f1,
    0x923f82a4,
    0xab1c5ed5,
    0xd807aa98,
    0x12835b01,
    0x243185be,
    0x550c7dc3,
    0x72be5d74,
    0x80deb1fe,
    0x9bdc06a7,
    0xc19bf174,
    0xe49b69c1,
    0xefbe4786,
    0x0fc19dc6,
    0x240ca1cc,
    0x2de92c6f,
    0x4a7484aa,
    0x5cb0a9dc,
    0x76f988da,
    0x983e5152,
    0xa831c66d,
    0xb00327c8,
    0xbf597fc7,
    0xc6e00bf3,
    0xd5a79147,
    0x06ca6351,
    0x14292967,
    0x27b70a85,
    0x2e1b2138,
    0x4d2c6dfc,
    0x53380d13,
    0x650a7354,
    0x766a0abb,
    0x81c2c92e,
    0x92722c85,
    0xa2bfe8a1,
    0xa81a664b,
    0xc24b8b70,
    0xc76c51a3,
    0xd192e819,
    0xd6990624,
    0xf40e3585,
    0x106aa070,
    0x19a4c116,
    0x1e376c08,
    0x2748774c,
    0x34b0bcb5,
    0x391c0cb3,
    0x4ed8aa4a,
    0x5b9cca4f,
    0x682e6ff3,
    0x748f82ee,
    0x78a5636f,
    0x84c87814,
    0x8cc70208,
    0x90befffa,
    0xa4506ceb,
    0xbef9a3f7,
    0xc67178f2,
  ];

  static String sha256Hex(List<int> data) {
    final msg = <int>[...data, 0x80];
    while (msg.length % 64 != 56) {
      msg.add(0);
    }
    final bitLen = data.length * 8;
    for (var i = 7; i >= 0; i--) {
      msg.add((bitLen >> (i * 8)) & 0xff);
    }
    var h0 = 0x6a09e667, h1 = 0xbb67ae85, h2 = 0x3c6ef372, h3 = 0xa54ff53a;
    var h4 = 0x510e527f, h5 = 0x9b05688c, h6 = 0x1f83d9ab, h7 = 0x5be0cd19;
    int rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xffffffff;
    for (var off = 0; off < msg.length; off += 64) {
      final w = List<int>.filled(64, 0);
      for (var i = 0; i < 16; i++) {
        final j = off + i * 4;
        w[i] =
            ((msg[j] << 24) |
                (msg[j + 1] << 16) |
                (msg[j + 2] << 8) |
                msg[j + 3]) &
            0xffffffff;
      }
      for (var i = 16; i < 64; i++) {
        final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
        final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }
      var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
      for (var i = 0; i < 64; i++) {
        final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
        final ch = (e & f) ^ ((~e) & g);
        final t1 = (h + s1 + ch + _k[i] + w[i]) & 0xffffffff;
        final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final t2 = (s0 + maj) & 0xffffffff;
        h = g;
        g = f;
        f = e;
        e = (d + t1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (t1 + t2) & 0xffffffff;
      }
      h0 = (h0 + a) & 0xffffffff;
      h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff;
      h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff;
      h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff;
      h7 = (h7 + h) & 0xffffffff;
    }
    final out = [h0, h1, h2, h3, h4, h5, h6, h7];
    return out.map((v) => v.toRadixString(16).padLeft(8, '0')).join();
  }
}
