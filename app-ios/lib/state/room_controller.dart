import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/custom_danmaku.dart';
import '../models/enums.dart';
import '../models/captured_room.dart';
import '../models/room_state.dart';
import '../services/capture_log_service.dart';
import '../services/danmaku_engine.dart';
import '../services/level_config.dart';
import '../services/web_live_video_stub.dart'
    if (dart.library.js_interop) '../services/web_live_video_web.dart';

abstract class RoomStateStore {
  Future<RoomState?> load();
  Future<void> save(RoomState state);
}

/// Holds the single source of truth for the live room and console settings.
class RoomController extends ChangeNotifier {
  RoomController(
    this._store, {
    this.debounce = const Duration(milliseconds: 300),
    RoomState? initial,
  }) : _state = initial ?? RoomState.initial();

  final RoomStateStore _store;
  final Duration debounce;
  RoomState _state;
  Timer? _saveTimer;
  bool _disposed = false;
  final StreamController<DanmakuItem> _myDanmaku =
      StreamController<DanmakuItem>.broadcast();
  List<CapturedRoom> _rooms = const [];
  int _roomIndex = -1;

  RoomState get state => _state;
  Stream<DanmakuItem> get myDanmakuStream => _myDanmaku.stream;
  List<CapturedRoom> get rooms => List.unmodifiable(_rooms);
  int get roomIndex => _roomIndex;
  CapturedRoom? get currentRoom =>
      _roomIndex >= 0 && _roomIndex < _rooms.length ? _rooms[_roomIndex] : null;

  /// Stores rooms parsed by 多直播解析 and switches to the latest one.
  void setCapturedRooms(List<CapturedRoom> rooms) {
    _rooms = List.unmodifiable(rooms);
    _roomIndex = _rooms.isEmpty ? -1 : 0;
    final first = currentRoom;
    if (first != null) _applyCapturedRoom(first);
    notifyListeners();
  }

  bool nextRoom() {
    if (_roomIndex + 1 >= _rooms.length) return false;
    _roomIndex += 1;
    _applyCapturedRoom(_rooms[_roomIndex]);
    notifyListeners();
    return true;
  }

  bool prevRoom() {
    if (_roomIndex <= 0) return false;
    _roomIndex -= 1;
    _applyCapturedRoom(_rooms[_roomIndex]);
    notifyListeners();
    return true;
  }

  /// 直接切换到第 [index] 个已采集直播间（直播广场弹层里点选）。
  bool selectRoom(int index) {
    if (index < 0 || index >= _rooms.length || index == _roomIndex) {
      return false;
    }
    _roomIndex = index;
    _applyCapturedRoom(_rooms[_roomIndex]);
    notifyListeners();
    return true;
  }

  void latestRoom() {
    if (_rooms.isEmpty) return;
    _roomIndex = _rooms.length - 1;
    _applyCapturedRoom(_rooms[_roomIndex]);
    notifyListeners();
  }

  /// Applies a freshly captured Douyin room (single capture uses this too).
  void applyCapturedRoom(CapturedRoom room) => _applyCapturedRoom(room);

  /// 长时间退出直播间后再回来：不再重抓直播画面，清掉采集状态并回退到默认壁纸。
  void resetCapturedToWallpaper() {
    _rooms = const [];
    _roomIndex = -1;
    update(
      (s) => s.copyWith(
        background: const BackgroundState(),
        capturedRoomId: '',
        capturedInput: '',
      ),
    );
  }

