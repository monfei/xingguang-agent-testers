part of '../../pages/exhibition_page.dart';

/// 快速点亮甄选展馆: lights the lowest incomplete floor (or every floor when
/// "点亮所有楼层" is checked), mirroring the original quick-light panel.
class _QuickLightSheet extends StatefulWidget {
  const _QuickLightSheet();

  @override
  State<_QuickLightSheet> createState() => _QuickLightSheetState();
}

class _QuickLightSheetState extends State<_QuickLightSheet> {
  bool _allFloors = false;
  bool _busy = false;

  void _snack(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmAndLight(
    GiftController gc, {
    required int? floorIndex,
    required int total,
  }) async {
    if (_busy || total <= 0) return;
    final session = context.read<SessionController>();
    final navigator = Navigator.of(context);
    final scopeText = floorIndex == null ? '所有楼层' : '该层';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('确认点亮'),
        content: Text('确认扣除 $total 钻点亮$scopeText？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            key: const Key('exhibitionConfirmButton'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await gc.lightExhibit(floorIndex: floorIndex);
      if (mounted) {
        _snack(gc.lowestIncompleteFloor == null ? '已满贯' : '点亮成功');
      }
    } on ApiException catch (e) {
      if (e.code == 'UNAUTHORIZED') {
        await session.logout();
        if (mounted) navigator.popUntil((route) => route.isFirst);
      } else if (e.code == 'INSUFFICIENT_DIAMONDS') {
        _snack('钻石余额不足');
      } else {
        _snack(e.message);
      }
    } catch (_) {
      _snack('点亮失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final gc = context.watch<GiftController>();
    final media = MediaQuery.of(context);
    final w = media.size.width;
    final u = w / 375;
    final sheetH = (497 * u).clamp(320.0, media.size.height * 0.96).toDouble();
    final items = gc.exhibitionItems;
    final lit = gc.exhibitLitTotal;
    final complete = items.isNotEmpty && lit >= items.length;
    final lowest = gc.lowestIncompleteFloor;
    final missingAll = items
        .where((g) => gc.missingCount(g) > 0)
        .toList(growable: false);
    final scope = _allFloors
        ? missingAll
        : (lowest == null
              ? const <GiftItem>[]
              : gc.missingItems(floorIndex: lowest));
    final total = gc.costFor(scope);
    final label = complete || total <= 0
        ? '已满贯'
        : '${_allFloors ? '一键点亮' : '点亮本层'}（$total钻）';

    return SizedBox(
      height: sheetH,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26 * u)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/hall/panel.png',
              fit: BoxFit.fill,
              errorBuilder: (_, _, _) =>
                  const ColoredBox(color: Color(0xFF161616)),
            ),
            Column(
              children: [
                SizedBox(height: 18 * u),
                Text(
                  '快速点亮甄选展馆',
                  style: TextStyle(
                    color: const Color(0xFFFFF2E1),
                    fontSize: 19 * u,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                SizedBox(height: 6 * u),
                Text(
                  '已点亮$lit/${items.length}款礼物',
                  key: const Key('exhibitionQuickProgress'),
                  style: TextStyle(
                    color: const Color(0x88FFFFFF),
                    fontSize: 12 * u,
                  ),
                ),
                SizedBox(height: 10 * u),
                Expanded(
                  child: _allFloors
                      ? _buildAllGrid(gc, missingAll, u)
                      : _buildFloorShelf(gc, lowest, u, w),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    16 * u,
                    0,
                    16 * u,
                    12 * u + media.padding.bottom,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GestureDetector(
                        key: const Key('exhibitionQuickAllCheckbox'),
                        behavior: HitTestBehavior.opaque,
                        onTap: _busy || complete
                            ? null
                            : () => setState(() => _allFloors = !_allFloors),
                        child: SizedBox(
                          height: 36 * u,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 14 * u,
                                height: 14 * u,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _allFloors
                                      ? const Color(0xFF999999)
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: _allFloors
                                        ? const Color(0xFF999999)
                                        : const Color(0x99FFFFFF),
                                  ),
                                ),
                                child: _allFloors
                                    ? Icon(
                                        Icons.check,
                                        size: 10 * u,
                                        color: const Color(0xFF151515),
                                      )
                                    : null,
                              ),
                              SizedBox(width: 6 * u),
                              Text(
                                '点亮所有楼层',
                                style: TextStyle(
                                  color: const Color(0xCCFFFFFF),
                                  fontSize: 12 * u,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      GestureDetector(
                        key: const Key('exhibitionQuickBuyButton'),
                        behavior: HitTestBehavior.opaque,
                        onTap: _busy || total <= 0
                            ? null
                            : () => _confirmAndLight(
                                gc,
                                floorIndex: _allFloors ? null : lowest,
                                total: total,
                              ),
                        child: Container(
                          height: 42 * u,
                          width: double.infinity,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6 * u),
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xFFF9DEBF), Color(0xFFF6D6B0)],
                            ),
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              color: const Color(0xFFB65D19),
                              fontSize: 16 * u,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloorShelf(GiftController gc, int? lowest, double u, double w) {
    if (lowest == null) {
      return Center(
        child: Text(
          '已满贯',
          style: TextStyle(color: const Color(0xFFFFF2E1), fontSize: 15 * u),
        ),
      );
    }
    final rowItems = gc.floorItems(lowest);
    final slotW = 81 * u;
    final shelfH = 134 * u;
    return Center(
      child: SizedBox(
        width: w,
        height: shelfH,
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
              if (col < rowItems.length)
                Positioned(
                  left: _slotCenters[col] * w - slotW / 2,
                  top: 0,
                  width: slotW,
                  height: shelfH,
                  child: _HallSlot(
                    gift: rowItems[col],
                    lit: gc.isExhibitLit(rowItems[col]),
                    have: gc.exhibitHave(rowItems[col]),
                    need: gc.exhibitNeed(rowItems[col]),
                    lightAsset: _lightAsset(
                      lowest * GiftController.exhibitPerFloor + col,
                    ),
                    u: u,
                    keyPrefix: 'exhibitionQuickSlot',
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildAllGrid(GiftController gc, List<GiftItem> missing, double u) {
    return GridView.builder(
      padding: EdgeInsets.symmetric(horizontal: 17 * u, vertical: 8 * u),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 10 * u,
        crossAxisSpacing: 4 * u,
        childAspectRatio: 0.78,
      ),
      itemCount: missing.length,
      itemBuilder: (_, index) {
        final gift = missing[index];
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GiftIcon(
              iconKey: gift.iconKey,
              width: 52 * u,
              height: 52 * u,
              fallbackIconSize: 40 * u,
            ),
            SizedBox(height: 4 * u),
            Text(
              '×${gc.missingCount(gift)}',
              style: TextStyle(
                color: const Color(0xFFECE1D1),
                fontSize: 12 * u,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        );
      },
    );
  }
}
