import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
        if (request.url.path.endsWith('/api/v2/app/watermark-policy')) {
          return _json({
            'success': true,
            'data': {
              'enabled': true,
              'text': '开通SVIP去水印-极光之恋APP',
              'exempt': server.isSvip,
              'member': server.isSvip,
            },
          });
        }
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
  // 等待 login 后不等待的 _loadWatermark 完成。
  await Future<void>.delayed(Duration.zero);
  return session;
}

/// 刷新后水印策略是 unawaited 拉取的，多让出几轮事件循环等它完成。
Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('refreshUser updates SVIP and reloads watermark exemption immediately', () async {
    final server = _ServerUser();
    final session = await _login(server);
    expect(session.isSvipActive, isFalse);
    expect(session.watermarkExempt, isFalse);

    server.isSvip = true;
    server.svipExpiresAt = '2099-01-01T00:00:00.000Z';
    await session.refreshUser();
    await _settle();

    expect(session.isSvipActive, isTrue);
    expect(session.watermarkExempt, isTrue);
  });

  test('refreshUserSilently (card redeem path) reloads watermark exemption', () async {
    final server = _ServerUser();
    final session = await _login(server);
    expect(session.watermarkExempt, isFalse);

    server.isSvip = true;
    server.svipExpiresAt = '2099-01-01T00:00:00.000Z';
    await session.refreshUserSilently(announceSvipGrant: false);
    await _settle();

    expect(session.isSvipActive, isTrue);
    expect(session.watermarkExempt, isTrue);
  });
}
