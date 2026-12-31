import 'package:flutter/widgets.dart';

/// Non-web placeholder; the web gift-effect renderer is only built for web.
Widget buildWebGiftEffect({
  required String url,
  required VoidCallback onFinished,
}) {
  return const SizedBox.shrink();
}
