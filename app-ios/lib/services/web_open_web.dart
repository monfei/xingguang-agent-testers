import 'dart:js_interop';

@JS('openUrlInBrowser')
external bool _jsOpenUrlInBrowser(JSString url);

/// Opens an external URL in a new browser tab.
bool openUrlInBrowser(String url) {
  try {
    return _jsOpenUrlInBrowser(url.toJS);
  } catch (_) {
    return false;
  }
}
