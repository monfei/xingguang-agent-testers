import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/asset_presets.dart';
import '../../models/enums.dart';
import '../../models/room_state.dart';
import '../console/pk_icon_picker.dart';
import 'avatar_view.dart';

const String _pk75 = 'assets/pk75';

String _pkAsset(String name) => '$_pk75/$name.png';

String _pk76Asset(int index) => 'assets/pk76/${(index % 12) + 1}.jpeg';

const Color _scoreGold = Color(0xFFFFD24D);
const Color _votePink = Color(0xFFFF4F8F);

/// 1.1.55 双人/四人 PK 布局（按 406.67dp 宽设备实测像素换算，随屏宽等比缩放）：
/// 标题行顶 171.3dp、高 22dp、间隔 2dp、血条高 16.67dp、血条底 211.9dp，
/// 采集视频紧贴血条下方开始显示。
double pkLiveHeaderTop(BuildContext context) =>
    MediaQuery.sizeOf(context).width * 0.421;

const double kPkLiveHeaderHeight = 22;
const double kPkLiveHeaderGap = 2;

double pkLiveBarHeight(BuildContext context) =>
    MediaQuery.sizeOf(context).width * 0.041;

double pkLiveBarTop(BuildContext context) =>
    pkLiveHeaderTop(context) + kPkLiveHeaderHeight + kPkLiveHeaderGap;

double pkLiveBarBottom(BuildContext context) =>
    pkLiveBarTop(context) + pkLiveBarHeight(context);

/// 顶栏下方的 PK / 单人拉票血条位置基准（对齐 1.1.55：约在屏幕高度 21%）。
double pkOverlayTop(BuildContext context) {
  final media = MediaQuery.of(context);
  return math.max(media.padding.top + 68, media.size.height * 0.21);
}

const Color _scoreTextDark = Color(0xFF43122E);
const Color _bonusGold = Color(0xFFFFD24D);

class PkOverlay extends StatelessWidget {
  const PkOverlay({
    super.key,
    required this.state,
    this.onPkEndAcknowledged,
    this.onDualRoundEnd,
  });

  final RoomState state;
  final VoidCallback? onPkEndAcknowledged;
  final VoidCallback? onDualRoundEnd;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final unit = w > 420 ? 100.0 : w * 0.26;
    // 9. 团播双人PK血条（1.1.55 console_dual_pk_enabled）独立于直播间双人/四人 PK：
    // 双人/四人 PK 激活时优先显示动态血条，否则显示团播双人PK面板血条。
    if (state.dualPkEnabled &&
        state.pkMode != PkMode.liveDouble &&
        state.pkMode != PkMode.liveQuad) {
      return _DualPkBar(state: state, onRoundEnd: onDualRoundEnd);
    }
    return switch (state.pkMode) {
      PkMode.none => const SizedBox.shrink(),
      PkMode.singleVote => Center(
        child: SizedBox(
          width: math.min(w - 24, 3.32 * unit),
          child: _SingleVoteBar(state: state),
        ),
      ),
      PkMode.teamDouble => Center(
        child: SizedBox(
          width: math.min(w - 24, 3.2 * unit),
          child: _VersusBar(
            label: '团播PK',
            left: state.teamPk.left,
            right: state.teamPk.right,
            leftScore: state.teamPk.leftScore,
            rightScore: state.teamPk.rightScore,
          ),
        ),
      ),
      // 对齐原版 1.1.55：直播间双人/四人 PK 模式顶部为「PK mm:ss | 首次送礼得2倍加成
      // （Ns）>」标题行 + 通栏红蓝血条，不显示头像/昵称面板；视频紧贴血条下方。
      PkMode.liveDouble || PkMode.liveQuad => _ScoreBarOnly(
        state: state,
        onEndAcknowledged: onPkEndAcknowledged,
      ),
    };
  }
}

Widget _pkImage(
  String asset, {
  Key? key,
  double? width,
  double? height,
  BoxFit fit = BoxFit.contain,
}) {
  return Image.asset(
    asset,
    key: key,
    width: width,
    height: height,
    fit: fit,
    errorBuilder: (_, _, _) => SizedBox(
      width: width ?? 24,
      height: height ?? 24,
      child: const Icon(Icons.emoji_events, color: _scoreGold, size: 20),
    ),
  );
}

const List<Shadow> _textShadows = [
  Shadow(color: Color(0x99000000), blurRadius: 4, offset: Offset(0, 1)),
];

