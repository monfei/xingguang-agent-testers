import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/api_client.dart';
import 'core/storage.dart';
import 'services/device_security_service.dart';
import 'services/level_icon_version.dart';
import 'services/auth_service.dart';
import 'services/web_startup_stub.dart'
    if (dart.library.js_interop) 'services/web_startup_web.dart';
import 'state/room_controller.dart';
import 'state/session_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
  ]);
  ApiClient.deviceProofSigner = ({required method, required path, required body}) =>
      DeviceSecurityService.instance
          .signHeaders(method: method, path: path, body: body);
  final storage = AppStorage();
  await storage.purgeLegacyPlaintext();
  final authService = AuthService();
  final roomController = RoomController(SharedPrefsRoomStateStore());
  await roomController.load();
  await LevelIconVersion.load();
  final session = SessionController(auth: authService, storage: storage);
  runApp(
    XingguangApp(
      storage: storage,
      authService: authService,
      roomController: roomController,
      session: session,
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    hideWebStartup();
    // 表情字体体积较大（2.5MB），不放进首屏字体清单，首帧后再后台加载。
    unawaited(_preloadWebEmojiFont());
  });
}

Future<void> _preloadWebEmojiFont() async {
  if (!kIsWeb) return;
  try {
    final loader = FontLoader('Noto Color Emoji')
      ..addFont(rootBundle.load('assets/android/NotoColorEmoji.ttf'));
    await loader.load();
  } catch (_) {
    // 表情字体异步加载失败不影响主流程。
  }
}
