import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:xingguangzhilian/core/api_client.dart';
import 'package:xingguangzhilian/services/auth_service.dart';

http.Response _json(Map<String, dynamic> body, {int status = 200}) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  group('AuthService', () {
    test('login posts credentials and parses token + user', () async {
      late http.Request captured;
      final service = AuthService(
        api: ApiClient(
          baseUrl: 'http://example.test',
          client: MockClient((request) async {
            captured = request;
            return _json({
              'success': true,
              'data': {
                'token': 'jwt-token',
                'user': {
                  'id': 7,
                  'phone': '13800000000',
                  'nickname': '用户0000',
                  'diamonds': 0,
                  'createdAt': '2026-12-15',
                },
              },
            });
          }),
        ),
      );
      final result = await service.login('13800000000', 'secret1');
      expect(captured.url.path, '/api/v2/login');
      expect(jsonDecode(captured.body)['phone'], '13800000000');
      expect(result.token, 'jwt-token');
      expect(result.user.id, 7);
      expect(result.user.nickname, '用户0000');
    });

    test('register always sends inviteCode (trimmed)', () async {
      final bodies = <Map<String, dynamic>>[];
      final service = AuthService(
        api: ApiClient(
          baseUrl: 'http://example.test',
          client: MockClient((request) async {
            bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
            return _json({
              'success': true,
              'data': {
                'token': 't',
                'user': {'id': 1, 'phone': '1', 'nickname': 'n'},
              },
            }, status: 201);
          }),
        ),
      );
      await service.register('13800000000', 'secret1');
      await service.register('13800000000', 'secret1', inviteCode: ' ABC ');
      expect(bodies[0]['inviteCode'], '');
      expect(bodies[1]['inviteCode'], 'ABC');
      expect(bodies[0]['deviceInfo'], isA<Map>());
      expect((bodies[0]['deviceInfo'] as Map)['platform'], isA<String>());
      expect((bodies[0]['deviceInfo'] as Map)['appVersion'], isA<String>());
    });

    test('login propagates API errors', () async {
      final service = AuthService(
        api: ApiClient(
          baseUrl: 'http://example.test',
          client: MockClient(
            (_) async => _json({
              'success': false,
              'error': {'code': 'INVALID_CREDENTIALS', 'message': '手机号或密码错误'},
            }, status: 401),
          ),
        ),
      );
      await expectLater(
        service.login('13800000000', 'badpass'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'INVALID_CREDENTIALS',
          ),
        ),
      );
    });

    test('userInfo sends bearer token and parses user', () async {
      late http.Request captured;
      final service = AuthService(
        api: ApiClient(
          baseUrl: 'http://example.test',
          client: MockClient((request) async {
            captured = request;
            return _json({
              'success': true,
              'data': {
                'user': {'id': 3, 'phone': '13900000000', 'nickname': 'x'},
              },
            });
          }),
        ),
      );
      final user = await service.userInfo('tok123');
      expect(captured.headers['Authorization'], 'Bearer tok123');
      expect(user.phone, '13900000000');
    });

    test(
      'changePassword posts old/new password with token and returns new token',
      () async {
        late http.Request captured;
        final service = AuthService(
          api: ApiClient(
            baseUrl: 'http://example.test',
            client: MockClient((request) async {
              captured = request;
              return _json({
                'success': true,
                'data': {'ok': true, 'token': 'new-token'},
              });
            }),
          ),
        );
        final token = await service.changePassword(
          token: 'old-token',
          oldPassword: 'oldpass1',
          newPassword: 'newpass1',
        );
        expect(token, 'new-token');
        expect(captured.url.path, '/api/v2/change-password');
        expect(captured.headers['Authorization'], 'Bearer old-token');
        expect(jsonDecode(captured.body)['oldPassword'], 'oldpass1');
        expect(jsonDecode(captured.body)['newPassword'], 'newpass1');
      },
    );

    test('deleteAccount sends the current password', () async {
      late http.Request captured;
      final service = AuthService(
        api: ApiClient(
          baseUrl: 'http://example.test',
          client: MockClient((request) async {
            captured = request;
            return _json({
              'success': true,
              'data': {'ok': true},
            });
          }),
        ),
      );
      await service.deleteAccount('tok', 'secret1');
      expect(captured.url.path, '/api/v2/account/delete');
      expect(captured.headers['Authorization'], 'Bearer tok');
      expect(jsonDecode(captured.body)['password'], 'secret1');
    });
  });
}