  void _applyCapturedRoom(CapturedRoom room) {
    final String streamPath;
    final isIOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    if (kIsWeb) {
      streamPath = room.webStreamUrl(preferHls: preferNativeHlsOnWeb());
    } else {
      streamPath = room.nativeStreamUrl(isIOS: isIOS);
    }
    CaptureLogService.instance.setCaptureContext(
      input: room.input,
      roomId: room.roomId,
      webRid: room.webRid,
      nickname: room.nickname,
    );
    if (streamPath.isEmpty) {
      unawaited(
        CaptureLogService.instance.log(
          'capture_no_stream',
          '未获取到直播画面地址',
          level: 'warn',
          input: room.input,
          detail: {
            'roomId': room.roomId,
            'webRid': room.webRid,
            'hasStreamUrl': room.streamUrl.isNotEmpty,
            'hasHlsUrl': room.hlsUrl.isNotEmpty,
            'hasFlvUrl': room.flvUrl.isNotEmpty,
          },
        ),
      );
    }
    update(
      (s) => s.copyWith(
        // douyinLive 实时弹幕按 web_rid 连接；缺失时退回 roomId。
        capturedRoomId: room.webRid.isNotEmpty ? room.webRid : room.roomId,
        capturedInput: room.input.trim(),
        anchor:
            room.nickname.isNotEmpty ||
                room.avatarUrl.isNotEmpty ||
                room.likes != null
            ? s.anchor.copyWith(
                nickname: room.nickname.isNotEmpty
                    ? room.nickname
                    : s.anchor.nickname,
                avatarPath: room.avatarUrl.isNotEmpty
                    ? room.avatarUrl
                    : s.anchor.avatarPath,
                // Parse results without host_likes show "0本场点赞" (原版 JN 重置为 0).
                likes: room.likes ?? 0,
              )
            : s.anchor,
        viewers: ViewersState(
          // 采集到真实在线人数（>0）才覆盖；缺失时保持当前值（默认 100000）。
          onlineCount: (room.userCount ?? 0) > 0
              ? room.userCount!
              : s.viewers.onlineCount,
          // 榜1固定是当前登录用户自己的头像，采集到的观众头像只填榜2/榜3。
          avatarPaths: [
            if ((s.me.avatarPath ?? '').isNotEmpty) s.me.avatarPath,
            if (room.viewerAvatars != null && room.viewerAvatars!.length > 1)
              room.viewerAvatars![1]
            else if (s.viewers.avatarPaths.length > 1)
              s.viewers.avatarPaths[1],
            if (room.viewerAvatars != null && room.viewerAvatars!.length > 2)
              room.viewerAvatars![2]
            else if (s.viewers.avatarPaths.length > 2)
              s.viewers.avatarPaths[2],
          ],
        ),
        background: streamPath.isNotEmpty
            ? BackgroundState(kind: BackgroundKind.video, path: streamPath)
            : s.background,
      ),
    );
  }

  /// Sends a local "me" danmaku (used by the emoji panel / chat input).
  /// 统一设置粉丝团徽章：主播粉丝牌与「我的信息」粉丝团共用同一等级/样式。
  void setFanBadge({required int level, required int version}) {
    final lv = level.clamp(0, 20);
    final ver = version.clamp(1, 2);
    update(
      (s) => s.copyWith(
        anchor: s.anchor.copyWith(fanClubLevel: lv, fanBadgeVersion: ver),
        me: s.me.copyWith(fanLevel: lv, fanBadgeVersion: ver),
      ),
    );
  }