class _SingleVoteBar extends StatelessWidget {
  const _SingleVoteBar({required this.state});

  final RoomState state;

  @override
  Widget build(BuildContext context) {
    final vote = state.singleVote;
    final ratio = vote.target <= 0
        ? 0.0
        : (vote.current / vote.target).clamp(0.0, 1.0).toDouble();
    final reached = vote.target > 0 && vote.current >= vote.target;
    return SizedBox(
      height: 50,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 血条轨道 + 粉色进度
          Positioned(
            left: 36,
            right: 36,
            top: 26,
            height: 16,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: Colors.white.withValues(alpha: 0.22)),
                  if (ratio > 0)
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: ratio,
                      child: Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFFFF3D7F), Color(0xFFFF9BC2)],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // 中间「冲刺中」高亮底
          Positioned(
            left: 0,
            right: 0,
            top: 24,
            height: 20,
            child: Center(
              child: Container(
                width: 124,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  gradient: const LinearGradient(
                    colors: [Color(0xE6FF5F9B), Color(0x66FFACC9)],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 34,
            right: 34,
            top: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: const [
                _VoteCircleIcon(icon: Icons.directions_run),
                _VoteCircleIcon(icon: Icons.flag),
              ],
            ),
          ),
          Positioned(
            left: 34,
            right: 34,
            top: 23,
            height: 22,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    vote.nickname,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      shadows: _textShadows,
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (reached)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: _pkImage(
                          _pkAsset('pk_victory'),
                          width: 24,
                          height: 14,
                        ),
                      ),
                    Text(
                      reached ? '冲刺成功' : '冲刺中',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        shadows: _textShadows,
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '目标 ${vote.current}/${vote.target}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        shadows: _textShadows,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VoteCircleIcon extends StatelessWidget {
  const _VoteCircleIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: _votePink,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.2),
      ),
      alignment: Alignment.center,
      child: Icon(icon, color: Colors.white, size: 11),
    );
  }
}

/// 直播间双人/四人 PK 模式的通栏血条 + 1.1.55 标题行（PK 倒计时）。
class _ScoreBarOnly extends StatefulWidget {
  const _ScoreBarOnly({required this.state, this.onEndAcknowledged});

  final RoomState state;
  final VoidCallback? onEndAcknowledged;

  @override
  State<_ScoreBarOnly> createState() => _ScoreBarOnlyState();
}

class _ScoreBarOnlyState extends State<_ScoreBarOnly> {
  Timer? _timer;
  int _remainingSeconds = 0;
  int _bonusRemainingSeconds = 0;
  bool _endDialogShown = false;

  @override
  void initState() {
    super.initState();
    _syncFromState(resetDialog: true);
    _startTimer();
    if (_remainingSeconds <= 0) _maybeShowEndDialog();
  }

