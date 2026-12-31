import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/models/room_state.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/widgets/console/section9_team_pk.dart';
import 'package:xingguangzhilian/widgets/room/pk_overlay.dart';

import '../helpers/test_harness.dart';

Finder findAsset(String assetName) => find.byWidgetPredicate(
  (w) =>
      w is Image &&
      w.image is AssetImage &&
      (w.image as AssetImage).assetName == assetName,
);

Future<void> pumpOverlay(WidgetTester tester, RoomState state) async {
  configurePhoneView(tester);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Stack(children: [PkOverlay(state: state)]),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('team PK overlay uses top score bar and side panels', (
    tester,
  ) async {
    final state = RoomState.initial().copyWith(
      pkMode: PkMode.teamDouble,
      teamPk: const TeamPkState(
        left: PkSide(avatarPath: null, nickname: '红方', icon: 'r_5_s_3'),
        right: PkSide(avatarPath: null, nickname: '蓝方', icon: 'r_2_s_5'),
        leftScore: 1200,
        rightScore: 400,
      ),
    );
    await pumpOverlay(tester, state);
    expect(findAsset('assets/pk75/r_5_s_3.png'), findsOneWidget);
    expect(findAsset('assets/pk75/r_2_s_5.png'), findsOneWidget);
    // Leading side shows king badge; compact 1.1.55 layout has no old PK logo/line.
    expect(findAsset('assets/pk75/pk_king.png'), findsOneWidget);
    expect(findAsset('assets/pk75/pk.png'), findsNothing);
    expect(findAsset('assets/pk75/pk_30.png'), findsNothing);
    expect(find.byKey(const Key('pkLeftScore')), findsOneWidget);
    expect(find.byKey(const Key('pkRightScore')), findsOneWidget);
    expect(find.text('红方'), findsOneWidget);
    expect(find.text('蓝方'), findsOneWidget);
    expect(find.text('1200'), findsWidgets);
    expect(find.text('400'), findsWidgets);
  });

  testWidgets(
    'live PK modes show only a blood bar without avatar panels (1.1.55)',
    (tester) async {
      final state = RoomState.initial().copyWith(
        pkMode: PkMode.liveQuad,
        teamPk: const TeamPkState(
          left: PkSide(avatarPath: null, nickname: '红方主播', icon: 'r_4_s_1'),
          right: PkSide(avatarPath: null, nickname: '蓝方主播', icon: 'r_1_s_2'),
          leftScore: 800,
          rightScore: 1300,
        ),
      );
      await pumpOverlay(tester, state);
      expect(find.byKey(const Key('pkSimpleScoreBar')), findsOneWidget);
      expect(find.byKey(const Key('pkCountdown')), findsOneWidget);
      expect(find.text('05:00'), findsOneWidget);
      // 1.1.55：PK 标题行带 PK logo、倒计时、首次送礼 2 倍加成 15 秒倒计时与箭头。
      expect(findAsset('assets/pk75/pk.png'), findsOneWidget);
      expect(find.text('首次送礼得'), findsOneWidget);
      expect(find.text('2倍'), findsOneWidget);
      expect(find.text('加成（15s）'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('04:59'), findsOneWidget);
      expect(find.text('加成（14s）'), findsOneWidget);
      expect(find.text('800'), findsOneWidget);
      expect(find.text('1300'), findsOneWidget);
      expect(find.text('红方主播'), findsNothing);
      expect(find.text('蓝方主播'), findsNothing);
      expect(findAsset('assets/pk75/heart.png'), findsNothing);
      expect(findAsset('assets/pk75/dy.png'), findsNothing);
      expect(findAsset('assets/pk75/pk_30.png'), findsNothing);
      expect(findAsset('assets/pk76/1.jpeg'), findsNothing);

      final liveDouble = RoomState.initial().copyWith(
        pkMode: PkMode.liveDouble,
        teamPk: const TeamPkState(leftScore: 10, rightScore: 20),
      );
      await pumpOverlay(tester, liveDouble);
      expect(find.byKey(const Key('pkSimpleScoreBar')), findsOneWidget);
      expect(find.text('10'), findsOneWidget);
      expect(find.text('20'), findsOneWidget);
      expect(find.text('双人PK'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets('live PK hides 2x bonus after consumed and shows end dialog at 0', (
    tester,
  ) async {
    final startedAt = DateTime.now().millisecondsSinceEpoch;
    final state = RoomState.initial().copyWith(
      pkMode: PkMode.liveDouble,
      pkStartedAtMs: startedAt,
      pkBonusConsumed: true,
      teamPk: const TeamPkState(leftScore: 200, rightScore: 200),
    );
    await pumpOverlay(tester, state);
    expect(find.text('05:00'), findsOneWidget);
    expect(find.text('首次送礼得'), findsNothing);
    expect(find.text('加成（15s）'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));

    // 倒计时已到 0：弹出 1.1.55 的「PK倒计时结束」提示，点击后回调确认。
    var acknowledged = 0;
    final expired = RoomState.initial().copyWith(
      pkMode: PkMode.liveDouble,
      pkStartedAtMs: startedAt - 300000,
    );
    configurePhoneView(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              PkOverlay(
                state: expired,
                onPkEndAcknowledged: () => acknowledged += 1,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('PK倒计时结束'), findsOneWidget);
    expect(
      find.text('PK倒计时结束，请返回控制台点击清空血条，否则刷礼物时血条不会动。'),
      findsOneWidget,
    );
    await tester.tap(find.text('好的我知道了'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(acknowledged, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('dual team PK bar shows 1.1.55 pill bar, panel, win streak and countdowns', (
    tester,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final state = RoomState.initial().copyWith(
      dualPkEnabled: true,
      dualPkRoundStartMs: now,
      dualPkLeftAmount: 0,
      dualPkRightAmount: 28730,
      dualPkLeftWinCount: 11,
    );
    await pumpOverlay(tester, state);
    expect(find.byKey(const Key('dualPkScoreBar')), findsOneWidget);
    expect(find.byKey(const Key('dualPkLeftScore')), findsOneWidget);
    expect(find.byKey(const Key('dualPkRightScore')), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('28730'), findsOneWidget);
    expect(find.text('11'), findsOneWidget);
    expect(find.text('连胜'), findsOneWidget);
    expect(find.byKey(const Key('dualPkRoundCountdown')), findsOneWidget);
    expect(find.text('01:00'), findsOneWidget);
    expect(find.byKey(const Key('dualPkBonusCountdown')), findsOneWidget);
    expect(find.text('双倍助力30s'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('00:59'), findsOneWidget);
    expect(find.text('双倍助力29s'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('single vote bar shows target progress and victory when met', (
    tester,
  ) async {
    final state = RoomState.initial().copyWith(
      pkMode: PkMode.singleVote,
      singleVote: const SingleVoteState(
        nickname: '拉票主播',
        current: 30000,
        target: 30000,
      ),
    );
    await pumpOverlay(tester, state);
    expect(find.text('拉票主播'), findsOneWidget);
    expect(find.text('冲刺成功'), findsOneWidget);
    expect(find.text('目标 30000/30000'), findsOneWidget);
    expect(findAsset('assets/pk75/pk_victory.png'), findsOneWidget);
    expect(find.text('单人拉票'), findsNothing);
  });

  testWidgets('single vote bar shows 冲刺中 before reaching target', (
    tester,
  ) async {
    final state = RoomState.initial().copyWith(
      pkMode: PkMode.singleVote,
      singleVote: const SingleVoteState(
        nickname: '极光之恋',
        current: 0,
        target: 30000,
      ),
    );
    await pumpOverlay(tester, state);
    expect(find.text('冲刺中'), findsOneWidget);
    expect(find.text('目标 0/30000'), findsOneWidget);
    expect(findAsset('assets/pk75/pk_victory.png'), findsNothing);
  });

  testWidgets(
    'live PK extras show 1.1.55 ranking avatars bottom-left and corner PK icons',
    (tester) async {
      configurePhoneView(tester);
      final state = RoomState.initial().copyWith(
        pkMode: PkMode.liveQuad,
        regularPkRedIcon: 'r_3_s_5',
        regularPkBlueIcon: 'r_5_s_2',
        teamPk: const TeamPkState(
          right: PkSide(avatarPath: null, nickname: '苏瑶安', icon: 'r_5_s_2'),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(children: [PkLiveExtras(state: state)]),
          ),
        ),
      );
      await tester.pump();
      // 视频左右下角的红方/蓝方 PK 图标与右侧昵称、关注按钮。
      expect(findAsset('assets/pk75/r_3_s_5.png'), findsOneWidget);
      expect(findAsset('assets/pk75/r_5_s_2.png'), findsOneWidget);
      expect(find.byKey(const Key('pkRedIcon')), findsOneWidget);
      expect(find.byKey(const Key('pkBlueIcon')), findsOneWidget);
      expect(find.text('苏瑶安'), findsOneWidget);
      expect(find.byKey(const Key('pkRightFollowButton')), findsOneWidget);
      // 视频下方左侧贡献榜头像：从左到右 3、2、1，各带金/银/铜名次环与数字。
      expect(find.byKey(const Key('pkRankAvatars')), findsOneWidget);
      final x3 = tester.getCenter(find.byKey(const Key('pkRankAvatar_3'))).dx;
      final x2 = tester.getCenter(find.byKey(const Key('pkRankAvatar_2'))).dx;
      final x1 = tester.getCenter(find.byKey(const Key('pkRankAvatar_1'))).dx;
      expect(x3, lessThan(x2));
      expect(x2, lessThan(x1));
      expect(find.byKey(const Key('pkRankNumber_3')), findsOneWidget);
      expect(find.byKey(const Key('pkRankNumber_2')), findsOneWidget);
      expect(find.byKey(const Key('pkRankNumber_1')), findsOneWidget);
      // 榜单头像位于视频内容底部（四宫格底边）下方。
      final videoBottom = pkVideoContentBottom(
        tester.element(find.byKey(const Key('pkRankAvatars'))),
        PkMode.liveQuad,
      );
      final rowTop = tester.getTopLeft(
        find.byKey(const Key('pkRankAvatars')),
      ).dy;
      expect(rowTop, greaterThan(videoBottom));
      // 角标图标在视频内容区域内（底边之上）。
      final redBottom = tester.getBottomLeft(
        find.byKey(const Key('pkRedIcon')),
      ).dy;
      expect(redBottom, lessThanOrEqualTo(videoBottom));
      expect(findAsset('assets/pk75/r_6_s_1.png'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );

  testWidgets('console section 9 has no PK icon picker and toggles team PK', (
    tester,
  ) async {
    final controller = RoomController(
      MemoryRoomStore(),
      debounce: Duration.zero,
    );
    addTearDown(controller.dispose);
    configurePhoneView(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Section9TeamPk(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('9. 团播双人pk血条'), findsOneWidget);
    expect(find.text('头像和昵称可自定义'), findsOneWidget);
    expect(find.byKey(const Key('selectLeftPkIcon')), findsNothing);
    expect(find.byKey(const Key('selectRightPkIcon')), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('teamPkToggle')));
    await tester.tap(find.byKey(const Key('teamPkToggle')));
    await tester.pump();
    // 1.1.55：第 9 节开关独立为 dual_pk（不再改直播间 pkMode）。
    expect(controller.state.dualPkEnabled, isTrue);
    expect(controller.state.pkMode, PkMode.none);
    expect(controller.state.dualPkRoundStartMs, greaterThan(0));
    expect(controller.state.teamPk.left.nickname, '琪琪宝贝');
    expect(controller.state.teamPk.right.nickname, '龙儿🐉');
    await tester.tap(find.byKey(const Key('teamPkToggle')));
    await tester.pump();
    expect(controller.state.dualPkEnabled, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
