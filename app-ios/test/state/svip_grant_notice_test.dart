import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xingguangzhilian/app.dart';
import 'package:xingguangzhilian/core/api_client.dart';
import 'package:xingguangzhilian/core/storage.dart';
import 'package:xingguangzhilian/services/auth_service.dart';
import 'package:xingguangzhilian/state/session_controller.dart';

import '../helpers/test_harness.dart';

class _ServerUser {
  bool isSvip = false;
  String? svipExpiresAt;
}

http.Response _json(Map<String, dynamic> body) => http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Future<SessionController> _login(_ServerUser server) async {
  SharedPreferences.setMockInitialValues({});
  mockSecureStore();
  final auth = AuthService(
    api: ApiClient(
      baseUrl: 'http://example.test',
      client: MockClient((request) async {
        final user = {
          'id': 1,
          'phone': '13800000000',
          'nickname': '测试用户',
          'diamonds': 200000,
          'isSvip': server.isSvip,
          'svipExpiresAt': ?server.svipExpiresAt,
        };
        if (request.url.path.endsWith('/api/v2/login')) {
          return _json({
            'success': true,
            'data': {'token': 'test-token', 'user': user},
          });
        }
        return _json({
          'success': true,
          'data': {'user': user},
        });
      }),
    ),
  );
  final session = SessionController(auth: auth, storage: AppStorage());
  await session.login('13800000000', 'secret1');
  return session;
}

String _futureIso(Duration after) =>
    DateTime.now().add(after).toUtc().toIso8601String();

void main() {
  test('background refresh detects newly granted SVIP and sets notice', () async {
    final server = _ServerUser();
    final session = await _login(server);
    addTearDown(session.dispose);
    expect(session.svipGrantedUntil, isNull);

    final expiry = _futureIso(const Duration(days: 7));
    server.isSvip = true;
    server.svipExpiresAt = expiry;
    await session.refreshUserSilently();

    expect(session.isSvipActive, isTrue);
    expect(session.svipGrantedUntil, expiry);
    expect(session.svipGrantedRenewal, isFalse);

    session.consumeSvipGrantedNotice();
    expect(session.svipGrantedUntil, isNull);

    // 到期时间没变：后续刷新不再重复提示。
    await session.refreshUserSilently();
    expect(session.svipGrantedUntil, isNull);
  });

  test('extended expiry for active SVIP is reported as renewal', () async {
    final server = _ServerUser()
      ..isSvip = true
      ..svipExpiresAt = _futureIso(const Duration(days: 3));
    final session = await _login(server);
    addTearDown(session.dispose);
    expect(session.isSvipActive, isTrue);

    final extended = _futureIso(const Duration(days: 10));
    server.svipExpiresAt = extended;
    await session.refreshUser();

    expect(session.svipGrantedUntil, extended);
    expect(session.svipGrantedRenewal, isTrue);
  });

  test('announceSvipGrant=false (card redemption) does not set notice', () async {
    final server = _ServerUser();
    final session = await _login(server);
    addTearDown(session.dispose);

    server.isSvip = true;
    server.svipExpiresAt = _futureIso(const Duration(days: 7));
    await session.refreshUserSilently(announceSvipGrant: false);

    expect(session.isSvipActive, isTrue);
    expect(session.svipGrantedUntil, isNull);
  });

  test('expired or shorter expiry does not notify', () async {
    final server = _ServerUser();
    final session = await _login(server);
    addTearDown(session.dispose);

    server.isSvip = true;
    server.svipExpiresAt =
        DateTime.now().subtract(const Duration(days: 1)).toUtc().toIso8601String();
    await session.refreshUserSilently();
    expect(session.svipGrantedUntil, isNull);
  });

  testWidgets('shows 会员已开通 dialog on background grant refresh',
      (tester) async {
    configurePhoneView(tester);
    final server = _ServerUser();
    final session = await _login(server);
    addTearDown(session.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<SessionController>.value(
        value: session,
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          home: const Scaffold(body: SvipGrantedDialogHost()),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('会员已开通'), findsNothing);

    server.isSvip = true;
    server.svipExpiresAt = _futureIso(const Duration(days: 7));
    await session.refreshUserSilently();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('会员已开通'), findsOneWidget);
    expect(find.textContaining('SVIP 会员已开通'), findsOneWidget);
    expect(session.svipGrantedUntil, isNull); // 已消费，避免重复弹窗

    await tester.tap(find.byKey(const Key('svipGrantedConfirmButton')));
    await tester.pumpAndSettle();
    expect(find.text('会员已开通'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });
}
