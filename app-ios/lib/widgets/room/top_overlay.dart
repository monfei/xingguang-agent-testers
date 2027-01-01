import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/room_state.dart';
import 'avatar_view.dart';

/// Top overlays of the live room, aligned with the current Douyin live room:
/// left = anchor pill (avatar, nickname, 本场点赞, fan badge); right = viewer
/// avatars cluster + online count + close; second row = rank pill
/// (人气榜/小时榜, tap to cycle) + 直播广场 entry; then the activity banner.
class TopOverlay extends StatelessWidget {
  const TopOverlay({
    super.key,
    required this.state,
    required this.onClose,
    required this.onOnlineTap,
    this.onOnlineLongPress,
    this.onAnchorAvatarTap,
    this.onAnchorInfoTap,
    this.onViewerTap,
    this.onLiveSquareTap,
  });

  final RoomState state;
  final VoidCallback onClose;
  final VoidCallback onOnlineTap;
  final VoidCallback? onOnlineLongPress;
  final VoidCallback? onAnchorAvatarTap;
  final VoidCallback? onAnchorInfoTap;
  final ValueChanged<int>? onViewerTap;
  final VoidCallback? onLiveSquareTap;

  static const Color _panelRgb = Color.fromRGBO(36, 39, 55, 1);

  /// 点赞数文案：`N本场点赞`，满一万显示 `x.x万本场点赞`（整万不带小数）。
  static String formatLikes(int likes) {
    if (likes < 10000) return '$likes本场点赞';
    if (likes % 10000 == 0) return '${likes ~/ 10000}万本场点赞';
    return '${(likes / 10000).toStringAsFixed(1)}万本场点赞';
  }

  /// 点赞文案显示截取（对齐 1.1.55）：超过 8 个字只显示前 8 个字 + `...`，
  /// 例如「6635.8万本场点赞」→「6635.8万本...」；点击可看完整提示。
  static String formatLikesLabel(int likes) {
    final full = formatLikes(likes);
    final chars = full.characters;
    if (chars.length <= 8) return full;
    return '${chars.take(8)}...';
  }

  /// 主播昵称显示：超过 4 个字时只显示前 3 个字 + `...`（4 个字及以内原样显示）。
  static String formatAnchorName(String name) {
    final chars = name.characters;
    if (chars.length <= 4) return name;
    return '${chars.take(3)}...';
  }

  /// 在线人数文案（2026-12-30 按用户要求，对齐抖音风格）：
  /// 一万以下直接显示数字；一万及以上显示整数万（四舍五入、不带小数点）；
  /// 10 万及以上显示「10万+」；无数据时显示 “—”。
  static String formatViewerCount(int? count) {
    if (count == null || count <= 0) return '—';
    if (count < 10000) return '$count';
    final wan = (count / 10000).round();
    if (wan >= 10) return '10万+';
    return '$wan万';
  }

  /// 在线人数随机浮动（对齐抖音：人数不是固定死数字，会在基准值附近上下小幅波动）。
  /// 以 [base]（控制台/采集得到的在线人数）为基准、[current] 为当前显示值，
  /// 每次返回一个新的显示值：随机 ±0.2%~1.2% 基准值的步长，波动范围限制在
  /// 基准值 ±8% 内，并偶发向基准值回弹；结果不小于 1。
  static int nextFluctuatedViewerCount(int base, int current, math.Random random) {
    if (base <= 0) return base;
    final span = math.max(1, (base * 0.08).round());
    final stepFrac = 0.002 + random.nextDouble() * 0.010;
    var step = (base * stepFrac).round();
    if (step < 1) step = 1;
    final sign = random.nextBool() ? 1 : -1;
    var next = (current <= 0 ? base : current) + sign * step;
    final diff = next - base;
    if (diff.abs() > span) {
      next = base + (diff > 0 ? span : -span);
    }
    // 偶发向基准值回弹，避免一直飘在边界。
    if (random.nextDouble() < 0.15) {
      next = next + (base - next) ~/ 3;
    }
    if (next < 1) next = 1;
    return next;
  }

