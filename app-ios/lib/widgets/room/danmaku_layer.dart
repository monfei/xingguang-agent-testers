import 'dart:async';
import 'dart:convert' show jsonDecode;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:provider/provider.dart';

import '../../data/system_danmaku_data.dart';
import '../../models/enums.dart';
import '../../models/gift.dart';
import '../../services/danmaku_engine.dart';
import '../../services/gift_controller.dart';
import '../../services/realtime_danmaku_service.dart';
import '../../state/room_controller.dart';
import '../../state/session_controller.dart';
import '../gift_icon.dart';

class _DanmakuEntry {
  _DanmakuEntry(this.id, this.item);

  final int id;
  final DanmakuItem item;
}

/// Bottom-left chat feed ("发言送礼" list).
///
/// Layout and bubble styles follow the original v1.1.60 room: a left-aligned
/// scrolling list (newest at the bottom, up to 200 rows) where each row is a
/// dark translucent rounded bubble with [level icon | fan badge | member/admin
/// icons] + nickname + content; own messages use a darker bubble and a gold
/// gift line `送出<gift> [icon] xN` (no "我" prefix before the nickname).
class DanmakuLayer extends StatefulWidget {
  const DanmakuLayer({
    super.key,
    required this.controller,
    this.engine,
    this.realtime,
  });

  final RoomController controller;
  final DanmakuEngine? engine;
  final RealtimeDanmakuService? realtime;

  /// 弹幕区固定展示 9 排，高度由每排弹幕的实际高度计算（不再写死 240）。
  static const int visibleRows = 9;

  /// 顶部渐隐遮罩：弹幕往上滚出时逐渐变透明（对齐原版 1.1.55 的渐隐效果），
  /// 而不是在列表上沿被直接硬裁切。
  static const LinearGradient topFadeGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0x00FFFFFF),
      Color(0x66FFFFFF),
      Color(0xFFFFFFFF),
      Color(0xFFFFFFFF),
    ],
    stops: [0.0, 0.06, 0.20, 1.0],
  );

  /// 计算 9 排弹幕所需高度：等级徽章/文字行高取较大值 + 气泡上下内边距 6 +
  /// 行间距 3。屏宽变化或系统字体缩放时自动适配，避免顶部露出半排。
  static double heightFor(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final q = 15 * math.min(screenWidth, 430) / 390;
    final textHeight = 13 * 1.23 * textScale;
    final rowHeight = math.max(q, textHeight) + 4 + 2;
    return rowHeight * visibleRows;
  }

  @override
  State<DanmakuLayer> createState() => _DanmakuLayerState();
}

class _DanmakuLayerState extends State<DanmakuLayer> {
  static const int _maxVisible = 200;
  static const String _welcomeNotice =
      '欢迎来到直播间！抖音严禁未成年人直播或礼物消费。严禁违法违规、低俗色情、吸烟酗酒、人身伤害等直播内容。理性消费，如主播在直播中以不当方式诱导消费，请谨慎辨别。切勿私下交易，以防人身财产损失，谨防网络诈骗。';

  late final DanmakuEngine _engine = widget.engine ?? DanmakuEngine();
  final math.Random _random = math.Random();
  Timer? _timer;
  final List<_DanmakuEntry> _entries = [];
  int _nextId = 0;
  int _customIndex = 0;
  int? _lastBaseMs;
  double? _lastSpeed;
  DanmakuMode? _lastMode;
  StreamSubscription<DanmakuItem>? _realtimeSub;
  StreamSubscription<DanmakuItem>? _mySub;
  GiftController? _giftController;
  SessionController? _session;
  int _lastGiftLen = 0;
  Map<String, int> _emojiIndex = const {};

  @override
  void initState() {
    super.initState();
    _entries.add(
      _DanmakuEntry(
        _nextId++,
        const DanmakuItem(
          level: 0,
          fanClub: 0,
          isVip: false,
          isAdmin: false,
          nickname: '',
          content: _welcomeNotice,
          isNotice: true,
        ),
      ),
    );
    widget.controller.addListener(_onStateChanged);
    try {
      _giftController = Provider.of<GiftController>(context, listen: false);
      _lastGiftLen = _giftController!.sentRecords.length;
      _giftController!.addListener(_onGiftChanged);
    } catch (_) {
      _giftController = null;
    }
    try {
      _session = Provider.of<SessionController>(context, listen: false);
    } catch (_) {
      _session = null;
    }
    _realtimeSub = widget.realtime?.stream.listen((item) {
      if (!mounted) return;
      if (widget.controller.state.danmakuMode != DanmakuMode.realtime) return;
      _addItem(item);
    });
    _mySub = widget.controller.myDanmakuStream.listen((item) {
      if (!mounted) return;
      _addItem(item);
    });
    _loadEmojiConfig();
    _restartTimer();
  }