  /// 送礼消耗钻石后累计等级经验，并按原版 1.1.55 的 level_exp 阈值表自动
  /// 升级（消耗的钻石即等级经验）；升级时发出一条系统弹幕
  /// 「恭喜 <昵称> 刚刚升级至 Lv.<新等级>」。
  Future<void> addLevelExp(int diamonds) async {
    if (diamonds <= 0 || _disposed) return;
    final table = await LevelConfig.load();
    if (table.length <= 1 || _disposed) return;
    final me = _state.me;
    // 兼容控制台手动设置的等级：经验至少从当前等级的阈值起步。
    final floor = LevelConfig.expForLevel(table, me.level);
    final base = me.levelExp > floor ? me.levelExp : floor;
    final nextExp = base + diamonds;
    final computed = LevelConfig.levelForExp(table, nextExp);
    final nextLevel = computed > me.level ? computed : me.level;
    if (nextExp == me.levelExp && nextLevel == me.level) return;
    update(
      (s) => s.copyWith(
        me: s.me.copyWith(level: nextLevel, levelExp: nextExp),
      ),
    );
    if (nextLevel > me.level && !_disposed) {
      final nick = _state.me.nickname.trim();
      _myDanmaku.add(
        DanmakuItem(
          level: nextLevel,
          fanClub: _state.me.fanLevel,
          isVip: _state.me.isMember,
          rankTier: _state.me.memberTier,
          isAdmin: _state.me.isAdmin,
          nickname: (nick.isEmpty || nick == '我') ? '' : nick,
          content: '__LEVEL_UP__:$nextLevel',
          isSelf: true,
        ),
      );
    }
  }

  void sendMyDanmaku(String content) {
    final text = content.trim();
    if (text.isEmpty || _disposed) return;
    final nick = _state.me.nickname.trim();
    _myDanmaku.add(
      DanmakuItem(
        level: _state.me.level,
        fanClub: _state.me.fanLevel,
        isVip: _state.me.isMember,
        rankTier: _state.me.memberTier,
        isAdmin: _state.me.isAdmin,
        nickname: (nick.isEmpty || nick == '我') ? '' : nick,
        content: text,
        isSelf: true,
      ),
    );
  }

  Future<void> load() async {
    try {
      final loaded = await _store.load();
      if (loaded != null && !_disposed) {
        _state = _sanitizeBackgroundForPlatform(loaded);
        notifyListeners();
      }
    } catch (_) {
      // Corrupt or unreadable state falls back to defaults.
    }
  }

  void update(
    RoomState Function(RoomState state) transform, {
    bool persist = true,
  }) {
    _state = transform(_state);
    notifyListeners();
    if (persist) _scheduleSave();
  }

  void setAutoGift(bool value) {
    if (value && _state.display.danmakuSpeed <= 0) return;
    update((s) => s.copyWith(display: s.display.copyWith(autoGift: value)));
  }

  void setExhibit({bool? basic, bool? classic, bool? selected}) {
    update((s) {
      var d = s.display;
      if (basic != null) {
        d = d.copyWith(
          basicExhibit: basic,
          classicExhibit: basic ? false : d.classicExhibit,
          selectedExhibit: basic ? false : d.selectedExhibit,
        );
      }
      if (classic != null) {
        d = d.copyWith(
          classicExhibit: classic,
          basicExhibit: classic ? false : d.basicExhibit,
          selectedExhibit: classic ? false : d.selectedExhibit,
        );
      }
      if (selected != null) {
        d = d.copyWith(
          selectedExhibit: selected,
          basicExhibit: selected ? false : d.basicExhibit,
          classicExhibit: selected ? false : d.classicExhibit,
        );
      }
      return s.copyWith(display: d);
    });
  }

  void setEnterNotice(bool value) {
    update((s) => s.copyWith(display: s.display.copyWith(enterNotice: value)));
  }

  void setHideAvatar(bool value) {
    update((s) => s.copyWith(display: s.display.copyWith(hideAvatar: value)));
  }

  void setPkDuration(int minutes) {
    final clamped = minutes.clamp(1, 60);
    update(
      (s) =>
          s.copyWith(display: s.display.copyWith(pkDurationMinutes: clamped)),
    );
  }

  void toggleSingleVote() {
    update((s) {
      if (s.pkMode == PkMode.singleVote) {
        return s.copyWith(pkMode: PkMode.none);
      }
      // 常规 PK 不支持语音厅画面.
      if (s.group.mode == GroupMode.voiceHall) return s;
      return s.copyWith(pkMode: PkMode.singleVote);
    });
  }

  void toggleTeamPk() {
    update(
      (s) => s.copyWith(
        pkMode: s.pkMode == PkMode.teamDouble ? PkMode.none : PkMode.teamDouble,
      ),
    );
  }

