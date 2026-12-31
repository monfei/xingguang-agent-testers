import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/services/icon_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = IconChannel();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(IconChannel.channel, null));

  test('getCurrentAppIcon returns dylogo when native reports it', () async {
    messenger.setMockMethodCallHandler(IconChannel.channel, (call) async {
      expect(call.method, 'getCurrentAppIcon');
      return 'dylogo';
    });
    expect(await channel.getCurrentAppIcon(), AppIconVariant.dylogo);
  });

  test('getCurrentAppIcon falls back to default when plugin missing', () async {
    messenger.setMockMethodCallHandler(IconChannel.channel, null);
    expect(await channel.getCurrentAppIcon(), AppIconVariant.defaultIcon);
  });

  test('setAppIcon sends default/dylogo string', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(IconChannel.channel, (call) async {
      calls.add('${call.method}:${call.arguments}');
      return null;
    });
    await channel.setAppIcon(AppIconVariant.dylogo);
    await channel.setAppIcon(AppIconVariant.defaultIcon);
    expect(calls, ['setAppIcon:dylogo', 'setAppIcon:default']);
  });

  test('setAppIcon throws IconChannelException on platform error', () async {
    messenger.setMockMethodCallHandler(IconChannel.channel, (call) async {
      throw PlatformException(code: 'UNSUPPORTED_ICON', message: '图标切换失败');
    });
    await expectLater(
      channel.setAppIcon(AppIconVariant.dylogo),
      throwsA(isA<IconChannelException>()
          .having((e) => e.message, 'message', '图标切换失败')),
    );
  });
}