  @override
  Widget build(BuildContext context) {
    final viewers = state.viewers;
    // 顶栏按 1.1.55 固定尺寸布局：大字号下（1.15x+）文字会挤爆胶囊/横幅并互相重叠，
    // 这里把字号缩放封顶到 1.0（与提示背景图一致的策略）。
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.8,
      maxScaleFactor: 1.0,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 对齐抖音：整块顶栏整体下移（实测抖音主播胶囊/小时榜/直播广场更低）。
        const SizedBox(height: 11),
        // 主播胶囊 + 右侧（观众头像/在线人数/关闭）：胶囊用 Flexible，窄屏自动收缩
        // 省略昵称/点赞文案，避免 360dp 屏溢出（抖音对齐后胶囊更宽）。
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: _AnchorPill(
                state: state,
                onAvatarTap: onAnchorAvatarTap,
                onInfoTap: onAnchorInfoTap,
              ),
            ),
            const SizedBox(width: 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ViewerCluster(
                  // 榜1固定展示当前登录用户头像（与贡献榜/底部头像一致），
                  // 榜2/榜3用观众席头像；对齐原版 1.1.55。
                  avatars: [
                    state.me.avatarPath,
                    if (viewers.avatarPaths.length > 1) viewers.avatarPaths[1],
                    if (viewers.avatarPaths.length > 2) viewers.avatarPaths[2],
                  ],
                  // 7.贡献榜 里设置的头像框（默认无框）。
                  frames: [
                    for (var i = 0; i < state.ranks.entries.length; i++)
                      state.ranks.entries[i].frameAsset,
                  ],
                  countLabel: TopOverlay.formatViewerCount(viewers.onlineCount),
                  onTap: onViewerTap,
                ),
                const SizedBox(width: 4),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onOnlineTap,
                  onLongPress: onOnlineLongPress,
                  child: _ViewerCountPill(count: viewers.onlineCount),
                ),
                const SizedBox(width: 4),
                GestureDetector(
                  key: const Key('roomCloseButton'),
                  onTap: onClose,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: _panelRgb.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 14,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const _RankPill(),
            const Spacer(),
            _LiveSquarePill(onTap: onLiveSquareTap),
          ],
        ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: const LinearGradient(
                colors: [Color(0xFF8FA8F5), Color(0xFFA9BEFF)],
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '嘉年华地区赛',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                    Text(
                      '12月1日-12月12日',
                      style: TextStyle(
                        color: Color.fromRGBO(255, 255, 255, 0.8),
                        fontSize: 8,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 4),
                Image.asset('assets/cat73/coin.png', height: 20, width: 20),
              ],
            ),
          ),
        ),
      ],
      ),
    );
  }
}

class _AnchorPill extends StatelessWidget {
  const _AnchorPill({required this.state, this.onAvatarTap, this.onInfoTap});

  final RoomState state;
  final VoidCallback? onAvatarTap;
  final VoidCallback? onInfoTap;

