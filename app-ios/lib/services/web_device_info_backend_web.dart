import 'dart:convert';
import 'dart:js_interop';

@JS('xgSecurity.collectDeviceInfo')
external JSPromise<JSString> _jsCollectDeviceInfo();

/// Browser device info collector backed by `web/xg-security.js`.
class WebDeviceInfoBackend {
  WebDeviceInfoBackend._();

  static final WebDeviceInfoBackend instance = WebDeviceInfoBackend._();

  Future<Map<String, dynamic>> collect() async {
    final raw = (await _jsCollectDeviceInfo().toDart).toDart;
    final decoded = jsonDecode(raw);
    if (decoded is Map) {
      return decoded.map((key, value) => MapEntry(key.toString(), value));
    }
    return <String, dynamic>{};
  }
}
