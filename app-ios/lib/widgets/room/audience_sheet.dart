import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../core/api_client.dart';
import '../../data/audience_pool.dart';
import '../../models/enums.dart';
import '../../models/live_gift_ranking.dart';
import '../../models/live_interactions.dart';
import '../../models/room_state.dart';
import '../../services/avatar_upload_helper.dart';
import '../../services/live_gift_ranking_service.dart';
import '../../services/profile_edit_helper.dart';
import '../../state/room_controller.dart';
import '../gift_icon.dart';
import 'avatar_view.dart';
import 'room_user_avatar.dart';

/// 1.1.55 在线观众面板分栏：贡献榜 / 高等级 / 千钻贡献 / 星守护（无「全部观众」）。
const List<String> audienceSheetTabs = ['贡献榜', '高等级', '千钻贡献', '星守护'];

String audienceTabName(AudiencePanelType type) => switch (type) {
      AudiencePanelType.contribution => '贡献榜',
      AudiencePanelType.highLevel => '高等级',
      AudiencePanelType.thousandDiamond => '千钻贡献',
      AudiencePanelType.starGuard => '星守护',
    };

AudiencePanelType audienceTabType(String tab) {
  for (final type in AudiencePanelType.values) {
    if (audienceTabName(type) == tab) return type;
  }
  return AudiencePanelType.contribution;
}

/// 1.1.55 分栏括号计数：>=99 显示 99+。
String formatAudienceTabCount(int value) => value >= 99 ? '99+' : '$value';

/// 1.1.55 分数缩写：>=100万 显示 100万+，>=1万 显示 x.x万（去掉 .0）。
String formatAudienceScore(int value) {
  if (value >= 1000000) return '100万+';
  if (value < 10000) return '$value';
  final text = (value / 10000).toStringAsFixed(1);
  return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}万';
}

/// 弹出直播间「在线观众」观众席面板（对齐 1.1.55）：
/// 标题居中 + 问号最右（无关闭 X、无在线人数输入，点遮罩关闭）；保留点击头像替换；
/// 4 个分栏（贡献榜/高等级/千钻贡献/星守护），分栏数字支持控制台手动覆盖；
/// 贡献榜为榜一/榜二/榜三（带徽章、头像框、票数与领先/差距），
/// 其余分栏使用本地生成的模拟观众（约 100 人）。
Future<void> showAudienceSheet(
  BuildContext context,
  RoomController controller, {
  Random? random,
  String? authToken,
  LiveGiftRankingService? rankingService,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black54,
    builder: (_) => AudienceSheet(
      controller: controller,
      random: random,
      authToken: authToken,
      rankingService: rankingService,
    ),
  );
}

class AudienceSheet extends StatefulWidget {
  const AudienceSheet({
    super.key,
    required this.controller,
    this.random,
    this.authToken,
    this.rankingService,
  });

  final RoomController controller;
  final Random? random;

  /// 登录令牌：采集到真实直播间时用于请求真实礼物榜。
  final String? authToken;
  final LiveGiftRankingService? rankingService;

  @override
  State<AudienceSheet> createState() => _AudienceSheetState();
}

class _AudienceSheetState extends State<AudienceSheet> {
  late String _tab;
  List<int>? _levelIconIds;
  String? _levelIconBase;
  List<AudienceMember> _simulated = const [];

  /// 采集到真实直播间时读取到的真实礼物榜（1.1.55 对齐），非空时
  /// 「贡献榜」分栏展示真实榜单，否则展示控制台配置的榜一/二/三。
  List<LiveGiftRankingEntry> _remoteRanking = const [];

  @override
  void initState() {
    super.initState();
    _tab = audienceTabName(widget.controller.state.ranks.panelType);
    _loadLevelConfig();
    _loadAudiencePool();
    _loadRemoteRanking();
  }