  Future<void> _loadEmojiConfig() async {
    try {
      // 不使用 rootBundle 字符串缓存：避免上一个页面加载到一半就销毁时，
      // 后续页面拿到永远不完成的缓存 Future，导致表情一直显示原始 [名称]。
      final raw = await rootBundle.loadString(
        'assets/config/emoji_faces.json',
        cache: false,
      );
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final index = <String, int>{
        for (var i = 0; i < decoded.length; i++) '${decoded[i]}': i,
      };
      if (!mounted) return;
      setState(() => _emojiIndex = index);
    } catch (_) {
      // Emoji rendering is optional; raw [name] text is shown without config.
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onStateChanged);
    _giftController?.removeListener(_onGiftChanged);
    _realtimeSub?.cancel();
    _mySub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  void _onStateChanged() {
    _restartTimer();
    if (mounted) setState(() {});
  }

  void _restartTimer() {
    final display = widget.controller.state.display;
    final speed = display.danmakuSpeed;
    final baseMs = display.danmakuIntervalMs;
    final mode = widget.controller.state.danmakuMode;
    if (_lastBaseMs == baseMs &&
        _lastSpeed == speed &&
        _lastMode == mode &&
        _timer != null) {
      return;
    }
    _lastBaseMs = baseMs;
    _lastSpeed = speed;
    _lastMode = mode;
    _timer?.cancel();
    _timer = null;
    if (mode != DanmakuMode.system) return;
    _scheduleNext();
  }

  void _scheduleNext() {
    if (!mounted) return;
    final display = widget.controller.state.display;
    final speed = display.danmakuSpeed;
    if (speed <= 0) return;
    // Random interval within [2000, 5000] ms per the console description,
    // shortened as the danmaku speed multiplier increases.
    final jitter = 2000 + _random.nextInt(3001);
    final interval = _engine.spawnInterval(baseMs: jitter, speed: speed);
    _timer = Timer(interval, () {
      _spawn();
      _scheduleNext();
    });
  }

  void _spawn() {
    if (!mounted) return;
    if (widget.controller.state.danmakuMode != DanmakuMode.system) return;
    final state = widget.controller.state;
    final custom = state.customDanmaku;
    final display = state.display;
    DanmakuItem item;
    if (custom != null && custom.isNotEmpty) {
      item = DanmakuItem.fromCustom(custom[_customIndex % custom.length]);
      _customIndex++;
    } else {
      final anchorName = state.anchor.nickname.trim();
      _engine.hostNickname = anchorName.isEmpty ? '主播' : anchorName;
      final base = _engine.nextSystem();
      if (display.enterNotice && _random.nextInt(4) == 0) {
        item = DanmakuItem(
          level: 0,
          fanClub: 0,
          isVip: false,
          isAdmin: false,
          nickname: base.nickname,
          content: '来了',
        );
      } else if (display.anonymous) {
        item = DanmakuItem(
          level: base.level,
          fanClub: base.fanClub,
          isVip: base.isVip,
          rankTier: base.rankTier,
          isAdmin: base.isAdmin,
          hasMember: base.hasMember,
          isHost: base.isHost,
          nickname: '匿名用户',
          content: base.content,
        );
      } else if (display.autoGift && _random.nextInt(100) < 35) {
        // 1.1.55 控制台「自动送礼」：机器人用 小心心/玫瑰/抖音/人气票 送礼，
        // 在弹幕区生成送礼消息（图标 assets/emoji/<礼物名>.png）。
        final giftName = robotGiftNames[_random.nextInt(robotGiftNames.length)];
        final nick =
            fakeUserNicknames[_random.nextInt(fakeUserNicknames.length)];
        item = DanmakuItem(
          level: base.level,
          fanClub: base.fanClub,
          isVip: base.isVip,
          rankTier: base.rankTier,
          isAdmin: base.isAdmin,
          hasMember: base.hasMember,
          nickname: nick,
          content: '送出$giftName',
          giftName: giftName,
          giftIcon: 'assets/emoji/$giftName.png',
          giftCount: 1 + _random.nextInt(9),
        );
      } else {
        item = base;
      }
    }
    _addItem(item);
  }

  void _onGiftChanged() {
    final gc = _giftController;
    if (!mounted || gc == null) return;
    final records = gc.sentRecords;
    if (records.length <= _lastGiftLen) {
      _lastGiftLen = records.length;
      return;
    }
    final added = records.length - _lastGiftLen;
    _lastGiftLen = records.length;
    final nickname = (_session?.user?.nickname ?? '').trim();
    final localNickname = widget.controller.state.me.nickname.trim();
    final sender = nickname.isNotEmpty
        ? nickname
        : (localNickname.isEmpty ? '我' : localNickname);
    final me = widget.controller.state.me;
    setState(() {
      for (var i = added - 1; i >= 0; i--) {
        if (i >= records.length) continue;
        final GiftSentRecord record = records[i];
        _append(
          DanmakuItem(
            level: me.level,
            fanClub: me.fanLevel,
            isVip: me.isMember,
            rankTier: me.memberTier,
            isAdmin: me.isAdmin,
            hasMember: me.isMember,
            nickname: sender,
            content: '送出${record.giftName}',
            isSelf: true,
            giftName: record.giftName,
            giftIcon: record.imageAsset,
            giftCount: record.count,
          ),
        );
      }
    });
  }

  void _addItem(DanmakuItem item) {
    if (!mounted) return;
    setState(() => _append(item));
  }

  void _append(DanmakuItem item) {
    _entries.add(_DanmakuEntry(_nextId++, item));
    while (_entries.length > _maxVisible) {
      _entries.removeAt(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      key: const Key('danmakuFadeMask'),
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) =>
          DanmakuLayer.topFadeGradient.createShader(bounds),
      child: ListView.builder(
        reverse: true,
        padding: EdgeInsets.zero,
        physics: const ClampingScrollPhysics(),
        itemCount: _entries.length,
        itemBuilder: (context, index) {
          final entry = _entries[_entries.length - 1 - index];
          return _MessageRow(
            key: ValueKey(entry.id),
            item: entry.item,
            emojiIndex: _emojiIndex,
          );
        },
      ),
    );
  }
}

class _MessageRow extends StatelessWidget {
  const _MessageRow({
    super.key,
    required this.item,
    this.emojiIndex = const {},
  });

