import 'package:flutter/widgets.dart';

/// Non-web placeholders; live HLS/FLV playback on web is handled by
/// `web/xg-live-video.js` through a platform view.
bool preferNativeHlsOnWeb() => false;

bool isWebLiveStreamUrl(String url) => false;

Widget buildWebLiveVideo({
  required String url,
  required bool muted,
  required bool paused,
  required bool pairTrim,
}) {
  return const SizedBox.shrink();
}
