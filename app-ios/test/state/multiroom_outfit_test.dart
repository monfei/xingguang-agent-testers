import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/captured_room.dart';
import 'package:xingguangzhilian/models/enums.dart';
import 'package:xingguangzhilian/services/gift_catalog_service.dart';
import 'package:xingguangzhilian/services/gift_controller.dart';
import 'package:xingguangzhilian/state/room_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/gift_fakes.dart';
import '../helpers/test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('multi-room parse switches rooms and updates background', () async {
    final controller =
        RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(controller.dispose);
    final rooms = [
      const CapturedRoom(
          input: 'a', roomId: '1001', nickname: '主播A', streamUrl: 'https://x/a.flv'),
      const CapturedRoom(
          input: 'b', roomId: '1002', nickname: '主播B', streamUrl: 'https://x/b.flv'),
      const CapturedRoom(
          input: 'c', roomId: '1003', nickname: '主播C', streamUrl: 'https://x/c.flv'),
    ];
    controller.setCapturedRooms(rooms);
    expect(controller.rooms.length, 3);
    expect(controller.roomIndex, 0);
    expect(controller.state.capturedRoomId, '1001');
    expect(controller.state.background.kind, BackgroundKind.video);
    expect(controller.state.background.path, 'https://x/a.flv');
    expect(controller.state.anchor.nickname, '主播A');

    expect(controller.nextRoom(), isTrue);
    expect(controller.state.capturedRoomId, '1002');
    expect(controller.state.anchor.nickname, '主播B');
    expect(controller.nextRoom(), isTrue);
    expect(controller.nextRoom(), isFalse);
    expect(controller.prevRoom(), isTrue);
    expect(controller.state.capturedRoomId, '1002');
    controller.latestRoom();
    expect(controller.roomIndex, 2);
    expect(controller.state.background.path, 'https://x/c.flv');
    await controller.flush();
  });

  test('captured room prefers webRid for danmaku and parses/edits likes', () async {
    final room = CapturedRoom.fromParseData('link', {
      'room': {
        'roomId': '7123456789012345678',
        'webRid': '59288147052',
        'nickname': '抖音汽车',
        'host_likes': 40058,
        'likes': 40058,
      },
    });
    expect(room.webRid, '59288147052');
    expect(room.likes, 40058);
    final controller =
        RoomController(MemoryRoomStore(), debounce: Duration.zero);
    addTearDown(controller.dispose);
    controller.applyCapturedRoom(room);
    expect(controller.state.capturedRoomId, '59288147052');
    expect(controller.state.anchor.nickname, '抖音汽车');
    expect(controller.state.anchor.likes, 40058);
    // 主播点赞数可手动修改（控制台 3 主播信息 / 主播信息弹窗）。
    controller.update(
      (s) => s.copyWith(anchor: s.anchor.copyWith(likes: 99999)),
    );
    expect(controller.state.anchor.likes, 99999);
    await controller.flush();
  });

  test('gameplay/discover sub filters follow original name rules', () async {
    SharedPreferences.setMockInitialValues({});
    final catalog = await GiftCatalogService().load();
    final dress = catalog.gameplayItems(0);
    final decor = catalog.gameplayItems(1);
    final fun = catalog.gameplayItems(2);
    expect(dress, isNotEmpty);
    expect(dress.every((g) => GiftCatalog.isDressGift(g.name)), isTrue);
    expect(decor.every((g) => GiftCatalog.isDecorGift(g.name)), isTrue);
    expect(dress.map((g) => g.name), contains('白纱之约'));
    expect(fun.length, greaterThan(0));
    expect(
      fun.every((g) =>
          !GiftCatalog.isDressGift(g.name) && !GiftCatalog.isDecorGift(g.name)),
      isTrue,
    );

    final discover = catalog.itemsByDirectory['discover']!;
    final love = catalog.filterDiscover(discover, 3);
    expect(love.every((g) => GiftCatalog.isLoveGift(g.name)), isTrue);
    final fresh = catalog.filterDiscover(discover, 2);
    expect(
      fresh.every((g) =>
          !GiftCatalog.isDecorGift(g.name) && !GiftCatalog.isLoveGift(g.name)),
      isTrue,
    );
    expect(catalog.filterDiscover(discover, 0).length, discover.length);
  });

  test('unlocking outfits persists in preferences', () async {
    SharedPreferences.setMockInitialValues({});
    final session = await loggedInSession(diamonds: 1000);
    final gc = GiftController(
      session: session,
      benefits: FakeBenefitsService(balance: 1000),
      catalogService: GiftCatalogService(),
    );
    addTearDown(gc.dispose);
    await gc.init();
    await gc.unlockOutfit('荣耀战袍');
    await gc.unlockOutfit('荣耀战袍');
    await gc.unlockOutfit('水晶战袍');
    expect(gc.unlockedOutfits, ['荣耀战袍', '水晶战袍']);
    final prefs = await SharedPreferences.getInstance();
    expect(jsonDecode(jsonEncode(prefs.getStringList(GiftController.outfitsPrefsKey))),
        ['荣耀战袍', '水晶战袍']);
  });
}
