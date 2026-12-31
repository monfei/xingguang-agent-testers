import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/state/room_controller.dart';

import '../helpers/test_harness.dart';

void main() {
  test('four-player PK requires system danmaku', () {
    final c = RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(c.dispose);
    c.update((s) => s.copyWith(danmakuMode: DanmakuMode.realtime));
    c.setLivePk(PkMode.liveQuad);
    expect(c.state.pkMode, PkMode.liveQuad);
    expect(c.state.danmakuMode, DanmakuMode.system);

    c.update((s) => s.copyWith(danmakuMode: DanmakuMode.realtime));
    c.setLivePk(PkMode.liveDouble);
    expect(c.state.pkMode, PkMode.liveDouble);
    expect(c.state.danmakuMode, DanmakuMode.realtime);
  });

  test('regular PK and voice hall are mutually exclusive', () {
    final c = RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(c.dispose);
    c.setGroupMode(GroupMode.voiceHall);
    c.toggleSingleVote();
    expect(c.state.pkMode, PkMode.none);

    c.setGroupMode(GroupMode.voiceHall); // turn off
    c.toggleSingleVote();
    expect(c.state.pkMode, PkMode.singleVote);

    c.setGroupMode(GroupMode.voiceHall);
    expect(c.state.group.mode, GroupMode.voiceHall);
    expect(c.state.pkMode, PkMode.none);
  });
}
