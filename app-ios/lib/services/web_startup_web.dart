import 'dart:js_interop';

@JS('xgHideStartup')
external void _jsHideStartup();

/// Hides the HTML loading splash once Flutter has painted its first frame.
void hideWebStartup() {
  try {
    _jsHideStartup();
  } catch (_) {
    // Splash cleanup is best-effort.
  }
}
