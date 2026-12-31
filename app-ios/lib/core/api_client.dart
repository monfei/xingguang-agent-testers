import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_config.dart';

class ApiException implements Exception {
  final String code;
  final String message;
  final int? statusCode;

  const ApiException(this.code, this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({
    required this.baseUrl,
    http.Client? client,
    List<String>? fallbackBaseUrls,
  })  : _client = client ?? http.Client(),
        _fallbackBaseUrls = fallbackBaseUrls ?? AppConfig.apiBackupBaseUrls;

  static const Duration _timeout = Duration(seconds: 15);

  /// Optional device-proof header signer installed at startup (Android).
  static Future<Map<String, String>> Function({
    required String method,
    required String path,
    required String body,
  })? deviceProofSigner;

  final String baseUrl;
  final http.Client _client;
  final List<String> _fallbackBaseUrls;

  /// 只有在主域名网络层失败时才允许切备用域名的接口：
  /// 全部 GET 请求 + 登录/注册/设备证明（重复执行安全）。消费钻石的 POST
  /// （如 consume-gift）不自动切换重试，避免重复扣钻/重复送礼。
  static bool _canFallback(String method, String path) {
    if (method == 'GET') return true;
    return path.startsWith('/api/v2/login') ||
        path.startsWith('/api/register') ||
        path.startsWith('/api/v2/client-security/') ||
        path.startsWith('/api/validate-invite-code') ||
        path.startsWith('/api/send-code');
  }

  Future<Map<String, dynamic>> get(String path, {String? token}) =>
      _send('GET', path, token: token);

  Future<Map<String, dynamic>> post(String path,
          {Object? body, String? token}) =>
      _send('POST', path, body: body, token: token);

  Future<Map<String, dynamic>> put(String path,
          {Object? body, String? token}) =>
      _send('PUT', path, body: body, token: token);

  Future<Map<String, dynamic>> _send(String method, String path,
      {Object? body, String? token}) async {
    final bases = <String>[baseUrl];
    if (_canFallback(method, path)) {
      for (final fallback in _fallbackBaseUrls) {
        if (!bases.contains(fallback)) bases.add(fallback);
      }
    }
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final payload = method == 'GET' ? '' : jsonEncode(body ?? {});
    final signer = deviceProofSigner;
    if (signer != null && token != null && token.isNotEmpty) {
      try {
        headers.addAll(await signer(method: method, path: path, body: payload));
      } catch (_) {
        // Proof headers are best-effort; the server decides enforcement.
      }
    }

    http.Response response;
    var lastTimeout = false;
    response = http.Response('', 599);
    for (var i = 0; i < bases.length; i++) {
      final uri = Uri.parse('${bases[i]}$path');
      final isLast = i == bases.length - 1;
      try {
        final future = method == 'GET'
            ? _client.get(uri, headers: headers)
            : method == 'PUT'
                ? _client.put(uri, headers: headers, body: payload)
                : _client.post(uri, headers: headers, body: payload);
        response = await future.timeout(_timeout);
        lastTimeout = false;
        break;
      } on TimeoutException {
        lastTimeout = true;
        if (isLast) {
          throw const ApiException('NETWORK_ERROR', '网络连接超时，请稍后重试');
        }
      } catch (_) {
        lastTimeout = false;
        if (isLast) {
          throw const ApiException('NETWORK_ERROR', '网络异常，请检查网络连接');
        }
      }
    }
    if (lastTimeout) {
      throw const ApiException('NETWORK_ERROR', '网络连接超时，请稍后重试');
    }

    Map<String, dynamic> json;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      json = decoded is Map<String, dynamic>
          ? decoded
          : <String, dynamic>{};
    } catch (_) {
      throw ApiException('BAD_RESPONSE', '服务异常（${response.statusCode}）',
          statusCode: response.statusCode);
    }

    final isOk = response.statusCode >= 200 && response.statusCode < 300;
    if (isOk && json['success'] == true) {
      final data = json['data'];
      if (data is Map<String, dynamic>) return data;
      if (data is Map) return data.cast<String, dynamic>();
      return <String, dynamic>{'value': data};
    }

    final error = json['error'];
    if (error is Map) {
      throw ApiException(
        error['code'] as String? ?? 'UNKNOWN',
        error['message'] as String? ?? '请求失败',
        statusCode: response.statusCode,
      );
    }
    throw ApiException(
        'HTTP_${response.statusCode}', '服务异常（${response.statusCode}）',
        statusCode: response.statusCode);
  }

  void close() => _client.close();
}
