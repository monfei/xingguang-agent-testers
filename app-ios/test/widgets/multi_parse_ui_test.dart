import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/core/api_client.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/services/live_capture_service.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/widgets/console/section1_screen.dart';

import '../helpers/gift_fakes.dart';
import '../helpers/test_harness.dart';

class FakeCaptureService extends LiveCaptureService {
  FakeCaptureService(this.responses, {this.quota});

  final Map<String, Map<String, dynamic>> responses;
  final Map<String, dynamic>? quota;
  final List<String> calls = [];

  @override
  Future<Map<String, dynamic>> fetchQuota(String token) async {
    return quota ??
        const {'day': '2026-12-21', 'member': true, 'used': 0, 'limit': 30, 'remaining': 30};
  }

  @override
  Future<Map<String, dynamic>> parseDouyinShare({
    required String token,
    required String input,
  }) async {
    calls.add(input);
    final response = responses[input];
    if (response == null) {
      throw const ApiException('PARSE_FAILED', '未能解析直播间信息');
    }
    if (response['error'] == true) {
      throw ApiException(
        'PARSE_FAILED',
        '${response['message'] ?? '解析失败'}',
      );
    }
    return response;
  }
}

Future<void> _pumpSection(
  WidgetTester tester, {
  required RoomController controller,
  required FakeCaptureService capture,
}) async {
  configurePhoneView(tester);
  final session = await loggedInSession(diamonds: 500000, isSvip: true);
  await tester.pumpWidget(
    buildTestApp(
      controller: controller,
      session: session,
      captureService: capture,
      home: Scaffold(
        body: SingleChildScrollView(
          child: Section1Screen(controller: controller),
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _enterShare(WidgetTester tester, int index, String text) async {
  await tester.enterText(
    find.descendant(
      of: find.byKey(Key('multiShareField_$index')),
      matching: find.byType(TextField),
    ),
    text,
  );
  await tester.pump();
}

void main() {
  testWidgets(
    'multi-live parse mode shows 5 fields, validates 2-5 distinct links and parses inline',
    (tester) async {
      final controller = RoomController(
        MemoryRoomStore(),
        debounce: Duration.zero,
      );
      addTearDown(controller.dispose);
      final capture = FakeCaptureService({
        'https://v.douyin.com/a/': {
          'room': {
            'nickname': '主播A',
            'streamUrl': 'https://example.test/live/a.flv',
            'webRid': 'a',
            'roomId': '7123456789012345678',
          },
          'quota': {'remaining': 2},
        },
        'https://v.douyin.com/b/': {
          'error': true,
          'message': '链接已失效',
        },
      });
      await _pumpSection(tester, controller: controller, capture: capture);

      // 默认单直播间模式。
      expect(find.byKey(const Key('multiParseToggle')), findsOneWidget);
      expect(find.byKey(const Key('multiShareField_0')), findsNothing);
      expect(find.text('采集直播间-偷瞄爱播'), findsOneWidget);

      // 打开多直播解析：显示 5 个独立输入框，隐藏单直播间按钮。
      await tester.tap(find.byKey(const Key('multiParseToggle')));
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        expect(find.byKey(Key('multiShareField_$i')), findsOneWidget);
      }
      expect(find.text('采集直播间-偷瞄爱播'), findsNothing);
      expect(find.text('解析直播间'), findsOneWidget);

      // 只有 1 个链接：提示 2 至 5 个。
      await _enterShare(tester, 0, 'https://v.douyin.com/a/');
      await tester.tap(find.byKey(const Key('multiParseSubmit')));
      await tester.pump();
      expect(find.text('请粘贴 2 至 5 个不同的直播间链接'), findsOneWidget);
      expect(capture.calls, isEmpty);

      // 重复链接：校验不通过，不发起请求。
      await _enterShare(tester, 1, 'https://v.douyin.com/a/');
      await tester.tap(find.byKey(const Key('multiParseSubmit')));
      await tester.pump();
      expect(find.text('请粘贴 2 至 5 个不同的直播间链接'), findsOneWidget);
      expect(capture.calls, isEmpty);

      // 两个不同链接：逐个解析，显示每个输入框状态与整体进度。
      await _enterShare(tester, 1, 'https://v.douyin.com/b/');
      await tester.tap(find.byKey(const Key('multiParseSubmit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(capture.calls, [
        'https://v.douyin.com/a/',
        'https://v.douyin.com/b/',
      ]);
      expect(find.text('已解析 · 主播A'), findsOneWidget);
      expect(find.text('解析失败 · 链接已失效'), findsOneWidget);
      expect(find.text('直播间 1/1 · 正在加载直播画面…'), findsOneWidget);
      expect(controller.rooms.length, 1);
      expect(controller.state.background.kind, BackgroundKind.video);
      expect(
        controller.state.background.path,
        'https://example.test/live/a.flv',
      );

      // 再次点击多直播解析切回单直播间模式。
      await tester.tap(find.byKey(const Key('multiParseToggle')));
      await tester.pump();
      expect(find.byKey(const Key('multiShareField_0')), findsNothing);
      expect(find.text('采集直播间-偷瞄爱播'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets('multi-live parse with all links failed keeps current rooms', (
    tester,
  ) async {
    final controller = RoomController(
      MemoryRoomStore(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    final capture = FakeCaptureService({
      'https://v.douyin.com/x/': {'error': true, 'message': '无法访问链接'},
      'https://v.douyin.com/y/': {'error': true, 'message': '解析失败'},
    });
    await _pumpSection(tester, controller: controller, capture: capture);
    await tester.tap(find.byKey(const Key('multiParseToggle')));
    await tester.pump();
    await _enterShare(tester, 0, 'https://v.douyin.com/x/');
    await _enterShare(tester, 1, 'https://v.douyin.com/y/');
    await tester.tap(find.byKey(const Key('multiParseSubmit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('解析失败 · 无法访问链接'), findsOneWidget);
    expect(find.text('解析失败 · 解析失败'), findsOneWidget);
    expect(find.text('解析失败，请检查链接后重试'), findsOneWidget);
    expect(controller.rooms, isEmpty);
    expect(controller.state.background.kind, BackgroundKind.defaultHint);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('shows parse quota under capture button for member and non-member',
      (tester) async {
    final controller = RoomController(
      MemoryRoomStore(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    configurePhoneView(tester);
    final session = await loggedInSession(diamonds: 500000, isSvip: true);
    final capture = FakeCaptureService(
      const {},
      quota: const {
        'day': '2026-12-21',
        'member': true,
        'used': 1,
        'limit': 30,
        'remaining': 29,
      },
    );
    await tester.pumpWidget(
      buildTestApp(
        controller: controller,
        session: session,
        captureService: capture,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Section1Screen(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.text('今日解析额度：已用1次，上限30次，剩余29次'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));

    final normal = await loggedInSession(diamonds: 500000, isSvip: false);
    final nonMemberCapture = FakeCaptureService(
      const {},
      quota: const {
        'day': '2026-12-21',
        'member': false,
        'used': 0,
        'limit': 1,
        'remaining': 1,
      },
    );
    await tester.pumpWidget(
      buildTestApp(
        controller: controller,
        session: normal,
        captureService: nonMemberCapture,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Section1Screen(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.text('今日解析额度：已用0次，上限1次，剩余1次'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });
}
