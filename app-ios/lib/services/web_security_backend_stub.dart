/// Non-web fallback for the browser WebCrypto device-proof backend.
class WebProofKey {
  const WebProofKey({required this.spkiBase64, required this.deviceId});

  final String spkiBase64;
  final String deviceId;
}

class WebSecurityBackend {
  WebSecurityBackend._();

  static final WebSecurityBackend instance = WebSecurityBackend._();

  Future<WebProofKey> loadOrCreateKey() {
    throw UnsupportedError('WebCrypto security backend is only available on web');
  }

  Future<String> signCanonical(String canonical) {
    throw UnsupportedError('WebCrypto security backend is only available on web');
  }
}
