import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../models/gift.dart';
import '../services/gift_controller.dart';
import '../state/room_controller.dart';
import '../state/session_controller.dart';
import '../widgets/gift_icon.dart';

part '../widgets/exhibition/hall_slot.dart';
part '../widgets/exhibition/hall_controls.dart';
part '../widgets/exhibition/quick_light_sheet.dart';

// Slot centers as a fraction of the shelf width (375u artboard).
const List<double> _slotCenters = [0.164, 0.379, 0.601, 0.828];
const int _lightVariants = 24;

String _lightAsset(int index) => index < 4
    ? 'assets/hall/light0.png'
    : 'assets/hall/light${4 + (index - 4) % _lightVariants}.png';

/// 甄选展馆 — mirrors the original v1.1.60 hall (sky, roof, shelf rows with
/// per-slot lights and the quick-light panel) on top of GiftController.
class ExhibitionPage extends StatefulWidget {
  const ExhibitionPage({super.key});

  @override
  State<ExhibitionPage> createState() => _ExhibitionPageState();
}

class _ExhibitionPageState extends State<ExhibitionPage> {
  final ScrollController _scroll = ScrollController();
  bool _busy = false;
  bool _showRecord = false;

  @override
  void initState() {
    super.initState();
    final gc = context.read<GiftController>();
    if (gc.catalog == null) gc.init();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleError(ApiException e) async {
    if (e.code == 'UNAUTHORIZED') {
      await context.read<SessionController>().logout();
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }
    _snack(e.code == 'INSUFFICIENT_DIAMONDS' ? '钻石余额不足' : e.message);
  }

  Future<bool?> _confirmLight({required int cost, required String scopeText}) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('确认点亮'),
        content: Text('确认扣除 $cost 钻点亮$scopeText？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            key: const Key('exhibitionConfirmButton'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  Future<void> _lightAll(GiftController gc) async {
    if (_busy) return;
    final cost = gc.allFloorsCost;
    if (cost <= 0) {
      _snack('没有需要点亮的礼物');
      return;
    }
    final confirmed = await _confirmLight(cost: cost, scopeText: '所有楼层');
    if (confirmed != true || !mounted) return;
    await _runLight(gc, floorIndex: null);
  }

  Future<void> _runLight(GiftController gc, {int? floorIndex}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await gc.lightExhibit(floorIndex: floorIndex);
      if (mounted) {
        _snack(gc.lowestIncompleteFloor == null ? '已满贯' : '点亮成功');
      }
    } on ApiException catch (e) {
      await _handleError(e);
    } catch (_) {
      _snack('点亮失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _lightGift(GiftController gc, GiftItem gift) async {
    if (_busy) return;
    final missing = gc.missingCount(gift);
    if (missing <= 0) return;
    final total = missing * (gift.price ?? 0);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: Text(gift.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GiftIcon(
              iconKey: gift.iconKey,
              width: 74,
              height: 74,
              fallbackIconSize: 56,
            ),
            const SizedBox(height: 10),
            Text(
              '还差 $missing 个点亮，确认扣除 $total 钻赠送？',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            key: const Key('exhibitionItemConfirmButton'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认赠送'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await gc.lightExhibitGift(gift);
      if (mounted) {
        _snack(gc.lowestIncompleteFloor == null ? '已满贯' : '点亮成功');
      }
    } on ApiException catch (e) {
      await _handleError(e);
    } catch (_) {
      _snack('点亮失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _jump(double target) {
    if (!_scroll.hasClients) return;
    final max = _scroll.position.maxScrollExtent;
    _scroll.animateTo(
      target.clamp(0.0, max).toDouble(),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  void _showHelp() {
    final gc = context.read<GiftController>();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('甄选展馆'),
        content: Text(
          '按格子下方的数量赠送礼物即可点亮。\n'
          '快速点亮从最低的未完成楼层开始，只计算还差的礼物。\n'
          '点亮全部 ${gc.exhibitionItems.length} 款即满贯。',
          style: const TextStyle(color: Colors.white70, fontSize: 12),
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

  void _showDetails(GiftController gc) {
    final rows = gc.exhibitionItems
        .where(gc.isExhibitLit)
        .map((g) => '${g.name} ×${gc.exhibitHave(g)}')
        .toList(growable: false);
    final host = context.read<RoomController>().state.anchor.nickname;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('点亮记录'),
        content: Text(
          rows.isEmpty
              ? '还没有点亮记录'
              : '$host · 已点亮${gc.exhibitLitTotal}/${gc.exhibitionItems.length}款礼物\n'
                    '${rows.join('　')}',
          style: const TextStyle(color: Colors.white70, fontSize: 12),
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

  Future<void> _openQuickSheet(GiftController gc) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _QuickLightSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final gc = context.watch<GiftController>();
    final catalog = gc.catalog;
    return Scaffold(
      backgroundColor: const Color(0xFF0B1433),
      body: SafeArea(
        child: catalog == null
            ? Center(
                child: gc.catalogError != null
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            gc.catalogError!,
                            style: const TextStyle(color: Colors.white70),
                          ),
                          TextButton(
                            onPressed: gc.reload,
                            child: const Text('点击重试'),
                          ),
                        ],
                      )
                    : const CircularProgressIndicator(strokeWidth: 2),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final u = w / 375;
                  return Stack(
                    children: [
                      SingleChildScrollView(
                        controller: _scroll,
                        child: _buildHall(context, gc, w, u),
                      ),
                      Positioned(
                        right: 20 * u,
                        bottom: 12 * u,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _JumpButton(
                              key: const Key('exhibitionJumpTop'),
                              u: u,
                              onTap: () => _jump(0),
                            ),
                            SizedBox(height: 8 * u),
                            _JumpButton(
                              key: const Key('exhibitionJumpBottom'),
                              u: u,
                              flipped: true,
                              onTap: () => _jump(double.infinity),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }

  Widget _buildHall(
    BuildContext context,
    GiftController gc,
    double w,
    double u,
  ) {
    final items = gc.exhibitionItems;
    final floorCount = gc.exhibitionFloorCount;
    final lit = gc.exhibitLitTotal;
    final complete = items.isNotEmpty && lit >= items.length;
    final host = context.watch<RoomController>().state.anchor.nickname;

    return Stack(
      children: [
        Positioned.fill(
          child: Image.asset(
            'assets/hall/sky.png',
            key: const Key('exhibitionHallSky'),
            fit: BoxFit.fill,
            errorBuilder: (_, _, _) =>
                const ColoredBox(color: Color(0xFF182E6B)),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 154 * u,
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 136 * u,
                    child: _buildHead(
                      context,
                      gc,
                      u,
                      host: host,
                      lit: lit,
                      complete: complete,
                      items: items,
                    ),
                  ),
                  Positioned(
                    top: 76 * u,
                    left: 0,
                    right: 0,
                    height: 78 * u,
                    child: _buildRoof(u, floorCount: floorCount),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(14 * u, 0, 14 * u, 6 * u),
              child: Row(
                children: [
                  _HallPillButton(
                    key: const Key('exhibitionRecordButton'),
                    label: _showRecord ? '隐藏点亮记录' : '点亮记录',
                    onTap: () => setState(() => _showRecord = !_showRecord),
                  ),
                  SizedBox(width: 8 * u),
                  Expanded(
                    child: _HallGoldButton(
                      key: const Key('exhibitionAllButton'),
                      label: '一键点亮（${gc.allFloorsCost} 钻）',
                      onTap: _busy || complete || items.isEmpty
                          ? null
                          : () => _lightAll(gc),
                    ),
                  ),
                ],
              ),
            ),
            if (_showRecord) _buildRecords(gc, u),
            for (var floor = 0; floor < floorCount; floor++)
              _buildFloorRow(gc, floor, w, u),
            SizedBox(height: 44 * u),
          ],
        ),
      ],
    );
  }

  Widget _leaf(double u, {bool flip = false}) {
    final leaf = Image.asset(
      'assets/hall/leaf.png',
      width: 9 * u,
      height: 20 * u,
      errorBuilder: (_, _, _) => SizedBox(width: 9 * u, height: 20 * u),
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 2 * u),
      child: flip ? Transform.flip(flipX: true, child: leaf) : leaf,
    );
  }

  Widget _buildHead(
    BuildContext context,
    GiftController gc,
    double u, {
    required String host,
    required int lit,
    required bool complete,
    required List<GiftItem> items,
  }) {
    final status = complete ? '已满贯' : '差 ${items.length - lit} 款可满贯';
    final titleStyle = TextStyle(
      color: const Color(0xFFFFF6E7),
      fontSize: 20 * u,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.2 * u,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          'assets/hall/shade.png',
          fit: BoxFit.fill,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(8 * u, 14 * u, 10 * u, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GestureDetector(
                    key: const Key('exhibitionBackButton'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).maybePop(),
                    child: Padding(
                      padding: EdgeInsets.all(4 * u),
                      child: Icon(
                        Icons.arrow_back_ios_new,
                        size: 18 * u,
                        color: const Color(0xFFFFF6E7),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            host,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: titleStyle,
                          ),
                        ),
                        _leaf(u),
                        Text('甄选展馆', style: titleStyle),
                        _leaf(u, flip: true),
                      ],
                    ),
                  ),
                  GestureDetector(
                    key: const Key('exhibitionStarButton'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _showDetails(gc),
                    child: Image.asset(
                      'assets/hall/star.png',
                      width: 26 * u,
                      height: 26 * u,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.star_border,
                        color: Colors.white70,
                        size: 24 * u,
                      ),
                    ),
                  ),
                  SizedBox(width: 8 * u),
                  GestureDetector(
                    key: const Key('exhibitionHelpButton'),
                    behavior: HitTestBehavior.opaque,
                    onTap: _showHelp,
                    child: Image.asset(
                      'assets/hall/help.png',
                      width: 26 * u,
                      height: 26 * u,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.help_outline,
                        color: Colors.white70,
                        size: 24 * u,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 10 * u),
              Padding(
                padding: EdgeInsets.only(left: 4 * u),
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '已点亮 $lit / ${items.length} 款礼物',
                          key: const Key('exhibitionProgress'),
                          maxLines: 1,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13 * u,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 6 * u),
                    Text(
                      status,
                      key: const Key('exhibitionStatus'),
                      style: TextStyle(color: Colors.white70, fontSize: 13 * u),
                    ),
                    SizedBox(width: 6 * u),
                    GestureDetector(
                      key: const Key('exhibitionQuickButton'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _busy || complete || items.isEmpty
                          ? null
                          : () => _openQuickSheet(gc),
                      child: Container(
                        width: 60 * u,
                        height: 24 * u,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          image: DecorationImage(
                            image: AssetImage('assets/hall/quick.png'),
                            fit: BoxFit.fill,
                          ),
                        ),
                        child: Text(
                          '快速点亮',
                          style: TextStyle(
                            color: const Color(0xCCFFFFFF),
                            fontSize: 10 * u,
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
      ],
    );
  }

  Widget _buildRoof(double u, {required int floorCount}) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          'assets/hall/roof.png',
          key: const Key('exhibitionRoof'),
          fit: BoxFit.fill,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
        Positioned(
          left: 21 * u,
          bottom: 11 * u,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$floorCount',
                style: TextStyle(
                  color: const Color(0xFFC4A490),
                  fontSize: 26 * u,
                  fontFamily: 'serif',
                  height: 1,
                ),
              ),
              SizedBox(width: 2 * u),
              Text(
                '层',
                style: TextStyle(
                  color: const Color(0xFFC4A490),
                  fontSize: 10 * u,
                  fontFamily: 'serif',
                ),
              ),
            ],
          ),
        ),
        Positioned(
          right: 21 * u,
          bottom: 18 * u,
          child: Container(
            width: 100 * u,
            height: 26 * u,
            decoration: const BoxDecoration(
              image: DecorationImage(
                image: AssetImage('assets/hall/laurel.png'),
                fit: BoxFit.fill,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 1 * u),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/hall/visitor.png',
                        width: 24 * u,
                        height: 24 * u,
                        errorBuilder: (_, _, _) =>
                            SizedBox(width: 24 * u, height: 24 * u),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRecords(GiftController gc, double u) {
    final litItems = gc.exhibitionItems
        .where(gc.isExhibitLit)
        .toList(growable: false);
    return Padding(
      padding: EdgeInsets.fromLTRB(14 * u, 0, 14 * u, 8 * u),
      child: Container(
        padding: EdgeInsets.all(10 * u),
        decoration: BoxDecoration(
          color: const Color(0xCC161616),
          borderRadius: BorderRadius.circular(12 * u),
        ),
        child: litItems.isEmpty
            ? Text(
                '还没有点亮记录',
                style: TextStyle(color: Colors.white54, fontSize: 12 * u),
              )
            : Wrap(
                spacing: 6 * u,
                runSpacing: 6 * u,
                children: [
                  for (final gift in litItems)
                    Chip(
                      backgroundColor: const Color(0xFF23263A),
                      avatar: GiftIcon(
                        iconKey: gift.iconKey,
                        width: 20 * u,
                        height: 20 * u,
                        fallbackIconSize: 16 * u,
                      ),
                      label: Text(
                        '${gift.name} ×${gc.exhibitHave(gift)}',
                        style: TextStyle(color: Colors.white, fontSize: 11 * u),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  Widget _buildFloorRow(GiftController gc, int floor, double w, double u) {
    final items = gc.floorItems(floor);
    final rowH = 134 * u;
    final slotW = 81 * u;
    return SizedBox(
      key: Key('exhibitionFloorRow_$floor'),
      height: rowH,
      width: w,
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/hall/shelf.png',
              fit: BoxFit.fill,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          for (var col = 0; col < 4; col++)
            if (col < items.length)
              Positioned(
                left: _slotCenters[col] * w - slotW / 2,
                top: 0,
                width: slotW,
                height: rowH,
                child: _HallSlot(
                  gift: items[col],
                  lit: gc.isExhibitLit(items[col]),
                  have: gc.exhibitHave(items[col]),
                  need: gc.exhibitNeed(items[col]),
                  lightAsset: _lightAsset(
                    floor * GiftController.exhibitPerFloor + col,
                  ),
                  u: u,
                  keyPrefix: 'exhibitionSlot',
                  onTap: _busy ? null : () => _lightGift(gc, items[col]),
                ),
              ),
        ],
      ),
    );
  }
}
