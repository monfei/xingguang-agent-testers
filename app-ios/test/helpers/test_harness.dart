import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:xingguangzhilian/core/api_client.dart';
import 'package:xingguangzhilian/core/app_route_observer.dart';
import 'package:xingguangzhilian/core/storage.dart';
import 'package:xingguangzhilian/core/theme.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/models/room_state.dart';
import 'package:xingguangzhilian/services/ai_service.dart';
import 'package:xingguangzhilian/services/auth_service.dart';
import 'package:xingguangzhilian/services/agent_service.dart';
import 'package:xingguangzhilian/services/benefits_service.dart';
import 'package:xingguangzhilian/services/chat_realtime_service.dart';
import 'package:xingguangzhilian/services/chat_service.dart';
import 'package:xingguangzhilian/services/feedback_service.dart';
import 'package:xingguangzhilian/services/gift_catalog_service.dart';
import 'package:xingguangzhilian/services/gift_controller.dart';
import 'package:xingguangzhilian/services/live_capture_service.dart';
import 'package:xingguangzhilian/services/wallpaper_service.dart';
import 'package:xingguangzhilian/services/realtime_danmaku_service.dart';
import 'package:xingguangzhilian/services/icon_channel.dart';
import 'package:xingguangzhilian/services/media_service.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/state/session_controller.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemoryRoomStore implements RoomStateStore {
  RoomState? stored;

  @override
  Future<RoomState?> load() async => stored;

  @override
  Future<void> save(RoomState state) async {
    stored = state;
  }
}

class FakeMediaService extends MediaService {
  FakeMediaService({this.nextImagePath, this.bytes});

  String? nextImagePath;
  Uint8List? bytes;

  @override
  Future<String?> pickImage() async => nextImagePath;

  @override
  Future<String?> pickAvatarImage() async => nextImagePath;

  @override
  Future<String> saveImageBytes(Uint8List bytes, {String ext = 'png'}) async {
    return '/tmp/avatar.$ext';
  }

  @override
  Future<String?> pickVideo() async => null;

  @override
  Future<String?> pickMedia() async => null;

  @override
  Future<Uint8List> readBytes(String path) async {
    return bytes ?? Uint8List.fromList(utf8.encode('fake-image'));
  }
}

class FakeIconChannel extends IconChannel {
  const FakeIconChannel({this.current = AppIconVariant.defaultIcon});

  final AppIconVariant current;

  @override
  Future<AppIconVariant> getCurrentAppIcon() async => current;

  @override
  Future<void> setAppIcon(AppIconVariant variant) async {}
}

class FakeIconChannelRecorder extends IconChannel {
  FakeIconChannelRecorder();

  final List<AppIconVariant> calls = [];

  @override
  Future<AppIconVariant> getCurrentAppIcon() async => AppIconVariant.defaultIcon;

  @override
  Future<void> setAppIcon(AppIconVariant variant) async {
    calls.add(variant);
  }
}

void configurePhoneView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void mockSecureStore() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('com.liveroom.secure_store'),
    (call) async => null,
  );
}

Widget buildTestApp({
  required Widget home,
  required RoomController controller,
  IconChannel? iconChannel,
  BenefitsService? benefits,
  ChatService? chatService,
  AgentService? agentService,
  FeedbackService? feedback,
  GiftController? giftController,
  SessionController? session,
  WallpaperService? wallpaperService,
  LiveCaptureService? captureService,
  MediaService? mediaService,
}) {
  SharedPreferences.setMockInitialValues({});
  mockSecureStore();
  final storage = AppStorage();
  final auth = AuthService(
    api: ApiClient(
      baseUrl: 'http://example.test',
      client: MockClient((_) async => http.Response(
          jsonEncode({
            'success': false,
            'error': {'code': 'NOT_FOUND', 'message': 'not found'}
          }),
          404)),
    ),
  );
  final sessionController =
      session ?? SessionController(auth: auth, storage: storage);
  final benefitsService = benefits ?? BenefitsService();
  final feedbackService = feedback ?? FeedbackService();
  return MultiProvider(
    providers: [
      Provider<AppStorage>.value(value: storage),
      Provider<AuthService>.value(value: auth),
      Provider<BenefitsService>.value(value: benefitsService),
      Provider<ChatService>.value(value: chatService ?? ChatService()),
      Provider<AgentService>.value(value: agentService ?? AgentService()),
      Provider<FeedbackService>.value(value: feedbackService),
      Provider<GiftCatalogService>(create: (_) => GiftCatalogService()),
      Provider<LiveCaptureService>.value(
        value: captureService ?? LiveCaptureService(),
      ),
      Provider<WallpaperService>.value(
        value: wallpaperService ?? WallpaperService(),
      ),
      Provider<AiService>(create: (_) => AiService()),
      ChangeNotifierProvider<RealtimeDanmakuService>(
        create: (_) => RealtimeDanmakuService(),
      ),
      ChangeNotifierProvider<ChatRealtimeService>(
        create: (_) => ChatRealtimeService(),
      ),
      Provider<MediaService>.value(value: mediaService ?? FakeMediaService()),
      Provider<IconChannel>.value(value: iconChannel ?? FakeIconChannel()),
      ChangeNotifierProvider<RoomController>.value(value: controller),
      ChangeNotifierProvider<SessionController>.value(value: sessionController),
      if (giftController != null)
        ChangeNotifierProvider<GiftController>.value(value: giftController)
      else
        ChangeNotifierProvider<GiftController>(
          create: (context) => GiftController(
            session: context.read<SessionController>(),
            benefits: context.read<BenefitsService>(),
            catalogService: context.read<GiftCatalogService>(),
          )..init(),
        ),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      navigatorObservers: [appRouteObserver],
      home: home,
    ),
  );
}