  void _startTimer() {
    _timer?.cancel();
    if (_remainingSeconds <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _syncFromState({required bool resetDialog}) {
    final s = widget.state;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final started = s.pkStartedAtMs > 0 ? s.pkStartedAtMs : nowMs;
    final durationSec = s.display.pkDurationMinutes.clamp(1, 60) * 60;
    final elapsed = ((nowMs - started) / 1000).floor().clamp(0, durationSec);
    _remainingSeconds = durationSec - elapsed;
    final bonusTotal = RoomState.pkBonusWindowMs ~/ 1000;
    _bonusRemainingSeconds = (bonusTotal - ((nowMs - started) / 1000).floor())
        .clamp(0, bonusTotal);
    if (resetDialog) _endDialogShown = false;
  }

  void _tick() {
    if (!mounted) {
      _timer?.cancel();
      return;
    }
    setState(() {
      if (_remainingSeconds > 0) _remainingSeconds -= 1;
      if (_bonusRemainingSeconds > 0) _bonusRemainingSeconds -= 1;
    });
    if (_remainingSeconds <= 0) {
      _timer?.cancel();
      _maybeShowEndDialog();
    }
  }

  void _maybeShowEndDialog() {
    if (_endDialogShown || widget.state.pkEndAcknowledged) return;
    _endDialogShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          key: const Key('pkCountdownEndDialog'),
          backgroundColor: const Color(0xFF1E1D33),
          title: const Text(
            'PK倒计时结束',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: const Text(
            'PK倒计时结束，请返回控制台点击清空血条，否则刷礼物时血条不会动。',
            style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
          ),
          actions: [
            TextButton(
              key: const Key('pkCountdownEndOkButton'),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('好的我知道了'),
            ),
          ],
        ),
      );
      widget.onEndAcknowledged?.call();
    });
  }

  @override
  void didUpdateWidget(covariant _ScoreBarOnly oldWidget) {
    super.didUpdateWidget(oldWidget);
    final s = widget.state;
    final o = oldWidget.state;
    if (s.pkStartedAtMs != o.pkStartedAtMs ||
        s.display.pkDurationMinutes != o.display.pkDurationMinutes ||
        s.pkMode != o.pkMode) {
      _syncFromState(resetDialog: true);
      _startTimer();
      if (_remainingSeconds <= 0) _maybeShowEndDialog();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _countdownText {
    final m = (_remainingSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (_remainingSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final leftScore = state.teamPk.leftScore;
    final rightScore = state.teamPk.rightScore;
    final total = leftScore + rightScore;
    final rawFlex = total <= 0 ? 50 : (leftScore / total * 100).round();
    final leftRatio = rawFlex.clamp(10, 90) / 100.0;
    final barHeight = pkLiveBarHeight(context);
    final showBonus = !state.pkBonusConsumed && _bonusRemainingSeconds > 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          key: const Key('pkCountdown'),
          height: kPkLiveHeaderHeight,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Image.asset(
                  _pkAsset('pk'),
                  height: 14,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox(
                    width: 22,
                    height: 14,
                    child: FittedBox(
                      child: Text(
                        'PK',
                        style: TextStyle(
                          color: _votePink,
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  _countdownText,
                  key: const Key('pkCountdownTimer'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    height: 1.0,
                    fontFeatures: [FontFeature.tabularFigures()],
                    shadows: [
                      Shadow(color: Color(0x99000000), blurRadius: 3),
                    ],
                  ),
                ),
                if (showBonus) ...[
                  Container(
                    width: 1,
                    height: 12,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                  const Text(
                    '首次送礼得',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      height: 1.0,
                    ),
                  ),
                  const Text(
                    '2倍',
                    style: TextStyle(
                      color: _bonusGold,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      height: 1.0,
                    ),
                  ),
                  Text(
                    '加成（${_bonusRemainingSeconds}s）',
                    key: const Key('pkBonusCountdown'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Text(
                    '>',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.0,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: kPkLiveHeaderGap),
        SizedBox(
          key: const Key('pkSimpleScoreBar'),
          height: barHeight,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: leftRatio),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            builder: (_, ratio, _) {
              final leftFlex = (ratio * 1000).round().clamp(1, 999);
              return LayoutBuilder(
                builder: (_, constraints) => Stack(
                  fit: StackFit.expand,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: leftFlex,
                          child: const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Color(0xFFEC5CA2), Color(0xFFEA4D87)],
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 1000 - leftFlex,
                          child: const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Color(0xFF65B0F9), Color(0xFF5FA6F3)],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    // 红蓝交界处白色竖线（1.1.55 实测 5px @3x ≈ 1.7dp）
                    Positioned(
                      left: constraints.maxWidth * ratio - 0.85,
                      top: 0,
                      bottom: 0,
                      width: 1.7,
                      child: const ColoredBox(color: Colors.white),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 9.3),
                        child: Text(
                          '$leftScore',
                          key: const Key('pkLeftScore'),
                          style: const TextStyle(
                            color: _scoreTextDark,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 9.3),
                        child: Text(
                          '$rightScore',
                          key: const Key('pkRightScore'),
                          style: const TextStyle(
                            color: _scoreTextDark,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            height: 1.0,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 顶部红蓝分段比分条 + 两侧半透明选手面板（对齐 1.1.55 双人/团播 PK）。
class _VersusBar extends StatelessWidget {
  const _VersusBar({
    required this.label,
    required this.left,
    required this.right,
    required this.leftScore,
    required this.rightScore,
  });

  final String label;
  final PkSide left;
  final PkSide right;
  final int leftScore;
  final int rightScore;

  @override
  Widget build(BuildContext context) {
    final total = leftScore + rightScore;
    final rawFlex = total <= 0 ? 50 : (leftScore / total * 100).round();
    final leftFlex = rawFlex.clamp(10, 90);
    final leftLeading = leftScore > rightScore;
    final rightLeading = rightScore > leftScore;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 18,
          child: Row(
            children: [
              Expanded(
                flex: leftFlex,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF3D7F), Color(0xFFFF7FAE)],
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(
                        '$leftScore',
                        key: const Key('pkLeftScore'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.6),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 3),
              Expanded(
                flex: 100 - leftFlex,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.centerRight,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    gradient: const LinearGradient(
                      colors: [Color(0xFF8FC7FF), Color(0xFFB5DCFF)],
                    ),
                  ),
                  child: Text(
                    '$rightScore',
                    key: const Key('pkRightScore'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: _VersusPanel(
                side: left,
                score: leftScore,
                leading: leftLeading,
                fallbackIndex: 0,
              ),
            ),
            SizedBox(
              width: 40,
              child: Center(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.visible,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    shadows: _textShadows,
                  ),
                ),
              ),
            ),
            Expanded(
              child: _VersusPanel(
                side: right,
                score: rightScore,
                leading: rightLeading,
                fallbackIndex: 2,
                alignEnd: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _VersusPanel extends StatelessWidget {
  const _VersusPanel({
    required this.side,
    required this.score,
    required this.leading,
    required this.fallbackIndex,
    this.alignEnd = false,
  });

  final PkSide side;
  final int score;
  final bool leading;
  final int fallbackIndex;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final icon = _pkImage(_pkAsset(side.icon), width: 22, height: 22);
    final avatar = Stack(
      clipBehavior: Clip.none,
      children: [
        AvatarView(
          path: side.avatarPath,
          fallbackAsset: _pk76Asset(fallbackIndex),
          size: 38,
          border: Border.all(color: Colors.white, width: 2),
        ),
        if (leading)
          Positioned(
            top: -5,
            right: -4,
            child: _pkImage(
              _pkAsset('pk_king'),
              key: const Key('pkKingBadge'),
              width: 17,
              height: 15,
            ),
          ),
      ],
    );
    final info = Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Text(
            side.nickname,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: alignEnd ? TextAlign.right : TextAlign.left,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              shadows: _textShadows,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            '$score',
            maxLines: 1,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              shadows: _textShadows,
            ),
          ),
        ],
      ),
    );
    final children = <Widget>[
      icon,
      const SizedBox(width: 5),
      info,
      const SizedBox(width: 4),
      avatar,
    ];
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(23),
        gradient: LinearGradient(
          begin: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
          end: alignEnd ? Alignment.centerLeft : Alignment.centerRight,
          colors: alignEnd
              ? const [Color(0xAA8FC7FF), Color(0xAA7FA8FF)]
              : const [Color(0xAAFFC078), Color(0xAAFF7FB0)],
        ),
      ),
      child: Row(
        children: alignEnd ? children.reversed.toList() : children,
      ),
    );
  }
}

/// 1.1.55 第 9 节「团播双人PK血条」：圆角通栏红蓝条（白字分数）+ 两侧选手面板
/// （左方连胜徽标、头像/昵称/当前礼物）+ 中间白色本轮倒计时与金色「双倍助力 Ns」。
class _DualPkBar extends StatefulWidget {
  const _DualPkBar({required this.state, this.onRoundEnd});

  final RoomState state;
  final VoidCallback? onRoundEnd;

  @override
  State<_DualPkBar> createState() => _DualPkBarState();
}

class _DualPkBarState extends State<_DualPkBar> {
  Timer? _timer;
  int _remainingSeconds = 0;
  int _bonusRemainingSeconds = 0;

  @override
  void initState() {
    super.initState();
    _syncRound();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void _syncRound() {
    final s = widget.state;
    if (!s.dualPkEnabled || s.dualPkRoundStartMs <= 0) {
      _remainingSeconds = 0;
      _bonusRemainingSeconds = 0;
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final elapsed = (now - s.dualPkRoundStartMs).clamp(0, 1 << 50);
    final pos = elapsed % RoomState.dualPkRoundMs;
    _remainingSeconds =
        ((RoomState.dualPkRoundMs - pos) / 1000).ceil().clamp(1, 60);
    _bonusRemainingSeconds = pos < RoomState.dualPkBonusMs
        ? ((RoomState.dualPkBonusMs - pos) / 1000).ceil().clamp(0, 30)
        : 0;
  }

  void _onTick() {
    if (!mounted) {
      _timer?.cancel();
      return;
    }
    setState(() {
      if (_remainingSeconds > 0) _remainingSeconds -= 1;
      if (_bonusRemainingSeconds > 0) _bonusRemainingSeconds -= 1;
    });
    if (widget.state.dualPkEnabled && _remainingSeconds <= 0) {
      // 一轮 60 秒结束：通知结算（左方胜则连胜 +1、比分清零并重开一轮）。
      widget.onRoundEnd?.call();
      _remainingSeconds = 60;
      _bonusRemainingSeconds = 30;
    }
  }

  @override
  void didUpdateWidget(covariant _DualPkBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.dualPkRoundStartMs != widget.state.dualPkRoundStartMs ||
        oldWidget.state.dualPkEnabled != widget.state.dualPkEnabled) {
      _syncRound();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final w = MediaQuery.sizeOf(context).width;
    final leftScore = s.dualPkLeftAmount;
    final rightScore = s.dualPkRightAmount;
    final total = leftScore + rightScore;
    final rawFlex = total <= 0 ? 50 : (leftScore / total * 100).round();
    final leftRatio = rawFlex.clamp(10, 90) / 100.0;
    final roundSec = _remainingSeconds;
    final bonusSec = _bonusRemainingSeconds;
    final mm = (roundSec ~/ 60).toString().padLeft(2, '0');
    final ss = (roundSec % 60).toString().padLeft(2, '0');
    final barHeight = w * 0.0388; // 1.1.55 实测 46~48px / 1220px 屏宽
    final hMargin = w * 0.0844; // 左右各约 34dp
    final scorePad = w * 0.0205;
    final scoreStyle = const TextStyle(
      color: Colors.white,
      fontSize: 16,
      fontWeight: FontWeight.w700,
      height: 1.0,
      shadows: [Shadow(color: Color(0x33000000), blurRadius: 2)],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: hMargin),
          child: SizedBox(
            key: const Key('dualPkScoreBar'),
            height: barHeight,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(barHeight / 2),
              child: LayoutBuilder(
                builder: (_, constraints) {
                  final leftFlex = (leftRatio * 1000).round().clamp(1, 999);
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            flex: leftFlex,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Color(0xFFF58DB2),
                                    Color(0xFFEE4E80),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 1000 - leftFlex,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Color(0xFF77B8F1),
                                    Color(0xFFA9D1F8),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: EdgeInsets.only(left: scorePad),
                          child: Text(
                            '$leftScore',
                            key: const Key('dualPkLeftScore'),
                            style: scoreStyle,
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: EdgeInsets.only(right: scorePad),
                          child: Text(
                            '$rightScore',
                            key: const Key('dualPkRightScore'),
                            style: scoreStyle,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        SizedBox(height: w * 0.0075),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: w * 0.026),
          child: SizedBox(
            height: w * 0.088,
            child: Row(
              children: [
                Expanded(
                  child: _DualSidePanel(
                    side: s.teamPk.left,
                    giftName: s.dualPkLeftGift,
                    fallbackAsset: 'assets/console/group-streaming-avatars-1.png',
                    showWinBadge: true,
                    winCount: s.dualPkLeftWinCount,
                  ),
                ),
                SizedBox(
                  width: w * 0.23,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Text(
                        '$mm:$ss',
                        key: const Key('dualPkRoundCountdown'),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: w * 0.044,
                          fontWeight: FontWeight.w800,
                          height: 1.0,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          shadows: const [
                            Shadow(color: Color(0xAA000000), blurRadius: 3),
                          ],
                        ),
                      ),
                      if (bonusSec > 0)
                        Text(
                          '双倍助力${bonusSec}s',
                          key: const Key('dualPkBonusCountdown'),
                          style: TextStyle(
                            color: const Color(0xFFE7A23F),
                            fontSize: w * 0.027,
                            fontWeight: FontWeight.w800,
                            height: 1.0,
                            shadows: const [
                              Shadow(color: Color(0xAAFFFFFF), blurRadius: 2),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: _DualSidePanel(
                    side: s.teamPk.right,
                    giftName: s.dualPkRightGift,
                    fallbackAsset: 'assets/console/group-streaming-avatars-2.png',
                    showWinBadge: false,
                    winCount: 0,
                    alignEnd: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DualSidePanel extends StatelessWidget {
  const _DualSidePanel({
    required this.side,
    required this.giftName,
    required this.fallbackAsset,
    required this.showWinBadge,
    required this.winCount,
    this.alignEnd = false,
  });

  final PkSide side;
  final String giftName;
  final String fallbackAsset;
  final bool showWinBadge;
  final int winCount;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final giftIconSize = w * 0.032;
    final avatar = AvatarView(
      path: side.avatarPath,
      fallbackAsset: fallbackAsset,
      size: w * 0.066,
      border: Border.all(color: Colors.white, width: 2),
    );
    final info = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: [
        Text(
          side.nickname,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: alignEnd ? TextAlign.left : TextAlign.right,
          style: TextStyle(
            color: Colors.white,
            fontSize: w * 0.029,
            fontWeight: FontWeight.w700,
            height: 1.1,
            shadows: const [Shadow(color: Color(0x99000000), blurRadius: 4)],
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/emoji/$giftName.png',
              width: giftIconSize,
              height: giftIconSize,
              errorBuilder: (_, _, _) =>
                  SizedBox(width: giftIconSize, height: giftIconSize),
            ),
            const SizedBox(width: 2),
            Flexible(
              child: Text(
                giftName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: w * 0.023,
                  fontWeight: FontWeight.w600,
                  height: 1.1,
                  shadows: const [
                    Shadow(color: Color(0x99000000), blurRadius: 3),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
    final winBadge = showWinBadge
        ? Container(
            key: const Key('dualPkWinStreak'),
            width: w * 0.105,
            margin: const EdgeInsets.only(right: 3),
            padding: const EdgeInsets.symmetric(vertical: 3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xCCFFE0B2), Color(0x66FFC078)],
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$winCount',
                  style: TextStyle(
                    color: const Color(0xFFF0B44C),
                    fontSize: w * 0.038,
                    fontWeight: FontWeight.w900,
                    height: 1.0,
                    shadows: const [
                      Shadow(color: Color(0x88FFFFFF), blurRadius: 2),
                    ],
                  ),
                ),
                Text(
                  '连胜',
                  style: TextStyle(
                    color: const Color(0xFFB07A2A),
                    fontSize: w * 0.021,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          )
        : const SizedBox.shrink();
    final children = <Widget>[
      if (showWinBadge) winBadge,
      Flexible(child: info),
      const SizedBox(width: 3),
      avatar,
    ];
    final ordered = alignEnd ? children.reversed.toList() : children;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: LinearGradient(
          begin: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
          end: alignEnd ? Alignment.centerLeft : Alignment.centerRight,
          colors: alignEnd
              ? const [Color(0x66A9D1FA), Color(0x00A9D1FA)]
              : const [Color(0x55FFC078), Color(0x00FF7FB0)],
        ),
      ),
      child: Row(
        mainAxisAlignment:
            alignEnd ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: ordered,
      ),
    );
  }
}


/// 双人/四人 PK 视频内容底边位置（dp）。
///
/// 1.1.55 实测（1220×2712 屏）：
/// - 双人 PK（cover 竖屏铺满）：采集流内容带高度约屏高 40.5%，顶部贴血条下沿；
/// - 四人 PK（按屏宽适配 9:16 原始流）：内容带高度约原始画布高度 49.5%。
/// 用于把「贡献榜头像」和视频左右下角 PK 图标放在视频底边附近。
const double kPkVideoBarOverlap = 3.0;

double pkVideoContentBottom(BuildContext context, PkMode mode) {
  final size = MediaQuery.sizeOf(context);
  final top = pkLiveBarBottom(context) - kPkVideoBarOverlap;
  if (mode == PkMode.liveQuad) {
    final displayedRawHeight = size.width * 16 / 9;
    return top + displayedRawHeight * 0.495;
  }
  return top + size.height * 0.405;
}

/// 1.1.55 双人/四人 PK 视频上的叠加层：
/// - 视频左下角：红方 PK 图标（「选择PK图标」弹窗中选的红方图标）；
/// - 视频右下角：蓝方 PK 图标 + 对方昵称 + 关注按钮；
/// - 视频下方左侧：贡献榜前三头像（从左到右 3、2、1，金/银/铜名次环 + 名次数字）。
class PkLiveExtras extends StatelessWidget {
  const PkLiveExtras({super.key, required this.state});

  final RoomState state;

  static const Color _rank1Ring = Color(0xFFF4BA51);
  static const Color _rank2Ring = Color(0xFFBBC2D1);
  static const Color _rank3Ring = Color(0xFFD99A6B);

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final mode = state.pkMode;
    final videoBottom = pkVideoContentBottom(context, mode);
    final iconSize = w * 0.052; // 1.1.55 实测 63px @1220 宽屏
    final followSize = w * 0.054;
    final cornerTop = videoBottom - w * 0.042 - iconSize;
    final rankAvatarSize = w * 0.0657; // 1.1.55 实测 80px @1220 宽屏
    final rankTop = videoBottom + w * 0.016;
    final red = kPkIconNames.contains(state.regularPkRedIcon)
        ? state.regularPkRedIcon
        : 'r_6_s_1';
    final blue = kPkIconNames.contains(state.regularPkBlueIcon)
        ? state.regularPkBlueIcon
        : 'r_5_s_2';
    return Stack(
      children: [
        Positioned(
          left: w * 0.0295,
          top: cornerTop,
          child: Image.asset(
            'assets/pk75/$red.png',
            key: const Key('pkRedIcon'),
            width: iconSize,
            height: iconSize,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) =>
                SizedBox(width: iconSize, height: iconSize),
          ),
        ),
        Positioned(
          right: w * 0.039,
          top: cornerTop,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/pk75/$blue.png',
                key: const Key('pkBlueIcon'),
                width: iconSize,
                height: iconSize,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    SizedBox(width: iconSize, height: iconSize),
              ),
              SizedBox(width: w * 0.008),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: w * 0.24),
                child: Text(
                  state.teamPk.right.nickname,
                  key: const Key('pkRightNickname'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1.0,
                    shadows: _textShadows,
                  ),
                ),
              ),
              SizedBox(width: w * 0.012),
              Container(
                key: const Key('pkRightFollowButton'),
                width: followSize,
                height: followSize,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.add,
                  color: const Color(0xFFFF4D7A),
                  size: followSize * 0.72,
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: w * 0.0394,
          top: rankTop,
          child: _PkRankAvatars(
            state: state,
            avatarSize: rankAvatarSize,
          ),
        ),
      ],
    );
  }

  static Widget rankAvatar(
    RoomState state, {
    required int rank,
    required double avatarSize,
  }) {
    final ringColor = switch (rank) {
      1 => _rank1Ring,
      2 => _rank2Ring,
      _ => _rank3Ring,
    };
    final ringWidth = avatarSize * 0.07;
    final innerGap = avatarSize * 0.0375;
    final photoSize = avatarSize - 2 * (ringWidth + innerGap);
    final index = rank - 1;
    final String? photoPath = index == 0
        ? ((state.me.avatarPath != null && state.me.avatarPath!.isNotEmpty)
            ? state.me.avatarPath
            : state.viewers.avatarPaths[0])
        : state.viewers.avatarPaths[index];
    final photo = AvatarView(
      path: photoPath,
      fallbackAsset: defaultRankAvatars[index],
      size: photoSize,
    );
    return SizedBox(
      key: Key('pkRankAvatar_$rank'),
      width: avatarSize,
      height: avatarSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF15161E),
                border: Border.all(color: ringColor, width: ringWidth),
              ),
              padding: EdgeInsets.all(innerGap),
              child: ClipOval(child: photo),
            ),
          ),
          Positioned(
            right: -avatarSize * 0.065,
            bottom: -avatarSize * 0.06,
            child: Text(
              '$rank',
              key: Key('pkRankNumber_$rank'),
              style: TextStyle(
                color: ringColor,
                fontSize: avatarSize * 0.44,
                fontWeight: FontWeight.w900,
                height: 1.0,
                shadows: const [
                  Shadow(color: Color(0xCC000000), blurRadius: 2),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PkRankAvatars extends StatelessWidget {
  const _PkRankAvatars({required this.state, required this.avatarSize});

  final RoomState state;
  final double avatarSize;

  @override
  Widget build(BuildContext context) {
    // 1.1.55 布局：左下角从左到右依次为榜三、榜二、榜一（榜一最靠中间）。
    const order = [3, 2, 1];
    final gap = avatarSize * 0.2;
    return Row(
      key: const Key('pkRankAvatars'),
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < order.length; i++)
          Padding(
            padding: EdgeInsets.only(right: i == order.length - 1 ? 0 : gap),
            child: PkLiveExtras.rankAvatar(
              state,
              rank: order[i],
              avatarSize: avatarSize,
            ),
          ),
      ],
    );
  }
}