  Future<void> _loadRemoteRanking() async {
    final token = widget.authToken;
    if (token == null || token.isEmpty) return;
    final state = widget.controller.state;
    // 只有当前画面仍是采集流时才拉真实榜单；切回本地/服务器壁纸后走本地榜。
    if (!state.background.isCapturedStream) return;
    final source = state.capturedRoomId.trim();
    if (source.isEmpty) return;
    try {
      final service = widget.rankingService ?? LiveGiftRankingService.instance;
      final items = await service.fetch(token: token, source: source);
      if (!mounted || items.isEmpty) return;
      setState(() => _remoteRanking = items);
    } catch (_) {
      // 真实榜单失败时保持本地模拟榜单。
    }
  }

  List<AudienceMember> _remoteMembers() => [
        for (final entry in _remoteRanking)
          AudienceMember(
            rank: entry.rank,
            seatIndex: -1,
            nickname: '神秘人',
            score: 0,
            avatarPath: entry.avatarUrl,
            fallbackAvatar: 'assets/room/mysterious_person.png',
            payLevel: entry.payLevel,
            fansLevel: entry.fansLevel,
          ),
      ];

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _loadLevelConfig() async {
    try {
      final raw = await rootBundle.loadString(
        'assets/config/level_config.json',
      );
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final ids = decoded['level_icon_ids'];
        final base = decoded['level_icon_base_url'];
        if (!mounted) return;
        setState(() {
          _levelIconIds = ids is List
              ? ids.map((e) => (e as num).toInt()).toList(growable: false)
              : null;
          _levelIconBase = base is String && base.isNotEmpty ? base : null;
        });
      }
    } catch (_) {
      // Level icons are optional; rows still render without them.
    }
  }

  Future<void> _loadAudiencePool() async {
    try {
      final raw = await rootBundle.loadString(
        'assets/config/audience_nicknames.json',
      );
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final names = decoded
          .whereType<String>()
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
      if (!mounted || names.isEmpty) return;
      setState(() {
        _simulated = generateSimulatedAudience(names, random: widget.random);
      });
    } catch (_) {
      // 昵称池缺失时模拟观众列表为空，分栏仍可用。
    }
  }

  List<AudienceMember> _rankMembers(RoomState s) {
    final ranks = s.ranks;
    final viewers = s.viewers;
    final entries = ranks.entries;
    final meNickname = s.me.nickname.trim().isEmpty ? '神秘人' : s.me.nickname;
    return [
      AudienceMember(
        rank: 1,
        seatIndex: 0,
        nickname: meNickname,
        score: entries[0].votes,
        avatarPath: (s.me.avatarPath != null && s.me.avatarPath!.isNotEmpty)
            ? s.me.avatarPath
            : viewers.avatarPaths[0],
        fallbackAvatar: 'assets/room/viewer_1.png',
        frameAsset: (entries[0].frameAsset ?? '').isEmpty
            ? null
            : entries[0].frameAsset,
        payLevel: s.me.level,
        fansLevel: s.me.fanLevel,
        isMember: s.me.isMember,
        isAdmin: s.me.isAdmin,
        isSelf: true,
      ),
      AudienceMember(
        rank: 2,
        seatIndex: 1,
        nickname: ranks.rank2Nickname.trim().isEmpty
            ? '神秘人'
            : ranks.rank2Nickname,
        score: entries[1].votes,
        avatarPath: viewers.avatarPaths[1],
        fallbackAvatar: 'assets/room/viewer_2.png',
        frameAsset: (entries[1].frameAsset ?? '').isEmpty
            ? null
            : entries[1].frameAsset,
        payLevel: entries[1].level,
        fansLevel: entries[1].fanLevel,
        isMember: entries[1].isMember,
        isAdmin: entries[1].isAdmin,
      ),
      AudienceMember(
        rank: 3,
        seatIndex: 2,
        nickname: ranks.rank3Nickname.trim().isEmpty
            ? '神秘人'
            : ranks.rank3Nickname,
        score: entries[2].votes,
        avatarPath: viewers.avatarPaths[2],
        fallbackAvatar: 'assets/room/mysterious_person.png',
        frameAsset: (entries[2].frameAsset ?? '').isEmpty
            ? null
            : entries[2].frameAsset,
        payLevel: entries[2].level,
        fansLevel: entries[2].fanLevel,
        isMember: entries[2].isMember,
        isAdmin: entries[2].isAdmin,
      ),
    ];
  }

  /// 1.1.55 名单长度：没有真实来源列表时固定生成 99 人（排名 1..99）。
  static const int audienceListLength = 99;

  /// 按分栏返回 99 人名单（对齐 1.1.55：4 个分栏都有 99 条名单）：
  /// - 贡献榜：榜一/二/三 + 模拟观众按贡献降序补足 99；
  /// - 高等级：模拟观众按等级降序取 99；
  /// - 千钻贡献：模拟观众按贡献降序取 99；
  /// - 星守护：模拟观众（星守护优先）取 99。
  List<AudienceMember> _listForTab(
    String tab,
    List<AudienceMember> ranks,
    List<AudienceMember> simulated,
  ) {
    List<AudienceMember> take99(List<AudienceMember> source) =>
        source.length > audienceListLength
            ? source.sublist(0, audienceListLength)
            : source;
    // 1.1.55：4 个分栏的前三名都固定是控制台「7. 贡献榜」里用户设置的
    // 榜一/榜二/榜三，后面再分别接各分栏的模拟观众补足 99 人。
    switch (tab) {
      case '贡献榜':
      case '千钻贡献':
        final byScore = [...simulated]
          ..sort((a, b) => b.score.compareTo(a.score));
        return take99([...ranks, ...byScore]);
      case '高等级':
        final byLevel = [...simulated]
          ..sort((a, b) {
            final cmp = b.payLevel.compareTo(a.payLevel);
            return cmp != 0 ? cmp : b.score.compareTo(a.score);
          });
        return take99([...ranks, ...byLevel]);
      case '星守护':
        final guards = [...simulated]
          ..sort((a, b) {
            if (a.isStarGuard != b.isStarGuard) return a.isStarGuard ? -1 : 1;
            return b.score.compareTo(a.score);
          });
        return take99([...ranks, ...guards]);
      default:
        final byScore = [...simulated]
          ..sort((a, b) => b.score.compareTo(a.score));
        return take99([...ranks, ...byScore]);
    }
  }

  int _tabCount(AudiencePanelType type, int computed) {
    final override = widget.controller.state.ranks.tabOverrideFor(type);
    return override.enabled ? override.value : computed;
  }

  Future<void> _pickSeatAvatar(int seatIndex) async {
    // 榜一/观众席第一个头像就是当前登录用户自己的头像：点击后上传到账号，
    // 同步更新底部头像、礼物飘屏、榜单等所有位置，而不是只改席位本地图片。
    if (seatIndex == 0) {
      final bytes = await pickAndCropAvatar(context);
      if (bytes == null || !mounted) return;
      try {
        final url = await uploadMyAvatarBytes(context, bytes);
        if (!mounted) return;
        widget.controller.update((s) {
          final list = List<String?>.from(s.viewers.avatarPaths);
          if (list.isNotEmpty) list[0] = url;
          return s.copyWith(
            me: s.me.copyWith(avatarPath: url),
            viewers: s.viewers.copyWith(avatarPaths: list),
          );
        });
        setState(() {});
      } on ApiException catch (e) {
        if (mounted) {
          ScaffoldMessenger.maybeOf(context)
              ?.showSnackBar(SnackBar(content: Text(e.message)));
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.maybeOf(context)
              ?.showSnackBar(const SnackBar(content: Text('头像上传失败，请稍后重试')));
        }
      }
      return;
    }
    final path = await pickAndCropAvatarPath(context);
    if (path == null) return;
    widget.controller.update((s) {
      final list = List<String?>.from(s.viewers.avatarPaths);
      if (seatIndex >= 0 && seatIndex < list.length) {
        list[seatIndex] = path;
      }
      return s.copyWith(viewers: s.viewers.copyWith(avatarPaths: list));
    });
    if (mounted) setState(() {});
  }

  Widget _assetBadge(String asset, double size) {
    return Padding(
      padding: const EdgeInsets.only(left: 3),
      child: Image.asset(
        asset,
        width: size,
        height: size,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      ),
    );
  }

  List<Widget> _badges(AudienceMember m) {
    final badges = <Widget>[];
    if (m.payLevel >= 1 && m.payLevel <= 75) {
      badges.add(
        Padding(
          padding: const EdgeInsets.only(left: 3),
          child: LevelIcon(
            level: m.payLevel,
            iconIds: _levelIconIds,
            baseUrl: _levelIconBase,
            height: 17,
            fallback: const SizedBox(width: 17, height: 17),
          ),
        ),
      );
    }
    if (m.fansLevel >= 1 && m.fansLevel <= 20) {
      badges.add(_assetBadge('assets/fanlevel/${m.fansLevel}.png', 15));
    }
    if (m.isMember) {
      badges.add(_assetBadge('assets/console/member.png', 16));
    }
    if (m.isAdmin) {
      badges.add(_assetBadge('assets/console/admin.png', 14));
    }
    return badges;
  }

  String? _diffText(String tab, List<AudienceMember> list, int index) {
    // 仅榜一/榜二/榜三（前 3 行）显示领先/差距；后面模拟观众不显示。
    if (tab != '贡献榜' || list.length < 2 || index >= 3) return null;
    final member = list[index];
    if (index == 0) {
      final diff = member.score - list[1].score;
      return diff <= 0 ? null : '领先第二名 ${formatAudienceScore(diff)}';
    }
    final diff = list[index - 1].score - member.score;
    return diff <= 0 ? null : '距上一名差 ${formatAudienceScore(diff)}';
  }

  Widget _buildAvatar(AudienceMember member, double avatarSize) {
    if (member.seatIndex < 0) {
      // 真实榜单观众：avatarPath 是服务端白名单校验过的 https 头像 URL，
      // 这里再做一次客户端白名单校验；不合法/为空时回退本地模拟头像。
      final remoteAvatar = LiveGiftRankingEntry.sanitizeAvatarUrl(
        member.avatarPath,
      );
      return SizedBox(
        width: avatarSize,
        height: avatarSize,
        child: AvatarView(
          path: remoteAvatar,
          fallbackAsset: member.fallbackAvatar.isEmpty
              ? 'assets/room/mysterious_person.png'
              : member.fallbackAvatar,
          size: avatarSize,
        ),
      );
    }
    return GestureDetector(
      key: Key('viewerSeatAvatar_${member.seatIndex}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _pickSeatAvatar(member.seatIndex),
      child: member.seatIndex == 0
          ? RoomUserAvatar(
              avatarPath: member.avatarPath,
              level: member.payLevel,
              size: avatarSize,
            )
          : SizedBox(
              width: avatarSize,
              height: avatarSize,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AvatarView(
                    path: member.avatarPath,
                    fallbackAsset: member.fallbackAvatar,
                    size: avatarSize,
                  ),
                  if (member.frameAsset != null)
                    Image.asset(
                      member.frameAsset!,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _buildRow(
    RoomState state,
    List<AudienceMember> list,
    int index,
    double scale,
  ) {
    final member = list[index];
    final diff = _diffText(_tab, list, index);
    // 1.1.55 名次颜色：第 1 名红、第 2 名橙、第 3 名金，其余灰。
    final rankColors = [
      const Color(0xFFEA423F),
      const Color(0xFFEC6E38),
      const Color(0xFFE8B23D),
    ];
    final rankColor = index < rankColors.length
        ? rankColors[index]
        : const Color(0xFFB3B3B3);
    final avatarSize = 42.0 * scale;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 22 * scale,
            child: Text(
              '${index + 1}',
              style: TextStyle(
                color: rankColor,
                fontSize: 13 * scale,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          _buildAvatar(member, avatarSize),
          SizedBox(width: 8 * scale),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        member.nickname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13 * scale,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    ..._badges(member),
                  ],
                ),
                if (diff != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    diff,
                    style: TextStyle(
                      color: Colors.white38,
                      fontSize: 10.5 * scale,
                      height: 1.1,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          if (member.score > 0)
            Text(
              formatAudienceScore(member.score),
              style: TextStyle(
                color: const Color(0xFFFFD24D),
                fontSize: 12 * scale,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return SizedBox(
      height: 28,
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Center(
            child: Text(
              '在线观众',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            child: Center(
              child: Image.asset(
                'assets/room/viewer_question_mark.png',
                width: 18,
                height: 18,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.help_outline,
                  color: Colors.white54,
                  size: 18,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTab(String name, String countText) {
    final selected = name == _tab;
    return GestureDetector(
      key: Key('audienceTab_$name'),
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _tab = name),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF7C5CFF)
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
        ),
        // 1.1.55：4 个分栏固定排成一行不滚动，文字缩放保证「星守护 (XX人)」
        // 等较长标签不会超出屏幕。
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$name ($countText)',
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: selected ? Colors.white : Colors.white70,
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    final size = MediaQuery.sizeOf(context);
    final scale = (size.width / 390).clamp(0.85, 1.25).toDouble();
    final ranks = _rankMembers(state);
    final sortedSimulated = [..._simulated]
      ..sort((a, b) => b.score.compareTo(a.score));
    // 1.1.55 对齐：贡献榜是完整的「99+」长榜（约 100 人），不是只有榜一/二/三。
    // - 采集到真实直播间且拉到真实榜单：真实榜单在前，不足 100 人用本地模拟观众补足；
    // - 否则：榜一/榜二/榜三（我的信息/观众席）在前，后面接按贡献排序的模拟观众。
    final List<AudienceMember> contributionList;
    if (_remoteRanking.isNotEmpty) {
      // 真实榜单时同样保持前三名=用户设置的前三名，真实榜单排在其后。
      contributionList = [...ranks, ..._remoteMembers()];
      final need = audienceListLength - contributionList.length;
      if (need > 0) contributionList.addAll(sortedSimulated.take(need));
      if (contributionList.length > audienceListLength) {
        contributionList.removeRange(audienceListLength, contributionList.length);
      }
    } else {
      contributionList = _listForTab('贡献榜', ranks, _simulated);
    }
    final lists = <String, List<AudienceMember>>{
      '贡献榜': contributionList,
      for (final tab in audienceSheetTabs)
        if (tab != '贡献榜') tab: _listForTab(tab, ranks, _simulated),
    };
    final list = lists[_tab] ?? ranks;
    final counts = <String, String>{
      for (final tab in audienceSheetTabs)
        tab: formatAudienceTabCount(
          _tabCount(audienceTabType(tab), lists[tab]!.length),
        ),
    };
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        key: const Key('audienceSheet'),
        height: size.height * 0.62,
        decoration: const BoxDecoration(
          color: Color(0xF21A1B26),
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (var i = 0; i < audienceSheetTabs.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: _buildTab(
                          audienceSheetTabs[i],
                          counts[audienceSheetTabs[i]] ?? '0',
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: list.isEmpty
                      ? const Center(
                          child: Text(
                            '暂无观众',
                            key: Key('audienceEmptyHint'),
                            style: TextStyle(
                              color: Colors.white38,
                              fontSize: 12,
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: EdgeInsets.zero,
                          itemCount: list.length,
                          itemBuilder: (_, index) =>
                              _buildRow(state, list, index, scale),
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