  void setLivePk(PkMode mode) {
    assert(mode == PkMode.liveDouble || mode == PkMode.liveQuad);
    update((s) {
      final next = s.pkMode == mode ? PkMode.none : mode;
      // 四人 PK 需使用系统弹幕；常规 PK 与语音厅互斥.
      final bool quad = next == PkMode.liveQuad;
      final bool enteringLivePk =
          next == PkMode.liveDouble || next == PkMode.liveQuad;
      final bool newSession = enteringLivePk && next != s.pkMode;
      final int now = DateTime.now().millisecondsSinceEpoch;
      return s.copyWith(
        pkMode:
            (s.group.mode == GroupMode.voiceHall && next == PkMode.singleVote)
            ? PkMode.none
            : next,
        danmakuMode: quad ? DanmakuMode.system : s.danmakuMode,
        pkStartedAtMs: newSession
            ? now
            : (next == PkMode.none ? 0 : s.pkStartedAtMs),
        pkBonusConsumed: newSession
            ? false
            : (next == PkMode.none ? false : s.pkBonusConsumed),
        pkEndAcknowledged: newSession
            ? false
            : (next == PkMode.none ? false : s.pkEndAcknowledged),
      );
    });
  }

  /// 保存「选择PK图标」弹窗中选择的红方/蓝方 PK 图标（1.1.55 常规 PK）。
  void setRegularPkIcons({required String red, required String blue}) {
    update((s) => s.copyWith(regularPkRedIcon: red, regularPkBlueIcon: blue));
  }

  /// 兼容旧存档：已处于双人/四人 PK 但没有开始时间时，以当前时间作为开始。
  void ensureLivePkSession() {
    final s = state;
    if ((s.pkMode == PkMode.liveDouble || s.pkMode == PkMode.liveQuad) &&
        s.pkStartedAtMs <= 0) {
      update(
        (st) => st.copyWith(
          pkStartedAtMs: DateTime.now().millisecondsSinceEpoch,
          pkBonusConsumed: false,
          pkEndAcknowledged: false,
        ),
      );
    }
  }

  /// 控制台「清空血条」：分数归零；双人/四人 PK 重新开始一轮倒计时与加成，
  /// 团播双人PK 清空左右 amount 并重开一轮（对齐 1.1.55）。
  void clearTeamPkScores() {
    final now = DateTime.now().millisecondsSinceEpoch;
    update((s) {
      final live = s.pkMode == PkMode.liveDouble || s.pkMode == PkMode.liveQuad;
      return s.copyWith(
        teamPk: s.teamPk.copyWith(leftScore: 0, rightScore: 0),
        pkStartedAtMs: live ? now : s.pkStartedAtMs,
        pkBonusConsumed: false,
        pkEndAcknowledged: false,
        dualPkLeftAmount: 0,
        dualPkRightAmount: 0,
        dualPkRoundStartMs: s.dualPkEnabled ? now : s.dualPkRoundStartMs,
      );
    });
  }

  /// 第 9 节「团播双人pk血条」开关（1.1.55 console_dual_pk_enabled，独立于 pkMode）。
  void toggleDualPk() {
    final now = DateTime.now().millisecondsSinceEpoch;
    update((s) {
      final next = !s.dualPkEnabled;
      return s.copyWith(
        dualPkEnabled: next,
        dualPkRoundStartMs: next ? now : s.dualPkRoundStartMs,
        dualPkLeftAmount: next ? s.dualPkLeftAmount : 0,
        dualPkRightAmount: next ? s.dualPkRightAmount : 0,
      );
    });
  }

