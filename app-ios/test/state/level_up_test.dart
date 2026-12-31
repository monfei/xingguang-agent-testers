import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/room_state.dart';
import 'package:xingguangzhilian/services/danmaku_engine.dart';
import 'package:xingguangzhilian/services/level_config.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:xingguangzhilian/widgets/room/danmaku_layer.dart';

import '../helpers/test_harness.dart';

class _MemoryStore implements RoomStateStore {
  @override
  Future<RoomState?> load() async => null;

  @override
  Future<void> save(RoomState state) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('level thresholds follow 1.1.55 level_exp table', () async {
    final table = await LevelConfig.load();
    expect(table.length, greaterThan(LevelConfig.maxLevel));
    expect(LevelConfig.levelForExp(table, 0), 0);
    expect(LevelConfig.levelForExp(table, 1), 1);
    expect(LevelConfig.levelForExp(table, 6), 1);
    expect(LevelConfig.levelForExp(table, 7), 2);
    expect(LevelConfig.levelForExp(table, 16), 3);
    expect(LevelConfig.expForLevel(table, 3), 16);
  });

  test(
    'spending diamonds accumulates level exp and emits level-up danmaku',
    () async {
      final controller = RoomController(
        _MemoryStore(),
        debounce: Duration.zero,
      );
      addTearDown(controller.dispose);
      final events = <DanmakuItem>[];
      final sub = controller.myDanmakuStream.listen(events.add);
      addTearDown(sub.cancel);

      await controller.addLevelExp(10);
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.me.levelExp, 10);
      expect(controller.state.me.level, 2);
      expect(events.map((e) => e.content).toList(), ['__LEVEL_UP__:2']);

      // 10 + 5 = 15，未跨过 16 的 3 级阈值：不升级、不弹升级弹幕。
      await controller.addLevelExp(5);
      expect(controller.state.me.levelExp, 15);
      expect(controller.state.me.level, 2);
      expect(events.length, 1);

      // 15 + 1 = 16 → 升到 3 级。
      await controller.addLevelExp(1);
      expect(controller.state.me.levelExp, 16);
      expect(controller.state.me.level, 3);
      await Future<void>.delayed(Duration.zero);
      expect(events.length, 2);
      expect(events.last.content, '__LEVEL_UP__:3');
    },
  );

  test(
    'manual level acts as the starting threshold for further spending',
    () async {
      final table = await LevelConfig.load();
      final controller = RoomController(
        _MemoryStore(),
        debounce: Duration.zero,
        initial: RoomState.initial().copyWith(
          me: RoomState.initial().me.copyWith(level: 20),
        ),
      );
      addTearDown(controller.dispose);
      final base = LevelConfig.expForLevel(table, 20);
      await controller.addLevelExp(1);
      expect(controller.state.me.level, 20);
      expect(controller.state.me.levelExp, base + 1);
    },
  );

  test('MyInfoState serializes levelExp', () {
    const me = MyInfoState(level: 3, levelExp: 16);
    final decoded = MyInfoState.fromJson(me.toJson());
    expect(decoded.level, 3);
    expect(decoded.levelExp, 16);
  });

  testWidgets('level-up danmaku renders 恭喜 … 刚刚升级至 Lv.X', (tester) async {
    configurePhoneView(tester);
    final controller = RoomController(_MemoryStore(), debounce: Duration.zero);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      buildTestApp(
        controller: controller,
        home: Scaffold(
          body: SizedBox(
            height: 240,
            width: 390,
            child: DanmakuLayer(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();
    await controller.addLevelExp(10);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.textContaining('恭喜', findRichText: true), findsOneWidget);
    expect(
      find.textContaining('刚刚升级至 Lv.2', findRichText: true),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });
}
