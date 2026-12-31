import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:xingguangzhilian/core/api_client.dart';

http.Response _json(Map<String, dynamic> body, {int status = 200}) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  group('ApiClient', () {
    test('returns data map on success envelope', () async {
      final client = ApiClient(
        baseUrl: 'http://example.test',
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.toString(), 'http://example.test/api/v2/user-info');
          expect(request.headers['Authorization'], 'Bearer tok');
          return _json({
            'success': true,
            'data': {'user': {'id': 1, 'nickname': '测试'}}
          });
        }),
      );
      final data = await client.get('/api/v2/user-info', token: 'tok');
      expect(data['user']['nickname'], '测试');
    });

    test('throws ApiException with server error envelope', () async {
      final client = ApiClient(
        baseUrl: 'http://example.test',
        client: MockClient((_) async => _json({
              'success': false,
              'error': {'code': 'INVALID_CREDENTIALS', 'message': '手机号或密码错误'}
            }, status: 401)),
      );
      await expectLater(
        client.post('/api/v2/login', body: {'phone': '1', 'password': '2'}),
        throwsA(isA<ApiException>()
            .having((e) => e.code, 'code', 'INVALID_CREDENTIALS')
            .having((e) => e.message, 'message', '手机号或密码错误')
            .having((e) => e.statusCode, 'status', 401)),
      );
    });

    test('throws BAD_RESPONSE on non-JSON body', () async {
      final client = ApiClient(
        baseUrl: 'http://example.test',
        client: MockClient((_) async => http.Response('oops', 502)),
      );
      await expectLater(
          client.get('/x'),
          throwsA(isA<ApiException>()
              .having((e) => e.code, 'code', 'BAD_RESPONSE')));
    });

    test('throws NETWORK_ERROR when request fails', () async {
      final client = ApiClient(
        baseUrl: 'http://example.test',
        client: MockClient((_) async => throw Exception('no network')),
      );
      await expectLater(
          client.get('/x'),
          throwsA(isA<ApiException>()
              .having((e) => e.code, 'code', 'NETWORK_ERROR')));
    });

    test('put uses PUT method and encodes JSON', () async {
      late http.Request captured;
      final client = ApiClient(
        baseUrl: 'http://example.test',
        client: MockClient((request) async {
          captured = request;
          return _json({'success': true, 'data': <String, dynamic>{}});
        }),
      );
      await client.put('/api/v2/agent/shop-url',
          body: {'shopUrl': 'https://xingcenkj.com/shop/abc'}, token: 'tok');
      expect(captured.method, 'PUT');
      expect(captured.url.path, '/api/v2/agent/shop-url');
      expect(captured.headers['Authorization'], 'Bearer tok');
      expect(jsonDecode(captured.body)['shopUrl'],
          'https://xingcenkj.com/shop/abc');
    });

    test('post encodes body as JSON and sends content-type', () async {
      late http.Request captured;
      final client = ApiClient(
        baseUrl: 'http://example.test',
        client: MockClient((request) async {
          captured = request;
          return _json({'success': true, 'data': <String, dynamic>{}});
        }),
      );
      await client.post('/api/register',
          body: {'phone': '13800000000', 'password': 'secret1'});
      expect(captured.method, 'POST');
      expect(captured.headers['Content-Type'], contains('application/json'));
      expect(jsonDecode(captured.body)['phone'], '13800000000');
    });

    test('falls back to backup base url on network error for login and GET', () async {
      final seen = <String>[];
      final client = ApiClient(
        baseUrl: 'https://primary.example',
        fallbackBaseUrls: const ['https://backup.example'],
        client: MockClient((request) async {
          seen.add('${request.method} ${request.url}');
          if (request.url.host == 'primary.example') {
            throw Exception('connection reset');
          }
          return _json({'success': true, 'data': {'ok': true}});
        }),
      );
      final login = await client.post('/api/v2/login',
          body: {'phone': '13800000000', 'password': 'secret1'});
      expect(login['ok'], true);
      final info = await client.get('/api/v2/user-info', token: 'tok');
      expect(info['ok'], true);
      expect(seen, [
        'POST https://primary.example/api/v2/login',
        'POST https://backup.example/api/v2/login',
        'GET https://primary.example/api/v2/user-info',
        'GET https://backup.example/api/v2/user-info',
      ]);
    });

    test('does not retry non-idempotent gift calls on backup base url', () async {
      final seen = <String>[];
      final client = ApiClient(
        baseUrl: 'https://primary.example',
        fallbackBaseUrls: const ['https://backup.example'],
        client: MockClient((request) async {
          seen.add('${request.method} ${request.url}');
          throw Exception('connection reset');
        }),
      );
      await expectLater(
        client.post('/api/v2/consume-gift', body: {'gift_name': '玫瑰'}),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NETWORK_ERROR')),
      );
      expect(seen, ['POST https://primary.example/api/v2/consume-gift']);
    });
  });
}
