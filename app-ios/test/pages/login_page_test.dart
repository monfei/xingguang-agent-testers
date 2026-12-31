import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:xingguangzhilian/app.dart';
import 'package:xingguangzhilian/core/api_client.dart';
import 'package:xingguangzhilian/core/storage.dart';
import 'package:xingguangzhilian/models/room_state.dart';
import 'package:xingguangzhilian/services/auth_service.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/state/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryRoomStore implements RoomStateStore {
  @override
  Future<RoomState?> load() async => null;

  @override
  Future<void> save(RoomState state) async {}
}

AuthService _authWith(MockClient client) =>
    AuthService(api: ApiClient(baseUrl: 'http://example.test', client: client));

http.Response _json(Map<String, dynamic> body, {int status = 200}) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Future<void> _pumpApp(WidgetTester tester, AuthService authService) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('com.liveroom.secure_store'),
    (call) async => null,
  );
  final storage = AppStorage();
  final roomController =
      RoomController(_MemoryRoomStore(), debounce: Duration.zero);
  final session = SessionController(auth: authService, storage: storage);
  await tester.pumpWidget(XingguangApp(
    storage: storage,
    authService: authService,
    roomController: roomController,
    session: session,
  ));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows validation messages for empty and invalid input',
      (tester) async {
    final auth = _authWith(MockClient((_) async => _json({
          'success': false,
          'error': {'code': 'INVALID_CREDENTIALS', 'message': '手机号或密码错误'}
        }, status: 401)));
    await _pumpApp(tester, auth);

    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pump();
    expect(find.text('请输入手机号'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('phoneField')), '123');
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pump();
    expect(find.text('请输入正确的11位手机号'), findsOneWidget);

    await tester.enterText(
        find.byKey(const Key('phoneField')), '13800000000');
    await tester.enterText(find.byKey(const Key('passwordField')), '123');
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pump();
    expect(find.text('密码长度需为 6-64 位'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('shows API error message on failed login', (tester) async {
    final auth = _authWith(MockClient((_) async => _json({
          'success': false,
          'error': {'code': 'INVALID_CREDENTIALS', 'message': '手机号或密码错误'}
        }, status: 401)));
    await _pumpApp(tester, auth);
    await tester.enterText(
        find.byKey(const Key('phoneField')), '13800000000');
    await tester.enterText(
        find.byKey(const Key('passwordField')), 'secret1');
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('手机号或密码错误'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('successful login opens home shell and live room tab', (tester) async {
    final auth = _authWith(MockClient((request) async {
      if (request.url.path == '/api/v2/login') {
        return _json({
          'success': true,
          'data': {
            'token': 'jwt-token',
            'user': {
              'id': 1,
              'phone': '13800000000',
              'nickname': '用户0000',
              'diamonds': 0,
              'createdAt': '2026-12-15'
            }
          }
        });
      }
      return _json({
        'success': false,
        'error': {'code': 'NOT_FOUND', 'message': 'not found'}
      }, status: 404);
    }));
    await _pumpApp(tester, auth);
    await tester.enterText(
        find.byKey(const Key('phoneField')), '13800000000');
    await tester.enterText(
        find.byKey(const Key('passwordField')), 'secret1');
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    // 登录后默认进入主框架的「开始」直播间页面（全屏，无底部栏）。
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('chatInput')), findsOneWidget);
    expect(find.byKey(const Key('mainBottomBar')), findsNothing);
    expect(find.byKey(const Key('anchorNickname')), findsOneWidget);
    expect(find.text('极光之...'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
