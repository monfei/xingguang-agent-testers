import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/media_service.dart';
import 'console_widgets.dart';

/// Picks an image from the gallery for console avatars; shows a snack on error.
Future<String?> pickConsoleImage(BuildContext context) async {
  try {
    return await context.read<MediaService>().pickImage();
  } on MediaException catch (e) {
    if (context.mounted) showConsoleSnack(context, e.message);
    return null;
  }
}
