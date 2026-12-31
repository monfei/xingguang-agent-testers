import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xingguangzhilian/services/level_icon_version.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    LevelIconVersion.notifier.value = LevelIconVersion.defaultVersion;
  });

  test('defaults to v1 and exposes original v1..v10 version list', () async {
    SharedPreferences.setMockInitialValues({});
    await LevelIconVersion.load();
    expect(LevelIconVersion.notifier.value, 'v1');
    expect(LevelIconVersion.versions, [
      'v1',
      'v2',
      'v3',
      'v4',
      'v5',
      'v5-1',
      'v5-2',
      'v5-3',
      'v6',
      'v7',
      'v8',
      'v9',
      'v10',
    ]);
  });

  test('save persists selected version and load restores it', () async {
    SharedPreferences.setMockInitialValues({});
    final saved = await LevelIconVersion.save('v7');
    expect(saved, isTrue);
    expect(LevelIconVersion.notifier.value, 'v7');
    LevelIconVersion.notifier.value = 'v1';

    await LevelIconVersion.load();
    expect(LevelIconVersion.notifier.value, 'v7');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(LevelIconVersion.prefsKey), 'v7');
  });

  test(
    'invalid version is rejected and unknown stored value falls back',
    () async {
      SharedPreferences.setMockInitialValues({
        LevelIconVersion.prefsKey: 'v99',
      });
      await LevelIconVersion.load();
      expect(LevelIconVersion.notifier.value, 'v1');
      expect(await LevelIconVersion.save('v99'), isFalse);
      expect(LevelIconVersion.notifier.value, 'v1');
    },
  );

  test('refresh resolves true', () async {
    expect(await LevelIconVersion.refresh(), isTrue);
  });

  test(
    'v1 keeps original colors, other versions use distinct hue rotation',
    () {
      expect(LevelIconVersion.hueDegrees('v1'), 0);
      final hues = <double>[];
      for (final version in LevelIconVersion.versions) {
        final degrees = LevelIconVersion.hueDegrees(version);
        if (version != 'v1') {
          expect(degrees, isNot(0));
          hues.add(degrees);
        }
        expect(LevelIconVersion.hueMatrix(degrees).length, 20);
      }
      expect(hues.toSet().length, hues.length);
    },
  );

  test('remotePath follows original 1.1.55 /img/levelicon layout', () {
    expect(LevelIconVersion.remotePath('v1', 10), isNull);
    expect(LevelIconVersion.remotePath('v2', 5), 'v2/1.5.webp');
    expect(LevelIconVersion.remotePath('v3', 75), 'v3/1.1.75.webp');
    expect(LevelIconVersion.remotePath('v4', 40), 'v4/40.webp');
    expect(LevelIconVersion.remotePath('v7', 40), 'v7/40.webp');
    expect(LevelIconVersion.remotePath('v10', 1), 'v10/1.webp');
    expect(LevelIconVersion.remotePath('v5', 40), 'v5/40.webp');
    expect(LevelIconVersion.remotePath('v5', 34), isNull);
    expect(LevelIconVersion.remotePath('v9', 35), 'v9/35.webp');
    expect(LevelIconVersion.remotePath('v9', 20), isNull);
    expect(LevelIconVersion.remotePath('v99', 40), isNull);
  });

  test('widthRatio matches original version-specific icon ratios', () {
    expect(LevelIconVersion.widthRatio('v1', 50), 2.0);
    expect(LevelIconVersion.widthRatio('v2', 50), 3.5625);
    expect(LevelIconVersion.widthRatio('v3', 10), 3.5625);
    expect(LevelIconVersion.widthRatio('v4', 50), 3.5625);
    expect(LevelIconVersion.widthRatio('v5', 50), 2.1875);
    expect(LevelIconVersion.widthRatio('v5-1', 50), 3.6875);
    expect(LevelIconVersion.widthRatio('v5-2', 50), 3.6875);
    expect(LevelIconVersion.widthRatio('v5-3', 50), 3.6875);
    expect(LevelIconVersion.widthRatio('v7', 50), 3.6875);
    expect(LevelIconVersion.widthRatio('v8', 50), 3.6875);
    expect(LevelIconVersion.widthRatio('v9', 50), 3.875);
    expect(LevelIconVersion.widthRatio('v9', 20), 2.0);
    expect(LevelIconVersion.widthRatio('v5-1', 20), 2.0);
  });
}