  @override
  Widget build(BuildContext context) {
    final anchor = state.anchor;
    final fanLevel = anchor.fanClubLevel.clamp(0, 20);
    // 对齐抖音：胶囊高 38dp、头像 34dp（原来 44/38 偏大）。
    return Container(
      height: 38,
      padding: const EdgeInsets.only(left: 3, right: 6),
      decoration: BoxDecoration(
        color: TopOverlay._panelRgb.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            key: const Key('anchorAvatarButton'),
            behavior: HitTestBehavior.opaque,
            onTap: onAvatarTap,
            child: AvatarView(
              path: anchor.avatarPath,
              fallbackAsset: 'assets/room/host_avatar.png',
              size: 34,
            ),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: GestureDetector(
              key: const Key('anchorInfoButton'),
              behavior: HitTestBehavior.opaque,
              onTap: onInfoTap,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    TopOverlay.formatAnchorName(anchor.nickname),
                    key: const Key('anchorNickname'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                  Tooltip(
                    key: const Key('anchorLikesTooltip'),
                    message: TopOverlay.formatLikes(anchor.likes),
                    triggerMode: TooltipTriggerMode.tap,
                    showDuration: const Duration(seconds: 3),
                    child: Text(
                      TopOverlay.formatLikesLabel(anchor.likes),
                      key: const Key('anchorLikes'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color.fromRGBO(255, 255, 255, 0.85),
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          // 原版粉丝团宽版金标：fan_lv/v<1|2>/<level>.png（含等级爱心与“会员”logo）
          // 等级 0 表示不显示粉丝团徽章。
          if (fanLevel >= 1)
            Image.asset(
              'assets/fan_lv/v${anchor.fanBadgeVersion.clamp(1, 2)}/$fanLevel.png',
              height: 28,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => Image.asset(
                'assets/fanlevel/$fanLevel.png',
                height: 26,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.favorite,
                  color: Color(0xFFFF8A00),
                  size: 22,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Top-right viewer avatar cluster (horizontal overlapping circles, like Douyin).
class _ViewerCluster extends StatelessWidget {
  const _ViewerCluster({
    required this.avatars,
    this.frames = const [],
    this.countLabel = '',
    this.onTap,
  });

  final List<String?> avatars;

  /// 榜1/榜2/榜3 在 7.贡献榜 设置的头像框（空=不显示，默认无框）。
  final List<String?> frames;

  /// 在线人数文案（人数超过 2 位时头像叠得更紧，对齐抖音）。
  final String countLabel;
  final ValueChanged<int>? onTap;

  static const List<String> _fallbacks = [
    'assets/room/mysterious_person_level_7.png',
    'assets/room/viewer_2.png',
    'assets/room/mysterious_person.png',
  ];

  static const double _size = 28;
  // 抖音实测：2 位数人数时头像步距 step≈19dp；3 位数及以上叠得更紧。
  static const double _stepShortCount = 19;
  static const double _stepLongCount = 15;

  @override
  Widget build(BuildContext context) {
    final count = avatars.length;
    if (count <= 0) return const SizedBox.shrink();
    final step = countLabel.length > 2 ? _stepLongCount : _stepShortCount;
    return SizedBox(
      width: _size + (count - 1) * step,
      height: _size,
      child: Stack(
        children: [
          // 对齐原版 1.1.55：榜1在最上层完整显示，榜2/榜3依次叠在后面。
          for (var i = count - 1; i >= 0; i--)
            Positioned(
              left: i * step,
              top: 0,
              width: _size,
              height: _size,
              child: GestureDetector(
                key: Key('viewerAvatarButton_$i'),
                behavior: HitTestBehavior.opaque,
                onTap: onTap == null ? null : () => onTap!(i),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // 抖音观众头像无白色描边（之前 1dp 白边在叠放后只剩上下两段白弧）。
                    AvatarView(
                      path: avatars[i],
                      fallbackAsset: _fallbacks[i % _fallbacks.length],
                      size: _size,
                    ),
                    if (i < frames.length && (frames[i] ?? '').isNotEmpty)
                      IgnorePointer(
                        child: Image.asset(
                          frames[i]!,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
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
}

class _ViewerCountPill extends StatefulWidget {
  const _ViewerCountPill({required this.count});

  final int count;

  @override
  State<_ViewerCountPill> createState() => _ViewerCountPillState();
}

class _ViewerCountPillState extends State<_ViewerCountPill> {
  final math.Random _random = math.Random();
  Timer? _timer;
  late int _display = widget.count;
  late int _base = widget.count;

  @override
  void initState() {
    super.initState();
    _scheduleNext();
  }

  @override
  void didUpdateWidget(covariant _ViewerCountPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 基准值变化（控制台修改/采集到新的在线人数）时先对齐基准，再继续浮动。
    if (oldWidget.count != widget.count) {
      _base = widget.count;
      _display = widget.count;
    }
  }

  void _scheduleNext() {
    // 每 1.8~3.6 秒随机浮动一次，模拟真实直播间在线人数的自然涨落。
    final delay = Duration(milliseconds: 1800 + _random.nextInt(1800));
    _timer = Timer(delay, () {
      if (!mounted) return;
      if (_base > 0) {
        setState(() {
          _display = TopOverlay.nextFluctuatedViewerCount(_base, _display, _random);
        });
      }
      _scheduleNext();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('onlineCountLabel'),
      height: 22,
      // 对齐抖音：2 位数时数字左右留白收紧（之前 minWidth 30 + 左右 6dp 偏宽）。
      constraints: const BoxConstraints(minWidth: 22, maxWidth: 40),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: TopOverlay._panelRgb.withValues(alpha: 0.251),
        borderRadius: BorderRadius.circular(99),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          TopOverlay.formatViewerCount(_display),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12.5,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

class _RankPill extends StatefulWidget {
  const _RankPill();

  @override
  State<_RankPill> createState() => _RankPillState();
}

class _RankPillState extends State<_RankPill> {
  // 原版默认显示「小时榜」，点击切换为人气榜。
  int _index = 1;
  static const List<String> _labels = ['人气榜', '小时榜'];

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _index = (_index + 1) % _labels.length),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: TopOverlay._panelRgb.withValues(alpha: 0.286),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Text(
          _labels[_index],
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            letterSpacing: 0.15,
            height: 1.32,
          ),
        ),
      ),
    );
  }
}

class _LiveSquarePill extends StatelessWidget {
  const _LiveSquarePill({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      height: 22,
      padding: const EdgeInsets.fromLTRB(12, 0, 3, 0),
      decoration: BoxDecoration(
        color: TopOverlay._panelRgb.withValues(alpha: 0.251),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '直播广场',
            style: TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w400,
              height: 1.32,
            ),
          ),
          SizedBox(width: 2),
          Icon(Icons.arrow_forward_ios, color: Colors.white, size: 10),
        ],
      ),
    );
    if (onTap == null) return pill;
    return Semantics(
      button: true,
      label: '直播广场',
      child: GestureDetector(
        key: const Key('liveSquarePill'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: pill,
      ),
    );
  }
}