  final DanmakuItem item;

  /// 表情名 → 原版表情图（chat71 目录序号，来自 emoji_faces.json，共 214 个）。
  final Map<String, int> emojiIndex;

  // 原版表情贴纸映射（B.y5: 酷/感谢/厉害了/威武霸气 → console/1..4.png）。
  static const Map<String, int> _stickers = {
    '酷': 1,
    '感谢': 2,
    '厉害了': 3,
    '威武霸气': 4,
  };

  Widget _assetOrGone(String path, double height, {double? width}) {
    return Image.asset(
      path,
      height: height,
      width: width,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
  }

  static final RegExp _emojiToken = RegExp(r'\[([^\[\]]{1,12})\]');

  List<InlineSpan> _buildContentSpans(String content) {
    final result = <InlineSpan>[];
    var cursor = 0;
    for (final match in _emojiToken.allMatches(content)) {
      final name = match.group(1)!;
      final index = emojiIndex[name];
      if (index == null) continue;
      if (match.start > cursor) {
        result.add(TextSpan(text: content.substring(cursor, match.start)));
      }
      result.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1),
            child: _assetOrGone('assets/chat71/$index.png', 19, width: 19),
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < content.length) {
      result.add(TextSpan(text: content.substring(cursor)));
    }
    return result;
  }

