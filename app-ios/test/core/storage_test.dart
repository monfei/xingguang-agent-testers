import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xingguangzhilian/core/storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('saveRememberedCredentials saves both phone and password', () async {
    final storage = AppStorage();
    await storage.saveRememberedCredentials(
      enabled: true,
      phone: '13800000000',
      password: 'secret1',
    );

    final saved = await storage.readRememberedCredentials();
    expect(saved.enabled, isTrue);
    expect(saved.phone, '13800000000');
    expect(saved.password, 'secret1');
  });

  test('saveRememberedCredentials disabled clears saved credentials', () async {
    final storage = AppStorage();
    await storage.saveRememberedCredentials(
      enabled: true,
      phone: '13800000000',
      password: 'secret1',
    );
    await storage.saveRememberedCredentials(enabled: false);

    final saved = await storage.readRememberedCredentials();
    expect(saved.enabled, isFalse);
    expect(saved.phone, isEmpty);
    expect(saved.password, isEmpty);
  });

  test('purgeLegacyPlaintext keeps remembered credentials', () async {
    final storage = AppStorage();
    await storage.saveRememberedCredentials(
      enabled: true,
      phone: '13800000000',
      password: 'secret1',
    );

    await storage.purgeLegacyPlaintext();

    final saved = await storage.readRememberedCredentials();
    expect(saved.enabled, isTrue);
    expect(saved.phone, '13800000000');
    expect(saved.password, 'secret1');
  });
}
