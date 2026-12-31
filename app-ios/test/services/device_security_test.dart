import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/services/device_security_service.dart';

void main() {
  test('sha256Hex matches standard vectors', () {
    expect(
      DeviceSecurityService.sha256Hex(utf8.encode('abc')),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
    expect(
      DeviceSecurityService.sha256Hex(const []),
      'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
    );
  });

  test('canonical strings match server protocol', () {
    final enroll = DeviceSecurityService.enrollmentCanonical(
      challengeId: 'cid',
      attestationChallenge: 'Y2hhbA==',
      deviceId: 'dev-1',
      platform: 'android',
      proofType: 'android-p256',
      publicKeySpki: 'SPKI',
    );
    expect(enroll,
        'enrollment:v1\ncid\nY2hhbA==\ndev-1\nandroid\nandroid-p256\nSPKI');
    final req = DeviceSecurityService.requestCanonical(
      method: 'get',
      path: '/api/v2/user-info',
      timestamp: '1700000000',
      nonce: 'abc',
      bodySha256: 'deadbeef',
      installationId: 'inst-1',
    );
    expect(req,
        'request:v2\nGET\n/api/v2/user-info\n1700000000\nabc\ndeadbeef\ninst-1');
    expect(DeviceSecurityService.nonce().length, greaterThanOrEqualTo(15));
  });

  test('tokenSubject extracts sub for per-account web installation state', () {
    final payload = base64Url
        .encode(utf8.encode('{"typ":"user","sub":"42"}'))
        .replaceAll('=', '');
    expect(
      DeviceSecurityService.tokenSubject('header.$payload.signature'),
      '42',
    );
    final numeric = base64Url
        .encode(utf8.encode('{"sub":7}'))
        .replaceAll('=', '');
    expect(DeviceSecurityService.tokenSubject('a.$numeric.c'), '7');
    expect(DeviceSecurityService.tokenSubject('not-a-jwt'), isNull);
    expect(DeviceSecurityService.tokenSubject('a.@@@.c'), isNull);
  });
}
