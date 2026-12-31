import 'dart:js_interop';

class WebProofKey {
  const WebProofKey({required this.spkiBase64, required this.deviceId});

  final String spkiBase64;
  final String deviceId;
}

extension type _KeyInfo._(JSObject _) implements JSObject {
  external String get spki;
  external String get deviceId;
}

@JS('xgSecurity.loadOrCreateKey')
external JSPromise<_KeyInfo> _jsLoadOrCreateKey();

@JS('xgSecurity.signCanonical')
external JSPromise<JSString> _jsSignCanonical(JSString canonical);

/// Browser implementation backed by `web/xg-security.js` (WebCrypto P-256 key
/// persisted in IndexedDB). Equivalent in assurance to the Android software key.
class WebSecurityBackend {
  WebSecurityBackend._();

  static final WebSecurityBackend instance = WebSecurityBackend._();

  Future<WebProofKey> loadOrCreateKey() async {
    final info = await _jsLoadOrCreateKey().toDart;
    return WebProofKey(spkiBase64: info.spki, deviceId: info.deviceId);
  }

  Future<String> signCanonical(String canonical) async {
    final signature = await _jsSignCanonical(canonical.toJS).toDart;
    return signature.toDart;
  }
}
