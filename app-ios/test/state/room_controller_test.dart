import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/models/room_state.dart';
import 'package:xingguangzhilian/state/room_controller.dart';

class _FakeStore implements RoomStateStore {
  RoomState? stored;
  int saveCount = 0;

  @override
  Future<RoomState?> load() async => stored;

  @override
  Future<void> save(RoomState state) async {
    stored = state;
    saveCount++;
  }
}

void main() {
  late _FakeStore store;
  late RoomController controller;

  setUp(() {
    store = _FakeStore();
    controller = RoomController(
      store,
      debounce: const Duration(milliseconds: 5),
    );
  });

  tearDown(() => controller.dispose());

  test('exhibit modes are mutually exclusive', () {
    controller.setExhibit(basic: true);
    expect(controller.state.display.basicExhibit, isTrue);
    expect(controller.state.display.classicExhibit, isFalse);

    controller.setExhibit(classic: true);
    expect(controller.state.display.classicExhibit, isTrue);
    expect(controller.state.display.basicExhibit, isFalse);

    controller.setExhibit(classic: false);
    expect(controller.state.display.classicExhibit, isFalse);
  });

  test('PK modes are mutually exclusive and toggle off', () {
    controller.toggleSingleVote();
    expect(controller.state.pkMode, PkMode.singleVote);

    controller.toggleTeamPk();
    expect(controller.state.pkMode, PkMode.teamDouble);

    controller.setLivePk(PkMode.liveDouble);
    expect(controller.state.pkMode, PkMode.liveDouble);

    controller.setLivePk(PkMode.liveQuad);
    expect(controller.state.pkMode, PkMode.liveQuad);

    controller.setLivePk(PkMode.liveQuad);
    expect(controller.state.pkMode, PkMode.none);
  });

  test('group mode and voice hall are mutually exclusive', () {
    controller.setGroupMode(GroupMode.team);
    expect(controller.state.group.mode, GroupMode.team);
    controller.setGroupMode(GroupMode.voiceHall);
    expect(controller.state.group.mode, GroupMode.voiceHall);
    controller.setGroupMode(GroupMode.voiceHall);
    expect(controller.state.group.mode, GroupMode.none);
  });

  test('cart and group/voice hall exclude each other', () {
    controller.setCart(true);
    expect(controller.state.display.cart, isTrue);

    controller.setGroupMode(GroupMode.team);
    expect(controller.state.group.mode, GroupMode.team);
    expect(controller.state.display.cart, isFalse);

    controller.setCart(true);
    expect(controller.state.display.cart, isTrue);
    expect(controller.state.group.mode, GroupMode.none);
  });

  test('danmaku speed 0 turns off auto gift and clamps to 0..4', () {
    controller.update((s) => s.copyWith(
        display: s.display.copyWith(autoGift: true)));
    controller.setDanmakuSpeed(0);
    expect(controller.state.display.danmakuSpeed, 0.0);
    expect(controller.state.display.autoGift, isFalse);

    controller.setDanmakuSpeed(9);
    expect(controller.state.display.danmakuSpeed, 4.0);
    controller.setDanmakuSpeed(-2);
    expect(controller.state.display.danmakuSpeed, 0.0);
  });

  test('setAutoGift cannot be enabled while danmaku speed is 0', () {
    controller.setDanmakuSpeed(0);
    controller.setAutoGift(true);
    expect(controller.state.display.autoGift, isFalse);

    controller.setDanmakuSpeed(1);
    controller.setAutoGift(true);
    expect(controller.state.display.autoGift, isTrue);
    controller.setAutoGift(false);
    expect(controller.state.display.autoGift, isFalse);
  });

  test('saveCustomDanmaku stores valid lines and rejects invalid ones', () {
    final error = controller.saveCustomDanmaku('1@2@3@4@昵称@内容');
    expect(error, isNotNull);
    expect(error!.line, 1);
    expect(controller.state.customDanmaku, isNull);

    final ok = controller.saveCustomDanmaku('75@0@0@1@极光之恋@你好啊');
    expect(ok, isNull);
    expect(controller.state.customDanmaku!.single.nickname, '极光之恋');

    controller.restoreCustomDanmaku();
    expect(controller.state.customDanmaku, isNull);
  });

  test('persists state after debounce and flush completes save', () async {
    controller.update((s) => s.copyWith(captureInput: 'abc'));
    await controller.flush();
    expect(store.stored?.captureInput, 'abc');
    expect(store.saveCount, 1);
  });

  test('load restores persisted state', () async {
    store.stored = RoomState.initial()
        .copyWith(anchor: const AnchorState(nickname: '已保存'));
    await controller.load();
    expect(controller.state.anchor.nickname, '已保存');
  });
}
