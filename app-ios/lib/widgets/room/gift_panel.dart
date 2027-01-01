import 'dart:async';
import 'dart:convert' show jsonDecode;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api_client.dart';
import '../../core/money_format.dart';
import '../../models/gift.dart';
import '../../pages/exhibition_page.dart';
import '../../pages/recharge_page.dart';
import '../../services/gift_catalog_service.dart';
import '../../services/gift_controller.dart';
import '../../services/level_icon_version.dart';
import '../../state/room_controller.dart';
import '../../state/session_controller.dart';
import '../gift_icon.dart';
import 'gift_combo_button.dart';

Future<void> showGiftPanel(
  BuildContext context, {
  String? initialCategoryId,
}) async {
  // 服务端按账号下发的开关（如苹果审核账号）：禁用时不打开礼物托盘/面板。
  if (context.read<SessionController>().giftTrayDisabled) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => GiftPanel(initialCategoryId: initialCategoryId),
  );
}

class GiftPanel extends StatefulWidget {
  const GiftPanel({super.key, this.initialCategoryId});

  /// 打开时默认选中的分类（如「嘉年华加油!」直接打开嘉年华分类）。
  final String? initialCategoryId;

  @override
  State<GiftPanel> createState() => _GiftPanelState();
}

class _GiftPanelState extends State<GiftPanel> {
  static const Color _panelBg = Color(0xFF161822);

  String? _categoryId;
  int _subIndex = 0;
  String? _selectedKey;
  String? _quickSendKey;
  int _quantity = 1;
  bool _searching = false;
  String _query = '';
  GiftSort _sort = GiftSort.defaultOrder;
  bool _sending = false;
  String? _lastSendKey;
  DateTime? _lastSendAt;
  bool _filtersOpen = false;
  int _tier = 0;
  bool _albumOpen = false;
  bool _fanJoined = false;
  bool _pinFirst = false;
  bool _comboHolding = false;
  Timer? _comboHoldTimer;
  final TextEditingController _searchCtrl = TextEditingController();

  // 所有礼物均已解锁：不再按等级或粉丝团限制赠送。