  Widget _giftIcon(String? icon, double size) {
    final value = icon ?? '';
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return Image.network(
        value,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    }
    if (value.startsWith('assets/')) {
      return _assetOrGone(value, size, width: size);
    }
    if (value.isEmpty || !value.contains('/')) {
      return const SizedBox.shrink();
    }
    return GiftIcon(
      iconKey: value,
      width: size,
      height: size,
      fallbackIconSize: size,
      fallbackColor: const Color(0xFFFFE39A),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (item.isNotice) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Container(
            key: const Key('danmakuNotice'),
            // 对齐抖音：欢迎/安全提示气泡约 0.76 屏宽、浅青色文字、字号略大。
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.76,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: const Color.fromRGBO(36, 39, 55, 0.34),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              item.content,
              style: const TextStyle(
                color: Color(0xFF9EE4F8),
                fontSize: 13.5,
                height: 1.5,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        ),
      );
    }
    final self = item.isSelf;
    final gift = item.giftName != null;
    final badges = <Widget>[];

    // 对齐抖音弹幕徽章：荣誉等级必有，其后依次是 璀璨段位（部分用户没有）、
    // 粉丝团（部分用户没有）、管理；高度随屏宽缩放，基准 15dp。
    final screenWidth = MediaQuery.of(context).size.width;
    final q = 15 * math.min(screenWidth, 430) / 390;
    if (item.level >= 1 && item.level <= 75) {
      badges.add(
        Padding(
          padding: const EdgeInsets.only(right: 3),
          child: LevelBadge(level: item.level, height: q),
        ),
      );
    }
    // 自己的消息也按「我的信息」设置显示段位/粉丝团/管理徽章（用户要求）。
    if (item.isVip) {
      badges.add(
        Padding(
          padding: const EdgeInsets.only(right: 2),
          child: RankBadge(height: q, tier: item.rankTier),
        ),
      );
    }
    if (item.fanClub >= 1 && item.fanClub <= 20) {
      badges.add(
        Padding(
          padding: const EdgeInsets.only(right: 2),
          child: _assetOrGone('assets/fanlevel/${item.fanClub}.png', 15),
        ),
      );
    }
    // 1.1.55 弹幕徽章：粉丝团之后依次是 会员(member.png) / 管理(admin.png) /
    // 主播(streamer.png)。
    if (item.hasMember) {
      badges.add(
        Padding(
          padding: const EdgeInsets.only(right: 2),
          child: _assetOrGone('assets/console/member.png', 16),
        ),
      );
    }
    if (item.isAdmin) {
      badges.add(_assetOrGone('assets/console/admin.png', 14));
    }
    if (item.isHost) {
      badges.add(
        Padding(
          padding: const EdgeInsets.only(left: 2),
          child: _assetOrGone('assets/room/streamer.png', 15),
        ),
      );
    }

    final spans = <InlineSpan>[];
    final nick = item.nickname;
    // 1.1.55 等级升级系统弹幕：content 为 `__LEVEL_UP__:<新等级>`，
    // 显示为「恭喜 <昵称> 刚刚升级至 Lv.<等级>」。
    final levelUp = !gift && item.content.startsWith('__LEVEL_UP__:')
        ? int.tryParse(item.content.substring('__LEVEL_UP__:'.length))
        : null;
    if (levelUp != null) {
      const goldStyle = TextStyle(
        color: Color(0xFFFFCE73),
        fontWeight: FontWeight.w600,
      );
      spans.add(const TextSpan(text: '恭喜 ', style: goldStyle));
      if (nick.isNotEmpty) {
        spans.add(
          TextSpan(
            text: '$nick ',
            style: const TextStyle(
              color: Color(0xFF96EDFF),
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      }
      spans.add(TextSpan(text: '刚刚升级至 Lv.$levelUp', style: goldStyle));
    } else if (nick.isNotEmpty) {
      // 对齐原版：昵称青色 #96edff；普通弹幕后接 ": "，自己的消息用中文冒号，礼物后接空格。
      final nickText = gift ? '$nick ' : (self ? '$nick：' : '$nick: ');
      spans.add(
        TextSpan(
          text: nickText,
          style: const TextStyle(color: Color(0xFF96EDFF)),
        ),
      );
    }
    if (levelUp != null) {
      // 等级升级行只显示升级文案，不再追加内容。
    } else if (gift) {
      spans.add(
        TextSpan(
          text: '送出${item.giftName}',
          style: const TextStyle(color: Color(0xFFFFE39A)),
        ),
      );
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _giftIcon(item.giftIcon, 16),
                const SizedBox(width: 2),
                Text(
                  'x${item.giftCount ?? 1}',
                  style: const TextStyle(
                    color: Color(0xFFFFE39A),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    height: 1.23,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      final sticker = self ? null : _stickers[item.content];
      if (sticker != null) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _assetOrGone('assets/console/$sticker.png', 26, width: 78),
          ),
        );
      } else {
        // 聊天内容中的 [表情名] 渲染为原版表情图片（chat71/<index>.png），
        // 例如 [调皮] → assets/chat71/11.png。
        spans.addAll(_buildContentSpans(item.content));
      }
    }

    // 对齐抖音直播间样式：默认 13px / 自己的普通消息 14px，
    // 常规字重 w400（抖音弹幕比原版重构的粗体更细），行高 1.23，字间距 0.05。
    final textStyle = TextStyle(
      color: gift ? const Color(0xFFFFE39A) : Colors.white,
      fontSize: self && !gift ? 14 : 13,
      fontWeight: FontWeight.w400,
      height: 1.23,
      letterSpacing: 0.05,
    );

    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 2),
        // 对齐抖音：聊天气泡最宽约 0.76 屏宽，长消息在气泡内换行并保留右侧留白
        //（之前不限宽，超长/多表情消息气泡会一直顶到屏幕右缘）。
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.76,
          ),
          child: Container(
          key: gift ? const Key('giftChatRow') : null,
          padding: EdgeInsets.symmetric(
            horizontal: self ? 9 : 10,
            vertical: self ? 3.5 : 3,
          ),
          decoration: BoxDecoration(
            // 对齐原版：#24273749（0.286）/ 自己 #00000046（0.275），圆角 11 / 13。
            color: self
                ? const Color(0xFF000000).withValues(alpha: 0x46 / 255)
                : const Color(0xFF242737).withValues(alpha: 0x49 / 255),
            borderRadius: BorderRadius.circular(self ? 13 : 11),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ...badges,
              Flexible(
                child: Text.rich(
                  TextSpan(children: spans),
                  style: textStyle,
                  softWrap: true,
                  maxLines: self ? null : 3,
                  overflow: self ? TextOverflow.clip : TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}