  /// 团播双人PK 每轮 60 秒结束时结算：左方分数更高则连胜 +1，比分清零开始下一轮。
  void finalizeDualPkRound() {
    if (!state.dualPkEnabled) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    update((s) {
      if (!s.dualPkEnabled) return s;
      final leftWon = s.dualPkLeftAmount > s.dualPkRightAmount;
      return s.copyWith(
        dualPkLeftWinCount: s.dualPkLeftWinCount + (leftWon ? 1 : 0),
        dualPkLeftAmount: 0,
        dualPkRightAmount: 0,
        dualPkRoundStartMs: now,
      );
    });
  }

  void setGroupMode(GroupMode mode) {
    assert(mode != GroupMode.none);
    update((s) {
      final next = s.group.mode == mode ? GroupMode.none : mode;
      var d = s.display;
      if (next != GroupMode.none) {
        d = d.copyWith(cart: false);
      }
      // 常规 PK 不支持语音厅画面.
      final pk = (next == GroupMode.voiceHall && s.pkMode == PkMode.singleVote)
          ? PkMode.none
          : s.pkMode;
      return s.copyWith(
        group: s.group.copyWith(mode: next),
        display: d,
        pkMode: pk,
      );
    });
  }

  void setCart(bool value) {
    update((s) {
      var g = s.group;
      if (value) {
        g = g.copyWith(mode: GroupMode.none);
      }
      return s.copyWith(
        display: s.display.copyWith(cart: value),
        group: g,
      );
    });
  }

  void setDanmakuSpeed(double value) {
    final clamped = value.clamp(0.0, 4.0).toDouble();
    update(
      (s) => s.copyWith(
        display: s.display.copyWith(
          danmakuSpeed: clamped,
          autoGift: clamped == 0 ? false : s.display.autoGift,
        ),
      ),
    );
  }

  void setDanmakuInterval(int ms) {
    final clamped = ms.clamp(2000, 5000);
    update(
      (s) =>
          s.copyWith(display: s.display.copyWith(danmakuIntervalMs: clamped)),
    );
  }

  /// Validates and enables custom danmaku. Returns the parse error, if any.
  CustomDanmakuParseException? saveCustomDanmaku(String text) {
    try {
      final items = parseCustomDanmaku(text);
      if (items.isEmpty) {
        return const CustomDanmakuParseException(1, '请至少输入一条弹幕');
      }
      update((s) => s.copyWith(customDanmaku: List.unmodifiable(items)));
      return null;
    } on CustomDanmakuParseException catch (e) {
      return e;
    }
  }

  void restoreCustomDanmaku() {
    update((s) => s.copyWith(clearCustomDanmaku: true));
  }

  void setCleanScreen(bool value) {
    update((s) => s.copyWith(display: s.display.copyWith(cleanScreen: value)));
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(debounce, _saveNow);
  }

  static bool _isBlobUri(String? path) =>
      path != null && path.startsWith('blob:');

  RoomState _sanitizeBackgroundForPlatform(RoomState state) {
    if (!kIsWeb) return state;
    final bg = state.background;
    final cleanPlaylist = bg.playlist
        .where((item) => !_isBlobUri(item.path))
        .toList();
    final hasBlob =
        _isBlobUri(bg.path) || cleanPlaylist.length != bg.playlist.length;
    if (!hasBlob) return state;
    if (cleanPlaylist.isNotEmpty) {
      final first = cleanPlaylist.first;
      return state.copyWith(
        background: BackgroundState(
          kind: first.kind,
          path: first.path,
          loopMuted: first.loopMuted,
          playlist: cleanPlaylist,
        ),
      );
    }
    return state.copyWith(background: const BackgroundState());
  }

  Future<void> _saveNow() async {
    try {
      await _store.save(_sanitizeBackgroundForPlatform(_state));
    } catch (_) {
      // Persistence failures must not break the live UI.
    }
  }

  Future<void> flush() async {
    _saveTimer?.cancel();
    await _saveNow();
  }

  @override
  void dispose() {
    _disposed = true;
    _saveTimer?.cancel();
    _myDanmaku.close();
    super.dispose();
  }
}