  /// 再次打开礼物托盘时若连击仍在进行中，优先回到连击礼物所在分类，
  /// 保证连击动画重新出现；否则使用默认/指定分类。
  @override
  void initState() {
    super.initState();
    final gc = context.read<GiftController>();
    if (gc.catalog == null) {
      gc.init();
    }
    _categoryId = widget.initialCategoryId ?? _resolveInitialCategory(gc);
    _loadPrefs();
    _loadLevelConfig();
    unawaited(LevelIconVersion.load());
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _prefetchInitialEffects(),
    );
  }

  void _prefetchInitialEffects() {
    if (!mounted) return;
    final gc = context.read<GiftController>();
    if (gc.catalog != null) {
      _prefetchForCategory(gc, _categoryId);
      return;
    }
    unawaited(
      gc.init().then((_) {
        if (mounted) _prefetchForCategory(gc, _categoryId);
      }),
    );
  }

  void _prefetchForCategory(GiftController gc, String? categoryId) {
    final catalog = gc.catalog;
    if (catalog == null) return;
    final categories = catalog.visibleCategories;
    if (categories.isEmpty) return;
    GiftCategory category = categories.first;
    if (categoryId != null) {
      for (final item in categories) {
        if (item.id == categoryId) {
          category = item;
          break;
        }
      }
    }
    final gifts = catalog
        .itemsForCategory(category, gc.commonKeys)
        .where((g) => g.hasVideo)
        .take(2);
    for (final gift in gifts) {
      unawaited(gc.prefetchGiftVideo(gift));
    }
  }

  String? _resolveInitialCategory(GiftController gc) {
    final combo = gc.combo;
    final catalog = gc.catalog;
    if (combo != null && !combo.isExpired && catalog != null) {
      for (final category in catalog.visibleCategories) {
        if (category.directory == combo.gift.directory) {
          return category.id;
        }
      }
    }
    return null;
  }

  List<int>? _levelExp;
  List<int>? _levelIconIds;
  String? _levelIconBase;

  Future<void> _loadLevelConfig() async {
    try {
      final raw = await rootBundle.loadString(
        'assets/config/level_config.json',
      );
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final exp = decoded['level_exp'];
        final ids = decoded['level_icon_ids'];
        final base = decoded['level_icon_base_url'];
        if (mounted) {
          setState(() {
            if (exp is List) {
              _levelExp = exp
                  .map((e) => (e as num).toInt())
                  .toList(growable: false);
            }
            if (ids is List) {
              _levelIconIds = ids
                  .map((e) => (e as num).toInt())
                  .toList(growable: false);
            }
            if (base is String && base.isNotEmpty) {
              _levelIconBase = base;
            }
          });
        }
      }
    } catch (_) {
      // Level config is optional; fall back to the plain level number.
    }
  }

  int _levelRemaining(int level) {
    final exp = _levelExp;
    if (level >= 75 || exp == null || exp.length <= level + 1) return 0;
    final levelExp = context.watch<RoomController>().state.me.levelExp;
    final floor = exp[level];
    final current = levelExp > floor ? levelExp : floor;
    final remaining = exp[level + 1] - current;
    return remaining < 0 ? 0 : remaining;
  }

  String _fanClubKey() {
    final user = context.read<SessionController>().user;
    final anchor = context.read<RoomController>().state.anchor;
    final anchorKey = (anchor.avatarPath ?? anchor.nickname).trim();
    return 'gift_club_${user?.id ?? 0}_$anchorKey';
  }

  Future<void> _loadPrefs() async {
    try {
      final clubKey = _fanClubKey();
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _pinFirst = prefs.getBool('gift_common_first') ?? false;
        _fanJoined = prefs.getBool(clubKey) ?? false;
      });
    } catch (_) {
      // Preference failures keep the default panel state.
    }
  }

  Future<void> _setPrefBool(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {}
  }

  /// 所有礼物均已解锁，不再返回等级/粉丝团锁定条件。
  ({int? level, bool locked}) _requirementFor(GiftItem gift) =>
      (level: null, locked: false);

  /// Returns true (and shows a hint) when the gift is locked for the user.
  bool _blockedByRequirement(GiftItem gift) {
    final req = _requirementFor(gift);
    if (!req.locked) return false;
    final message = gift.directory == 'fensituan'
        ? '加入粉丝团后即可赠送'
        : '等级达到 Lv.${req.level} 后可赠送';
    _snack(message);
    return true;
  }

  @override
  void dispose() {
    _stopComboHold();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleError(ApiException e) async {
    if (e.code == 'FEATURE_DISABLED') return;
    if (e.code == 'UNAUTHORIZED') {
      await context.read<SessionController>().logout();
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }
    _snack(e.message);
  }

  Future<void> _send(GiftItem gift) async {
    if (_sending) return;
    if (_blockedByRequirement(gift)) return;
    final gc = context.read<GiftController>();
    final count = _quantity;
    // 防手抖/连点重复下单：同一礼物同一数量 300ms 内只接一次
    // （本地优先发送不阻塞按钮，但避免一次点击被识别成两次扣两份钻石）。
    final sendKey = '${gift.key}#$count';
    final now = DateTime.now();
    if (_lastSendKey == sendKey &&
        _lastSendAt != null &&
        now.difference(_lastSendAt!) < const Duration(milliseconds: 300)) {
      return;
    }
    _lastSendKey = sendKey;
    _lastSendAt = now;
    if (gift.hasVideo) {
      // 点击后立刻收起礼物窗并进入全屏特效，不等待服务器扣钻回执；
      // 回执在后台核对，失败时再撤销特效并提示。
      final navigator = Navigator.of(context);
      final messenger = ScaffoldMessenger.maybeOf(context);
      final session = context.read<SessionController>();
      final room = context.read<RoomController>();
      final combo = gc.combo;
      final comboCount =
          combo != null && !combo.isExpired && combo.gift.key == gift.key
          ? combo.comboCount + 1
          : 1;
      setState(() => _sending = true);
      final optimistic = gc.startOptimisticEffect(gift, comboCount: comboCount);
      navigator.maybePop();
      unawaited(
        _settleEffectGiftSend(
          gift,
          count: count,
          gc: gc,
          room: room,
          session: session,
          messenger: messenger,
          optimisticEffect: optimistic,
        ),
      );
      return;
    }
    // 本地立即处理：sendGift 会同步完成本地扣钻、连击/横幅更新，不等服务器；
    // 服务器同步在后台进行，按钮不再变灰卡住（网络再慢也能继续点）。
    setState(() => _sending = true);
    final future = gc.sendGift(gift, count: count);
    if (mounted) {
      // 无特效礼物：留在礼物窗内，礼物格立即变为「长按连击」按钮。
      setState(() {
        _quantity = 1;
        _quickSendKey = null;
        _sending = false;
      });
    }
    unawaited(_settlePlainGiftSend(gift, count: count, gc: gc, future: future));
  }

  Future<void> _settlePlainGiftSend(
    GiftItem gift, {
    required int count,
    required GiftController gc,
    required Future<ConsumeReceipt> future,
  }) async {
    try {
      await future;
      if (!mounted) return;
      final isOutfit =
          GiftCatalog.isDressGift(gift.name) ||
          GiftCatalog.isDecorGift(gift.name);
      if (isOutfit) {
        final room = context.read<RoomController>();
        final isCombo = await _applyOutfit(room, gc, gift);
        if (mounted) _snack(_outfitSnackText(gift, isCombo));
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      await _handleError(e);
    } catch (_) {
      _snack('送礼失败，请稍后重试');
    }
  }

  String _outfitSnackText(GiftItem gift, bool isCombo) =>
      isCombo ? '组合礼物已解锁造型装扮：${gift.name}' : '主播已换装：${gift.name}';

  Future<bool> _applyOutfit(
    RoomController room,
    GiftController gc,
    GiftItem gift,
  ) async {
    final previous = room.state.anchor.outfitName;
    final isCombo =
        previous != null &&
        previous.isNotEmpty &&
        previous != gift.name &&
        !previous.split('·').contains(gift.name);
    final outfitName = isCombo ? '$previous·${gift.name}' : gift.name;
    room.update(
      (s) => s.copyWith(
        anchor: s.anchor.copyWith(
          outfitName: outfitName,
          outfitAsset: gift.iconKey,
        ),
      ),
    );
    await gc.unlockOutfit(outfitName);
    return isCombo;
  }

  Future<void> _settleEffectGiftSend(
    GiftItem gift, {
    required int count,
    required GiftController gc,
    required RoomController room,
    required SessionController session,
    required ScaffoldMessengerState? messenger,
    required Future<int?> optimisticEffect,
  }) async {
    void showMessage(String message) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }

    try {
      await gc.sendGift(gift, count: count, startEffect: false);
      final startedId = await optimisticEffect;
      if (startedId == null) {
        final combo = gc.combo;
        final comboCount = combo != null && combo.gift.key == gift.key
            ? combo.comboCount
            : 1;
        await gc.startOptimisticEffect(gift, comboCount: comboCount);
      }
      final isOutfit =
          GiftCatalog.isDressGift(gift.name) ||
          GiftCatalog.isDecorGift(gift.name);
      if (isOutfit) {
        final isCombo = await _applyOutfit(room, gc, gift);
        showMessage(_outfitSnackText(gift, isCombo));
      }
    } on ApiException catch (e) {
      unawaited(
        optimisticEffect.then((id) {
          if (id != null) gc.cancelEffectById(id);
        }),
      );
      if (e.code == 'UNAUTHORIZED') {
        await session.logout();
        return;
      }
      if (e.code == 'FEATURE_DISABLED') return;
      showMessage(e.message);
    } catch (_) {
      unawaited(
        optimisticEffect.then((id) {
          if (id != null) gc.cancelEffectById(id);
        }),
      );
      showMessage('送礼失败，请稍后重试');
    }
  }

  Future<void> _sendCombo() async {
    final gc = context.read<GiftController>();
    final comboGift = gc.combo?.gift;
    if (comboGift != null && _blockedByRequirement(comboGift)) return;
    try {
      await gc.sendCombo();
    } on ApiException catch (e) {
      if (e.code == 'INSUFFICIENT_DIAMONDS') {
        _stopComboHold();
        _snack('钻石不足，连击已结束');
      } else {
        await _handleError(e);
      }
    } catch (_) {
      _snack('连击失败，请稍后重试');
    }
  }

  /// 长按连击（原版节奏）：按住 280ms 触发第一次，之后每 100ms 连发。
  void _startComboHold() {
    _comboHolding = true;
    _sendCombo();
    _comboHoldTimer?.cancel();
    _comboHoldTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || !_comboHolding) return;
      final gc = context.read<GiftController>();
      if (gc.combo == null || gc.combo!.isExpired) {
        _stopComboHold();
        return;
      }
      // 原版节奏：长按期间每 100ms 追加一次连击，请求在控制器里排队合并。
      _sendCombo();
    });
  }

  void _stopComboHold() {
    _comboHolding = false;
    _comboHoldTimer?.cancel();
    _comboHoldTimer = null;
  }

  Future<void> _toggleCommonFromQuickRow(
    GiftItem gift,
    GiftCategory category,
  ) async {
    final gc = context.read<GiftController>();
    final wasCommon = gc.isCommon(gift);
    await gc.toggleCommon(gift);
    if (!mounted) return;
    setState(() {
      if (category.id == 'common' && wasCommon) {
        _selectedKey = null;
        _quickSendKey = null;
        _quantity = 1;
      }
    });
    _snack('「${gift.name}」${wasCommon ? '已移出常用' : '已加入常用 ✓'}');
  }

  /// 原版长按礼物后的快捷连送条：添加/移除常用 + 按礼物规则生成的
  /// 「送N个」快捷按钮（如 小心心：送10个/送66个/送188个/送520个/送999个/送1314个）。
  Widget _buildQuickSendRow(
    BuildContext context,
    GiftController gc,
    GiftCatalog catalog,
    GiftCategory category,
  ) {
    final key = _quickSendKey;
    if (key == null) return const SizedBox.shrink();
    final gift = catalog.findByKey(key);
    if (gift == null) return const SizedBox.shrink();
    final isCommon = gc.isCommon(gift);
    final options = catalog.quickSendOptions(gift);
    return SizedBox(
      height: 56,
      child: ListView(
        key: const Key('giftQuickSendRow'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
        children: [
          GestureDetector(
            key: const Key('toggleCommonButton'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _toggleCommonFromQuickRow(gift, category),
            child: Container(
              height: 42,
              constraints: const BoxConstraints(minWidth: 89),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFF1F2024),
                borderRadius: BorderRadius.circular(21),
              ),
              child: Text(
                isCommon ? '移除常用' : '添加常用',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          for (final option in options) ...[
            const SizedBox(width: 10),
            GestureDetector(
              key: Key('giftQuickSend_${option.count}'),
              behavior: HitTestBehavior.opaque,
              onTap: _sending
                  ? null
                  : () {
                      setState(() {
                        _selectedKey = gift.key;
                        _quantity = option.count;
                      });
                      _send(gift);
                    },
              child: Container(
                height: 42,
                constraints: const BoxConstraints(minWidth: 85),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 3,
                ),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFE83A5E),
                  borderRadius: BorderRadius.circular(21),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '送${option.count}个',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                      ),
                    ),
                    Text(
                      option.desc,
                      style: const TextStyle(
                        color: Color(0xF2FFFFFF),
                        fontSize: 11,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final gc = context.watch<GiftController>();
    final session = context.watch<SessionController>();
    // 控制台「11. 显示控制 → 提醒」直接控制礼物面板顶部提示气泡是否显示。
    context.watch<RoomController>();
    final catalog = gc.catalog;
    final media = MediaQuery.of(context);
    // 原版深色面板高度约为屏幕的 45%，顶部 68 的提示气泡/宝箱区浮在面板上方。
    final panelHeight = (media.size.height * 0.45).clamp(280.0, 560.0) + 68;

    Widget body;
    if (catalog == null) {
      body = Center(
        child: gc.catalogError != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    gc.catalogError!,
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 8),
                  TextButton(onPressed: gc.reload, child: const Text('点击重试')),
                ],
              )
            : const CircularProgressIndicator(strokeWidth: 2),
      );
    } else {
      body = _buildContent(context, gc, session, catalog);
    }

    final totalHeight = _searching
        ? (media.size.height * 0.42 + 68).clamp(300.0, 420.0)
        : panelHeight;
    // 面板贴底弹出：额外加上系统导航栏高度，避免最后一行礼物/价格被导航栏裁掉。
    final navBottom = MediaQuery.viewPaddingOf(context).bottom;
    // 礼物面板按原版固定尺寸布局：超大字号下格子文字会溢出（OVERFLOWED），
    // 这里把面板内字号缩放封顶到 1.0。
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.8,
      maxScaleFactor: 1.0,
      child: SizedBox(
      height: totalHeight + navBottom,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildGiftHead(),
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Container(
                      decoration: const BoxDecoration(color: _panelBg),
                      child: SafeArea(top: false, child: body),
                    ),
                  ),
                  if (_albumOpen && catalog != null)
                    Positioned.fill(child: _buildAlbumDetail(gc)),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  void _hideHint() {
    final rc = context.read<RoomController>();
    if (rc.state.display.reminder) {
      rc.update(
        (s) => s.copyWith(display: s.display.copyWith(reminder: false)),
      );
    }
  }

  Widget _buildGiftHead() {
    return SizedBox(
      height: 68,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (context.read<RoomController>().state.display.reminder)
              Expanded(
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Container(
                    key: const Key('giftHintBubble'),
                    padding: const EdgeInsets.fromLTRB(8, 2, 4, 2),
                    decoration: BoxDecoration(
                      color: const Color(0xE6000000),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0x1AFFFFFF)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: const [
                              _HintLine('1.长按礼物图标可赠送1314小心心'),
                              _HintLine('2.更多大特效，向左滑动标签，在<背包>中查看'),
                              _HintLine(
                                '3.可在控制台<11.显示控制>中关闭<提醒>',
                                color: Color(0xFFFF635A),
                              ),
                            ],
                          ),
                        ),
                        Semantics(
                          button: true,
                          label: '关闭提示',
                          child: GestureDetector(
                            key: const Key('giftHintClose'),
                            behavior: HitTestBehavior.opaque,
                            onTap: _hideHint,
                            child: const Padding(
                              padding: EdgeInsets.fromLTRB(8, 6, 6, 8),
                              child: Icon(
                                Icons.close,
                                size: 16,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              const Spacer(),
            const SizedBox(width: 8),
            GestureDetector(
              key: const Key('giftChest'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _snack('送礼有惊喜，最高6.5万宝石'),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
                decoration: BoxDecoration(
                  color: const Color(0x99242737),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0x1AFFFFFF)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '送礼有惊喜',
                          style: TextStyle(
                            color: Color(0xFFE1E2EA),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            height: 1.32,
                          ),
                        ),
                        Text(
                          '最高6.5万宝石 >',
                          style: TextStyle(
                            color: Color(0xFFE1E2EA),
                            fontSize: 8,
                            height: 1.32,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 8),
                    Image.asset(
                      'assets/treasure_chest.png',
                      width: 26,
                      height: 24,
                      errorBuilder: (_, _, _) =>
                          const SizedBox(width: 26, height: 24),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGiftBar(
    BuildContext context,
    GiftController gc,
    SessionController session,
    GiftCatalog catalog,
    GiftCategory selectedCategory,
    List<GiftCategory> categories,
  ) {
    return SizedBox(
      height: 47,
      child: Row(
        children: [
          GestureDetector(
            key: Key(_searching ? 'giftSearchExit' : 'giftSearchButton'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() {
              if (_searching) {
                _searching = false;
                _query = '';
                _searchCtrl.clear();
              } else {
                _searching = true;
                _selectedKey = null;
                _quickSendKey = null;
                _filtersOpen = false;
              }
            }),
            child: SizedBox(
              width: 37,
              height: 44,
              child: Icon(
                _searching ? Icons.arrow_back_ios_new : Icons.search,
                size: _searching ? 18 : 22,
                color: const Color(0xCCFFFFFF),
              ),
            ),
          ),
          if (_searching)
            Expanded(
              child: Container(
                height: 32,
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: const Color(0x17FFFFFF),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: TextField(
                  key: const Key('giftSearchField'),
                  controller: _searchCtrl,
                  autofocus: true,
                  onChanged: (v) => setState(() => _query = v),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: '搜索全部礼物名称',
                    hintStyle: const TextStyle(
                      color: Color(0x88FFFFFF),
                      fontSize: 14,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 7),
                    suffixIcon: _query.isEmpty
                        ? null
                        : GestureDetector(
                            key: const Key('giftSearchClear'),
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                            child: const Icon(
                              Icons.close,
                              size: 16,
                              color: Color(0x99FFFFFF),
                            ),
                          ),
                    suffixIconConstraints: const BoxConstraints(
                      minWidth: 26,
                      minHeight: 26,
                    ),
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                key: const Key('giftTabs'),
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                // 间距 10→6：窄屏（360dp）下最后一个「玩法」tab 不再被钱包胶囊挡掉一半。
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, index) {
                  final category = categories[index];
                  final selected = category.id == selectedCategory.id;
                  return GestureDetector(
                    key: Key('giftTab_${category.id}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      setState(() {
                        if (selected) {
                          _filtersOpen = !_filtersOpen;
                          return;
                        }
                        _categoryId = category.id;
                        _subIndex = 0;
                        _selectedKey = null;
                        _quickSendKey = null;
                        _quantity = 1;
                        _filtersOpen = false;
                        _tier = 0;
                      });
                      if (!selected) {
                        _prefetchForCategory(gc, category.id);
                      }
                    },
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            category.name,
                            style: TextStyle(
                              color: selected
                                  ? const Color(0xFFFFD116)
                                  : const Color(0xCCFFFFFF),
                              fontSize: 14,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                          if (selected)
                            Padding(
                              padding: const EdgeInsets.only(left: 3),
                              child: CustomPaint(
                                size: const Size(8, 5),
                                painter: _TrianglePainter(
                                  up: !_filtersOpen,
                                  color: const Color(0xFFFFD116),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          _buildWallet(context, session),
        ],
      ),
    );
  }

  Widget _buildWallet(BuildContext context, SessionController session) {
    final level = context.watch<RoomController>().state.me.level;
    final progress = (level / 75).clamp(0.0, 1.0).toDouble();
    final balance = session.user?.diamonds ?? 0;
    // 尺寸对齐抖音：等级胶囊约 84x36px、钻石图标约 46x39px（DPR3），
    // 整个钱包条高 32dp（抖音 96px），等级与钻石图标比例与抖音一致。
    return Container(
      key: const Key('giftWallet'),
      height: 32,
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.only(left: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF24252D),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            key: const Key('giftLevelButton'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _showLevelInfo(context, level),
            child: SizedBox(
              width: 40,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  LevelIcon(
                    level: level <= 0 ? 1 : level.clamp(1, 75),
                    iconIds: _levelIconIds,
                    baseUrl: _levelIconBase,
                    height: 14.5,
                    fallback: Text(
                      '$level',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: 40,
                    height: 3,
                    decoration: BoxDecoration(
                      color: const Color(0xFF373840),
                      borderRadius: BorderRadius.circular(2),
                    ),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: progress,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFAF46E5),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(width: 1, height: 32, color: const Color(0xFF1D1E26)),
          GestureDetector(
            key: const Key('giftWalletBalance'),
            behavior: HitTestBehavior.opaque,
            onTap: () => showRechargeSheet(context),
            // 对齐抖音：钻石图标与等级胶囊高度相近，数量靠近中轴线，间距收紧。
            child: Padding(
              padding: const EdgeInsets.only(left: 4, right: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    'assets/console/diamond.png',
                    width: 23,
                    height: 23,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.diamond,
                      color: Color(0xFF7FD3FF),
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Text(
                    formatWanCount(balance),
                    key: const Key('giftPanelBalance'),
                    style: const TextStyle(
                      color: Color(0xFFE9E9EA),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showLevelInfo(BuildContext context, int level) {
    final isSvip = context.read<SessionController>().isSvipActive;
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        String? tip;
        var updating = false;
        var selectedVersion = LevelIconVersion.notifier.value;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog(
              backgroundColor: const Color(0xFF1E1D33),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const SizedBox(width: 32),
                          const Expanded(
                            child: Text(
                              '等级图标',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          GestureDetector(
                            key: const Key('levelsClose'),
                            behavior: HitTestBehavior.opaque,
                            onTap: () => Navigator.of(dialogContext).pop(),
                            child: const Icon(
                              Icons.close,
                              color: Colors.white70,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                      if (tip != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            tip!,
                            key: const Key('levelSvipTip'),
                            style: const TextStyle(
                              color: Color(0xFFFFE08A),
                              fontSize: 11,
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      // 原版：等级图标版本切换 v1~v10（含 v5-1~v5-3）+ 更新按钮。
                      SizedBox(
                        width: 300,
                        child: GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          padding: EdgeInsets.zero,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 5,
                                mainAxisSpacing: 4,
                                crossAxisSpacing: 4,
                                childAspectRatio: 1.55,
                              ),
                          itemCount: LevelIconVersion.versions.length + 1,
                          itemBuilder: (_, index) {
                            if (index == LevelIconVersion.versions.length) {
                              // 更新按钮：清理缓存并重新加载当前版本等级图标。
                              return GestureDetector(
                                key: const Key('levelIconUpdateButton'),
                                behavior: HitTestBehavior.opaque,
                                onTap: () async {
                                  if (updating) return;
                                  setDialogState(() {
                                    updating = true;
                                    tip = null;
                                  });
                                  final ok = await LevelIconVersion.refresh();
                                  if (!dialogContext.mounted) return;
                                  setDialogState(() {
                                    updating = false;
                                    tip = ok ? '等级图标已更新' : '更新失败，请重试';
                                  });
                                },
                                child: Container(
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF4A3B82),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: const Color(0x66FFE08A),
                                    ),
                                  ),
                                  child: Text(
                                    updating ? '更新中' : '更新',
                                    style: const TextStyle(
                                      color: Color(0xFFFFE08A),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              );
                            }
                            final version = LevelIconVersion.versions[index];
                            final selected = version == selectedVersion;
                            return GestureDetector(
                              key: Key('levelVersion_$version'),
                              behavior: HitTestBehavior.opaque,
                              onTap: updating
                                  ? null
                                  : () async {
                                      final ok = await LevelIconVersion.save(
                                        version,
                                      );
                                      if (!dialogContext.mounted) return;
                                      setDialogState(() {
                                        selectedVersion = version;
                                        tip = ok ? null : '保存等级图标版本失败，请重试';
                                      });
                                    },
                              child: Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: selected
                                      ? const Color(0xFF6C4DF6)
                                      : const Color(0x1AFFFFFF),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: selected
                                        ? const Color(0xFFB9A6FF)
                                        : Colors.transparent,
                                  ),
                                ),
                                child: Text(
                                  version.toUpperCase(),
                                  style: TextStyle(
                                    color: selected
                                        ? Colors.white
                                        : Colors.white70,
                                    fontSize: 13,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: 300,
                        height: 320,
                        child: GridView.builder(
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 4,
                                mainAxisSpacing: 6,
                                crossAxisSpacing: 6,
                                childAspectRatio: 1.6,
                              ),
                          itemCount: 75,
                          itemBuilder: (_, index) {
                            final lv = index + 1;
                            final active = lv == level;
                            return GestureDetector(
                              key: Key('levelItem_$lv'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                // 仅 SVIP 会员可修改等级（对齐原版权限区分）。
                                if (!isSvip) {
                                  setDialogState(() {
                                    tip = '仅 SVIP 会员可修改等级';
                                  });
                                  return;
                                }
                                context.read<RoomController>().update(
                                  (s) =>
                                      s.copyWith(me: s.me.copyWith(level: lv)),
                                );
                                Navigator.of(dialogContext).pop();
                              },
                              child: Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: active
                                      ? const Color(0x33FFCC22)
                                      : const Color(0x1AFFFFFF),
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: active
                                        ? const Color(0xFFFFC107)
                                        : Colors.transparent,
                                  ),
                                ),
                                // 等级选择弹窗每一项直接显示对应等级的真实图标。
                                child: Center(
                                  child: Semantics(
                                    label: 'Lv.$lv',
                                    child: FittedBox(
                                      fit: BoxFit.contain,
                                      child: LevelBadge(level: lv, height: 18),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showInfoDialog(BuildContext context, String title, String content) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: Text(title),
        content: Text(
          content,
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  Widget _buildFiltersRow() {
    final sortLabel = switch (_sort) {
      GiftSort.defaultOrder => '默认排序',
      GiftSort.priceAsc => '价格升序',
      GiftSort.priceDesc => '价格降序',
    };
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          const SizedBox(width: 12),
          GestureDetector(
            key: const Key('giftSortChip'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() {
              _sort = switch (_sort) {
                GiftSort.defaultOrder => GiftSort.priceAsc,
                GiftSort.priceAsc => GiftSort.priceDesc,
                GiftSort.priceDesc => GiftSort.defaultOrder,
              };
            }),
            child: Container(
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: _sort == GiftSort.defaultOrder
                    ? const Color(0xFF22252E)
                    : const Color(0xFF2F2F39),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    sortLabel,
                    style: const TextStyle(
                      color: Color(0xFFC9CAD0),
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(width: 4),
                  _SortArrows(mode: _sort),
                ],
              ),
            ),
          ),
          for (final (tier, label) in const [
            (1, '百钻'),
            (2, '千钻'),
            (3, '万钻'),
          ]) ...[
            const SizedBox(width: 8),
            GestureDetector(
              key: Key('giftTier_$tier'),
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _tier = _tier == tier ? 0 : tier),
              child: Container(
                height: 24,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _tier == tier
                      ? const Color(0xFF2F2F39)
                      : const Color(0xFF22252E),
                  borderRadius: BorderRadius.circular(4),
                  border: _tier == tier
                      ? Border.all(color: const Color(0xFF444450))
                      : null,
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    color: _tier == tier
                        ? Colors.white
                        : const Color(0xFFC9CAD0),
                    fontSize: 11,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSubChoices(GiftCategory selectedCategory) {
    final labels = selectedCategory.id == 'discover'
        ? const ['全部', '装饰互动', '新奇趣味', '爱意表达']
        : const ['换装玩法', '造型装扮', '趣味互动'];
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: labels.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, index) => Center(
          child: GestureDetector(
            key: Key('giftSub_$index'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() {
              _subIndex = index;
              _selectedKey = null;
              _quickSendKey = null;
              _quantity = 1;
              _selectedKey = null;
              _quantity = 1;
            }),
            child: Container(
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _subIndex == index
                    ? const Color(0xFF30303B)
                    : const Color(0xFF22252E),
                borderRadius: BorderRadius.circular(4),
                border: _subIndex == index
                    ? Border.all(color: const Color(0x52FFFFFF), width: 0.7)
                    : null,
              ),
              child: Text(
                labels[index],
                style: TextStyle(
                  color: _subIndex == index
                      ? Colors.white
                      : const Color(0xFFC9CAD0),
                  fontSize: 11,
                  fontWeight: _subIndex == index
                      ? FontWeight.w600
                      : FontWeight.w400,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _categoryCard({
    String? icon,
    required String title,
    String subtitle = '',
    required String action,
    required Key buttonKey,
    required VoidCallback onTap,
    Color background = const Color(0x09FFFFFF),
  }) {
    return Container(
      height: 44,
      margin: const EdgeInsets.fromLTRB(6, 6, 6, 0),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Image.asset(
              icon,
              width: 32,
              height: 32,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox(width: 32, height: 32),
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFF1F1F3),
                    fontSize: 12,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0x80FFFFFF),
                      fontSize: 10,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            key: buttonKey,
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 9),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0x09FFFFFF),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                action,
                style: const TextStyle(color: Color(0xCBFFFFFF), fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryCard(
    BuildContext context,
    GiftController gc,
    GiftCategory selectedCategory,
    int level,
  ) {
    final dir = selectedCategory.directory;
    if (dir == 'tuijian' || dir == 'common' || dir == 'discover') {
      final album = _categoryCard(
        icon: 'assets/cat73/album.png',
        title: '送礼集图鉴，点亮专属印记',
        subtitle: '送心仪礼物可自定义图鉴',
        action: '查看图鉴',
        buttonKey: const Key('discoverAlbumButton'),
        onTap: () => setState(() => _albumOpen = true),
      );
      if (dir == 'common') {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [album, _buildCommonControls(context)],
        );
      }
      return album;
    }
    if (dir == 'update') {
      // 原版已隐藏「2026年度嘉年华」活动卡片（update 分类改名「跨年」）。
      return const SizedBox.shrink();
    }
    if (dir == 'exhibition') {
      return _categoryCard(
        icon: 'assets/console/gift_box.png',
        title: '展馆系列礼物',
        subtitle: '送出礼物助力主播点亮展馆',
        action: '了解详情',
        buttonKey: const Key('openExhibitionButton'),
        background: const Color(0xFF221A24),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const ExhibitionPage())),
      );
    }
    if (dir == 'gameplay') {
      final index = _subIndex.clamp(0, 2);
      return _categoryCard(
        icon: 'assets/cat73/dress.png',
        title: const ['换装玩法', '造型装扮', '趣味互动'][index],
        subtitle: const ['赠送礼物，主播丝滑换装', '赠送组合礼物，解锁造型装扮', '一起参与趣味互动'][index],
        action: '查看详情',
        buttonKey: const Key('gameplayDetailButton'),
        background: const Color(0xFF181D37),
        onTap: () => _showGameplayDetail(context, gc),
      );
    }
    if (dir == 'fensituan') {
      return _categoryCard(
        icon: 'assets/cat73/fans.png',
        title: _fanJoined ? '已加入粉丝团' : '加入我的粉丝团',
        action: _fanJoined ? '查看礼物' : '加入粉丝团',
        buttonKey: const Key('joinFanclubButton'),
        onTap: () => _onFanclubTap(context, gc),
      );
    }
    if (dir == 'level') {
      return _categoryCard(
        icon: 'assets/cat73/coin.png',
        title: 'Lv.$level',
        subtitle: level >= 75
            ? '已达最高等级'
            : (_levelRemaining(level) > 0
                  ? '距离 ${level + 1} 级还差 ${_levelRemaining(level)} 钻'
                  : '当前等级 $level / 75'),
        action: '查看等级',
        buttonKey: const Key('openLevelButton'),
        onTap: () => _showLevelInfo(context, level),
      );
    }
    return const SizedBox.shrink();
  }

  /// Original `commonControls` row: long-press hint + 「设为首栏」 toggle.
  Widget _buildCommonControls(BuildContext context) {
    return SizedBox(
      height: 30,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9),
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                key: const Key('commonHelpButton'),
                behavior: HitTestBehavior.opaque,
                onTap: () =>
                    _showInfoDialog(context, '常用礼物', '长按礼物选择添加到常用，在常用栏长按可以移除。'),
                child: const Text(
                  '长按礼物进行添加/移除 ⓘ',
                  style: TextStyle(color: Color(0x80FFFFFF), fontSize: 12),
                ),
              ),
            ),
            GestureDetector(
              key: const Key('commonPinFirst'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                setState(() => _pinFirst = !_pinFirst);
                _setPrefBool('gift_common_first', _pinFirst);
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '设为首栏',
                    style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 12),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    width: 21,
                    height: 12,
                    padding: const EdgeInsets.all(1),
                    decoration: BoxDecoration(
                      color: _pinFirst
                          ? const Color(0xFFFE2C55)
                          : const Color(0xFF50515A),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: AnimatedAlign(
                      alignment: _pinFirst
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      duration: const Duration(milliseconds: 160),
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onFanclubTap(BuildContext context, GiftController gc) async {
    if (!_fanJoined) {
      setState(() => _fanJoined = true);
      await _setPrefBool(_fanClubKey(), true);
      return;
    }
    final items =
        gc.catalog?.itemsByDirectory['fensituan'] ?? const <GiftItem>[];
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _panelBg,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SizedBox(
          height: 320,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '粉丝团礼物',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  '已加入粉丝团',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 4,
                          childAspectRatio: 0.72,
                        ),
                    itemCount: items.length,
                    itemBuilder: (_, index) {
                      final gift = items[index];
                      return Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          GiftIcon(
                            iconKey: gift.iconKey,
                            width: 46,
                            height: 46,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            gift.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<GiftItem> _applyTier(List<GiftItem> list) {
    if (_tier == 0) return list;
    return list
        .where((g) {
          final p = g.price;
          if (p == null) return false;
          return switch (_tier) {
            1 => p >= 100 && p < 1000,
            2 => p >= 1000 && p < 10000,
            3 => p >= 10000,
            _ => true,
          };
        })
        .toList(growable: false);
  }

  void _showGameplayDetail(BuildContext context, GiftController gc) {
    final anchor = context.read<RoomController>().state.anchor;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('换装玩法'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '赠送礼物，主播丝滑换装；赠送组合礼物，解锁造型装扮；一起参与趣味互动。',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(height: 10),
            Text(
              '当前造型：${anchor.outfitName ?? '默认'}',
              key: const Key('gameplayCurrentOutfit'),
              style: const TextStyle(color: Color(0xFFF5D06A), fontSize: 13),
            ),
            const SizedBox(height: 6),
            Text(
              gc.unlockedOutfits.isEmpty
                  ? '已解锁造型：暂无'
                  : '已解锁造型：${gc.unlockedOutfits.join('、')}',
              style: const TextStyle(color: Colors.white60, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    GiftController gc,
    SessionController session,
    GiftCatalog catalog,
  ) {
    final categories = catalog.visibleCategories;
    final selectedCategory = categories.firstWhere(
      (c) => c.id == _categoryId,
      orElse: () => categories.firstWhere(
        (c) => c.id == 'recommend',
        orElse: () => categories.first,
      ),
    );
    final level = context.watch<RoomController>().state.me.level;
    final baseItems = selectedCategory.id == 'discover'
        ? catalog.filterDiscover(
            catalog.itemsForCategory(selectedCategory, gc.commonKeys),
            _subIndex,
          )
        : selectedCategory.id == 'play'
        ? catalog.gameplayItems(_subIndex)
        : catalog.itemsForCategory(selectedCategory, gc.commonKeys);
    final List<GiftItem> items;
    if (_searching) {
      // 全局搜索所有可见分类，并按礼物名称去重（同名礼物只显示一个）。
      items = catalog.search(_query, _sort);
    } else {
      items = catalog.sortGifts(_applyTier(baseItems), _sort);
    }

    final content = Column(
      children: [
        _buildGiftBar(
          context,
          gc,
          session,
          catalog,
          selectedCategory,
          categories,
        ),
        if (!_searching && _quickSendKey != null)
          _buildQuickSendRow(context, gc, catalog, selectedCategory),
        if (!_searching && _filtersOpen)
          (selectedCategory.id == 'discover' || selectedCategory.id == 'play')
              ? _buildSubChoices(selectedCategory)
              : _buildFiltersRow(),
        if (!_searching)
          _buildCategoryCard(context, gc, selectedCategory, level),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: !_searching && selectedCategory.id == 'backpack'
                      ? TextButton(
                          key: const Key('giftRecordsEntry'),
                          onPressed: () => _showRecords(context, gc),
                          child: const Text(
                            '查看记录  〉',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                        )
                      : Text(
                          _searching
                              ? (_query.trim().isEmpty
                                    ? '输入礼物名称搜索全部礼物'
                                    : '未找到相关礼物')
                              : (selectedCategory.id == 'common'
                                    ? '暂无礼物\n长按礼物选择添加到常用'
                                    : '暂无礼物'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 13,
                          ),
                        ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(6, 7, 6, 8),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 0,
                    crossAxisSpacing: 0,
                    mainAxisExtent: 92,
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, index) => _buildGiftCell(
                    context,
                    gc,
                    catalog,
                    selectedCategory,
                    items[index],
                  ),
                ),
        ),
      ],
    );
    return content;
  }

  void _showRecords(BuildContext context, GiftController gc) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF161822),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SizedBox(
          height: 320,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '赠送记录',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  '本场已赠送',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
                const SizedBox(height: 8),
                if (gc.sentRecords.isEmpty)
                  const Expanded(
                    child: Center(
                      child: Text(
                        '本场暂无赠送记录',
                        key: Key('giftRecordsEmpty'),
                        style: TextStyle(color: Colors.white54, fontSize: 13),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: ListView.separated(
                      itemCount: gc.sentRecords.length,
                      separatorBuilder: (_, _) =>
                          const Divider(color: Colors.white12, height: 1),
                      itemBuilder: (_, index) {
                        final record = gc.sentRecords[index];
                        final hh = record.time.hour.toString().padLeft(2, '0');
                        final mm = record.time.minute.toString().padLeft(
                          2,
                          '0',
                        );
                        final ss = record.time.second.toString().padLeft(
                          2,
                          '0',
                        );
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: GiftIcon(
                            iconKey: record.imageAsset,
                            width: 34,
                            height: 34,
                          ),
                          title: Text(
                            '${record.giftName} ×${record.count}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                          ),
                          subtitle: Text(
                            '$hh:$mm:$ss',
                            style: const TextStyle(
                              color: Colors.white38,
                              fontSize: 10,
                            ),
                          ),
                          trailing: Text(
                            '${record.amount} 钻',
                            style: const TextStyle(
                              color: Color(0xFFF5D06A),
                              fontSize: 12,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAlbumDetail(GiftController gc) {
    final items = gc.allGiftItems.take(32).toList(growable: false);
    return Container(
      color: const Color(0xFF171923),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
              child: Row(
                children: [
                  GestureDetector(
                    key: const Key('giftAlbumBack'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _albumOpen = false),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Text(
                        '‹ 返回',
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      '礼物图鉴',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 44),
                ],
              ),
            ),
            const Text(
              '送礼集图鉴，点亮专属印记',
              style: TextStyle(color: Colors.white54, fontSize: 11),
            ),
            const SizedBox(height: 2),
            Text(
              '已点亮 ${gc.collectedCount}/${gc.allGiftItems.length} 款礼物',
              key: const Key('giftCollectionProgress'),
              style: const TextStyle(color: Color(0xFFF5D06A), fontSize: 11),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 4,
                  childAspectRatio: 0.78,
                ),
                itemCount: items.length,
                itemBuilder: (_, index) {
                  final gift = items[index];
                  final lit = gc.isCollected(gift);
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Opacity(
                        opacity: lit ? 1 : 0.35,
                        child: GiftIcon(
                          iconKey: gift.iconKey,
                          width: 46,
                          height: 46,
                          fallbackIconSize: 40,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        gift.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGiftCell(
    BuildContext context,
    GiftController gc,
    GiftCatalog catalog,
    GiftCategory category,
    GiftItem gift,
  ) {
    final selected = gift.key == _selectedKey;
    final priceText = gift.price == null
        ? '暂无价格'
        : '${(selected ? _quantity : 1) * (gift.price ?? 0)} 钻';
    final combo = gc.combo;
    if (combo != null && !combo.isExpired && combo.gift.key == gift.key) {
      // 原版：送完后该礼物格变为「长按连击」圆形按钮.
      return Stack(
        key: Key('giftCell_${gift.directory}_${gift.name}'),
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: GiftComboButton(
              key: const Key('giftComboButton'),
              combo: combo,
              onTap: _sendCombo,
              onLongPressStart: _startComboHold,
              onLongPressEnd: _stopComboHold,
              onLongPressCancel: _stopComboHold,
            ),
          ),
        ],
      );
    }
    final badge = catalog.badgeFor(
      gift,
      _searching ? gift.directory : category.directory,
    );
    final requirement = _requirementFor(gift);
    final locked = requirement.locked;
    void select() {
      setState(() {
        _selectedKey = gift.key;
        _quickSendKey = null;
        _quantity = 1;
      });
      unawaited(gc.prefetchGiftVideo(gift));
    }

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: selected ? 0.94 : 1.0, end: 1.0),
      duration: const Duration(milliseconds: 165),
      curve: Curves.easeOut,
      builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
      child: Stack(
        key: Key('giftCell_${gift.directory}_${gift.name}'),
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: select,
              onDoubleTap: () {
                select();
                _send(gift);
              },
              onLongPress: () {
                if (_blockedByRequirement(gift)) return;
                setState(() {
                  _selectedKey = gift.key;
                  _quickSendKey = gift.key;
                  _quantity = 1;
                });
              },
              child: Container(
                margin: EdgeInsets.symmetric(horizontal: selected ? 4 : 0),
                padding: const EdgeInsets.fromLTRB(2, 3, 2, 3),
                decoration: BoxDecoration(
                  color: selected
                      ? const Color(0xFF20202B)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  border: selected
                      ? Border.all(color: const Color(0x1AFFFFFF), width: 0.65)
                      : null,
                ),
                child: Column(
                  mainAxisAlignment: selected
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    GiftIcon(
                      iconKey: gift.iconKey,
                      width: selected ? 60 : 54,
                      height: selected ? 44 : 54,
                      fallbackIconSize: selected ? 32 : 28,
                    ),
                    if (selected) ...[
                      const SizedBox(height: 1),
                      Text(
                        priceText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 2),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (locked) ...[
                            Image.asset(
                              'assets/cat73/lock.png',
                              width: 9,
                              height: 10,
                              opacity: const AlwaysStoppedAnimation(0.48),
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                            const SizedBox(width: 2),
                          ],
                          Flexible(
                            child: Text(
                              gift.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: locked ? Colors.white70 : Colors.white,
                                fontSize: 10,
                                letterSpacing: 0.06,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 1),
                      Text(
                        priceText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0x80FFFFFF),
                          fontSize: 9,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (!selected && requirement.level != null)
            Positioned(
              top: 0,
              left: 7,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0x43FFFFFF),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Text(
                  'Lv.${requirement.level}',
                  style: const TextStyle(
                    color: Color(0xFF0A0B11),
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ),
            )
          else if (!selected && badge != null && badge.text.isNotEmpty)
            Positioned(
              top: 5,
              left: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: badge.colors.isNotEmpty
                      ? Color(badge.colors.first)
                      : null,
                  gradient: badge.type == 'gradient' && badge.colors.length > 1
                      ? LinearGradient(
                          colors: badge.colors.map((c) => Color(c)).toList(),
                        )
                      : null,
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Text(
                  badge.text,
                  style: TextStyle(
                    color: Color(badge.textColor),
                    fontSize: 7,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                    letterSpacing: 0.15,
                  ),
                ),
              ),
            ),
          if (selected)
            Positioned(
              left: 6,
              right: 6,
              bottom: 4,
              height: 25,
              child: GestureDetector(
                key: const Key('giftSendButton'),
                behavior: HitTestBehavior.opaque,
                onTap: _sending ? null : () => _send(gift),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: _sending
                        ? null
                        : const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0xFFFF0050),
                              Color(0xFFDE0047),
                              Color(0xFFB3003D),
                            ],
                          ),
                    color: _sending ? Colors.white24 : null,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: Text(
                    _quantity == 1 ? '赠送' : '赠送 ×$_quantity',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HintLine extends StatelessWidget {
  const _HintLine(this.text, {this.color = Colors.white});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: color, fontSize: 10, height: 1.15),
    );
  }
}

class _TrianglePainter extends CustomPainter {
  const _TrianglePainter({required this.up, required this.color});

  final bool up;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final path = Path();
    if (up) {
      path.moveTo(0, size.height);
      path.lineTo(size.width / 2, 0);
      path.lineTo(size.width, size.height);
    } else {
      path.moveTo(0, 0);
      path.lineTo(size.width / 2, size.height);
      path.lineTo(size.width, 0);
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _TrianglePainter oldDelegate) =>
      oldDelegate.up != up || oldDelegate.color != color;
}

class _SortArrows extends StatelessWidget {
  const _SortArrows({required this.mode});

  final GiftSort mode;

  @override
  Widget build(BuildContext context) {
    const dim = Color(0xFFA2A2AA);
    const lit = Color(0xFFFFD116);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: const Size(6, 4),
          painter: _TrianglePainter(
            up: true,
            color: mode == GiftSort.priceAsc ? lit : dim,
          ),
        ),
        const SizedBox(height: 1),
        CustomPaint(
          size: const Size(6, 4),
          painter: _TrianglePainter(
            up: false,
            color: mode == GiftSort.priceDesc ? lit : dim,
          ),
        ),
      ],
    );
  }
}
