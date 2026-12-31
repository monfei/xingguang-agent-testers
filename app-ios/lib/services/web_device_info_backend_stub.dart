/// Non-web fallback for the browser device info collector.
class WebDeviceInfoBackend {
  WebDeviceInfoBackend._();

  static final WebDeviceInfoBackend instance = WebDeviceInfoBackend._();

  Future<Map<String, dynamic>> collect() async => const <String, dynamic>{};
}
