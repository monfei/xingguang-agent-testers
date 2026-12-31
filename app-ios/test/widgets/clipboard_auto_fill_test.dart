import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/services/clipboard_auto_fill.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/widgets/console/section1_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/gift_fakes.dart';
import '../helpers/test_harness.dart';

void main() {
  setUp(() {
    clipboardAutoFillEnabled.value = true;
  });

  test('triggers only when clipboard is non-empty and changed', () {
    expect(shouldAutoFillClipboard(text: null, lastSeen: null), isFalse);
    expect(shouldAutoFillClipboard(text: '   ', lastSeen: null), isFalse);
    expect(
      shouldAutoFillClipboard(
        text: 'https://v.douyin.com/abc/',
        lastSeen: null,
      ),
      isTrue,
    );
    expect(
      shouldAutoFillClipboard(
        text: 'https://v.douyin.com/abc/ ',
        lastSeen: 'https://v.douyin.com/abc/',
      ),
      isFalse,
    );
    expect(
      shouldAutoFillClipboard(
        text: 'https://v.douyin.com/xyz/',
        lastSeen: 'https://v.douyin.com/abc/',
      ),
      isTrue,
    );
  });

  test('recognizes only live-room share and profile-card link formats', () {
    expect(
      isRecognizedCaptureLinkText(
        '7.43 复制打开抖音，看看直播间 https://v.douyin.com/iRabc123/ 复制此链接',
      ),
      isTrue,
    );
    expect(
      isRecognizedCaptureLinkText(
        '3- 长按复制此条消息，打开抖音搜索，查看TA的更多作品。 '
        'https://v.douyin.com/1J6862zCtuU/ 9@7.com :9pm',
      ),
      isTrue,
    );
    expect(
      isRecognizedCaptureLinkText('https://live.douyin.com/59288147052'),
      isTrue,
    );
    expect(
      isRecognizedCaptureLinkText(
        'https://www.iesdouyin.com/share/live/7555682083511913256',
      ),
      isTrue,
    );
    expect(
      isRecognizedCaptureLinkText(
        'https://www.iesdouyin.com/share/user/MS4wLjABAAAA8v93VkefI8GbB-ls9c0sOQuFrSbh9AnEUDRtxArlOss',
      ),
      isTrue,
    );
    expect(
      isRecognizedCaptureLinkText(
        'https://webcast.amemv.com/webcast/reflow/7555682083511913256',
      ),
      isTrue,
    );
    expect(isRecognizedCaptureLinkText('随便一段文字'), isFalse);
    expect(isRecognizedCaptureLinkText('https://example.com/live/123'), isFalse);
    expect(isRecognizedCaptureLinkText('https://v.douyin.com/'), isFalse);
    expect(
      isRecognizedCaptureLinkText('https://www.douyin.com/video/7555682083511913256'),
      isFalse,
    );
  });

  test('defaults to enabled and ignores legacy disabled preference', () async {
    SharedPreferences.setMockInitialValues({clipboardAutoFillPrefKey: false});
    clipboardAutoFillEnabled.value = false;
    await loadClipboardAutoFillPref();
    expect(clipboardAutoFillEnabled.value, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(clipboardAutoFillPrefKey), isTrue);

    // 代码保留：仍可写偏好（只是设置页不再提供开关）。
    await setClipboardAutoFillEnabled(false);
    expect(prefs.getBool(clipboardAutoFillPrefKey), isFalse);
    await loadClipboardAutoFillPref();
    expect(clipboardAutoFillEnabled.value, isTrue);
  });

  testWidgets('clipboard option is removed from settings and external input syncs', (
    tester,
  ) async {
    configurePhoneView(tester);
    SharedPreferences.setMockInitialValues({});
    final session = await loggedInSession(isSvip: true);
    final controller = RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      buildTestApp(
        controller: controller,
        session: session,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Section1Screen(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('自动读取剪贴板（仅 SVIP）'), findsNothing);
    expect(find.byKey(const Key('clipboardAutoFillSwitch')), findsNothing);
    expect(clipboardAutoFillEnabled.value, isTrue);

    controller.update(
      (s) => s.copyWith(captureInput: 'https://v.douyin.com/abc/'),
    );
    await tester.pump();
    expect(find.text('https://v.douyin.com/abc/'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });
}
