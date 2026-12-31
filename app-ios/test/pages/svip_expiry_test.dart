import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/pages/main_shell.dart';
import 'package:xingguangzhilian/state/session_controller.dart';
import 'package:xingguangzhilian/state/room_controller.dart';

import '../helpers/gift_fakes.dart';
import '../helpers/test_harness.dart';

void main() {
  testWidgets('expired SVIP is treated as not active in shell and SVIP tab', (
    tester,
  ) async {
    configurePhoneView(tester);
    final session = await loggedInSession(
      diamonds: 100,
      isSvip: true,
      svipExpiresAt: '2020-01-01T00:00:00.000Z',
    );
    expect(session.isSvipActive, isFalse);
    final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(room.dispose);
    await tester.pumpWidget(
      buildTestApp(
        home: const MainShell(initialIndex: 1),
        controller: room,
        session: session,
        benefits: FakeBenefitsService(balance: 100),
        agentService: FakeAgentService(),
        chatService: FakeChatService(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('未开通 SVIP'), findsOneWidget);
    await tester.tap(find.byKey(const Key('mainTab_1')));
    await tester.pump();
    expect(find.text('未开通 SVIP'), findsOneWidget);
    expect(find.byKey(const Key('svipOpenButton')), findsNothing);
    expect(find.byKey(const Key('svipPurchasePanel')), findsOneWidget);
    expect(find.byKey(const Key('svipExpiryText')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  test('SVIP watchdog caps long delays to avoid Web timer overflow', () {
    expect(
      SessionController.svipWatchdogDelay(const Duration(days: 30)),
      SessionController.maxSvipWatchdogDelay,
    );
    expect(
      SessionController.svipWatchdogDelay(const Duration(days: 365)),
      SessionController.maxSvipWatchdogDelay,
    );
    expect(
      SessionController.svipWatchdogDelay(const Duration(hours: 2)),
      const Duration(hours: 2),
    );
    expect(
      SessionController.svipWatchdogDelay(const Duration(seconds: -1)),
      Duration.zero,
    );
  });

  test('SVIP watchdog fires when short expiry passes', () async {
    final expiry = DateTime.now()
        .add(const Duration(milliseconds: 300))
        .toUtc()
        .toIso8601String();
    final session = await loggedInSession(
      diamonds: 100,
      isSvip: true,
      svipExpiresAt: expiry,
    );
    addTearDown(session.dispose);
    var notified = 0;
    session.addListener(() => notified += 1);
    expect(session.isSvipActive, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    expect(session.user?.svipExpiresAt, expiry);
    expect(notified, greaterThan(0));
    expect(session.isSvipActive, isFalse);
  });
}
