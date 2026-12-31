import 'custom_danmaku.dart';
import 'enums.dart';

const Object _unset = Object();

String _str(Object? v, String fallback) => v is String ? v : fallback;
String? _strOrNull(Object? v) => v is String ? v : null;
int _int(Object? v, int fallback) {
  if (v is num) return v.isFinite ? v.toInt() : fallback;
  return int.tryParse('${v ?? ''}') ?? fallback;
}

double _dbl(Object? v, double fallback) {
  if (v is num) return v.isFinite ? v.toDouble() : fallback;
  return double.tryParse('${v ?? ''}') ?? fallback;
}

bool _bool(Object? v, bool fallback) => v is bool ? v : fallback;
Map<String, dynamic> _map(Object? v) =>
    v is Map ? v.map((k, val) => MapEntry('$k', val)) : <String, dynamic>{};
List<dynamic> _list(Object? v) => v is List ? v : const [];

/// 单个背景媒体（轮播壁纸列表中的一项）。
class BackgroundMedia {
  const BackgroundMedia({
    required this.kind,
    required this.path,
    this.loopMuted = false,
  });

  final BackgroundKind kind;
  final String path;
  final bool loopMuted;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'path': path,
    'loopMuted': loopMuted,
  };

  static BackgroundMedia? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = _map(raw);
    final kind = enumByName(
      BackgroundKind.values,
      _strOrNull(map['kind']),
      BackgroundKind.defaultHint,
    );
    final path = _strOrNull(map['path']);
    if (kind == BackgroundKind.defaultHint || path == null || path.isEmpty) {
      return null;
    }
    return BackgroundMedia(
      kind: kind,
      path: path,
      loopMuted: map['loopMuted'] == true,
    );
  }
}

class BackgroundState {
  final BackgroundKind kind;
  final String? path;

  /// 服务器动态壁纸：静音循环播放（直播间采集流保持有声不循环）。
  final bool loopMuted;

  /// 轮播壁纸列表（3-5 个壁纸依次播放）；为空表示单张壁纸。
  final List<BackgroundMedia> playlist;

  const BackgroundState({
    this.kind = BackgroundKind.defaultHint,
    this.path,
    this.loopMuted = false,
    this.playlist = const [],
  });

  bool get isPlaylist => playlist.length > 1;

  /// 是否为采集到的抖音直播流：非轮播、网络视频且不是静音循环的动态壁纸。
  bool get isCapturedStream {
    if (isPlaylist) return false;
    final p = path;
    if (kind != BackgroundKind.video || p == null || p.isEmpty) return false;
    return (p.startsWith('http://') || p.startsWith('https://')) && !loopMuted;
  }

  /// 是否支持点击直播画面暂停/继续：动态壁纸（含轮播）支持；
  /// 抖音采集流保持原有的不循环/直播行为，不在此列。
  bool get canPause {
    if (isPlaylist) return true;
    if (kind != BackgroundKind.video || path == null || path!.isEmpty) {
      return false;
    }
    final isNetwork =
        path!.startsWith('http://') || path!.startsWith('https://');
    return loopMuted || !isNetwork;
  }

  BackgroundState copyWith({
    BackgroundKind? kind,
    Object? path = _unset,
    bool? loopMuted,
    Object? playlist = _unset,
  }) => BackgroundState(
    kind: kind ?? this.kind,
    path: identical(path, _unset) ? this.path : path as String?,
    loopMuted: loopMuted ?? this.loopMuted,
    playlist: identical(playlist, _unset)
        ? this.playlist
        : (playlist as List<BackgroundMedia>? ?? const []),
  );

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'path': path,
    'loopMuted': loopMuted,
    'playlist': [for (final item in playlist) item.toJson()],
  };

  factory BackgroundState.fromJson(Map<String, dynamic> json) {
    final playlist = <BackgroundMedia>[];
    for (final raw in _list(json['playlist'])) {
      final item = BackgroundMedia.fromJson(raw);
      if (item != null) playlist.add(item);
    }
    return BackgroundState(
      kind: enumByName(
        BackgroundKind.values,
        _strOrNull(json['kind']),
        BackgroundKind.defaultHint,
      ),
      path: _strOrNull(json['path']),
      loopMuted: json['loopMuted'] == true,
      playlist: playlist,
    );
  }
}

class AnchorState {
  final String? avatarPath;
  final String nickname;
  final int likes;
  final int fanClubLevel;

  /// Fan badge art version: 1 or 2 (`assets/fan_lv/v{1,2}/`).
  final int fanBadgeVersion;

  /// Current dress-up outfit name/icon asset (换装/组合礼物玩法).
  final String? outfitName;
  final String? outfitAsset;

  const AnchorState({
    this.avatarPath,
    this.nickname = '极光之恋博主',
    this.likes = 9999,
    this.fanClubLevel = 20,
    this.fanBadgeVersion = 1,
    this.outfitName,
    this.outfitAsset,
  });

  AnchorState copyWith({
    Object? avatarPath = _unset,
    String? nickname,
    int? likes,
    int? fanClubLevel,
    int? fanBadgeVersion,
    Object? outfitName = _unset,
    Object? outfitAsset = _unset,
  }) => AnchorState(
    avatarPath: identical(avatarPath, _unset)
        ? this.avatarPath
        : avatarPath as String?,
    nickname: nickname ?? this.nickname,
    likes: likes ?? this.likes,
    fanClubLevel: fanClubLevel ?? this.fanClubLevel,
    fanBadgeVersion: fanBadgeVersion ?? this.fanBadgeVersion,
    outfitName: identical(outfitName, _unset)
        ? this.outfitName
        : outfitName as String?,
    outfitAsset: identical(outfitAsset, _unset)
        ? this.outfitAsset
        : outfitAsset as String?,
  );

  Map<String, dynamic> toJson() => {
    'avatarPath': avatarPath,
    'nickname': nickname,
    'likes': likes,
    'fanClubLevel': fanClubLevel,
    'fanBadgeVersion': fanBadgeVersion,
    'outfitName': outfitName,
    'outfitAsset': outfitAsset,
  };

  factory AnchorState.fromJson(Map<String, dynamic> json) => AnchorState(
    avatarPath: _strOrNull(json['avatarPath']),
    nickname: _str(json['nickname'], '极光之恋博主'),
    likes: _int(json['likes'], 9999),
    fanClubLevel: _int(json['fanClubLevel'], 20).clamp(0, 20),
    fanBadgeVersion: _int(json['fanBadgeVersion'], 1).clamp(1, 2),
    outfitName: _strOrNull(json['outfitName']),
    outfitAsset: _strOrNull(json['outfitAsset']),
  );
}

class ViewersState {
  static const int maxOnlineCount = 100000;

  final int onlineCount;
  final List<String?> avatarPaths;

  /// 默认在线人数 10 万（用户确认对齐主软件默认值）。
  ViewersState({int onlineCount = 100000, List<String?>? avatarPaths})
    : onlineCount = onlineCount.clamp(0, maxOnlineCount),
      avatarPaths = _normalizeAvatars(avatarPaths);

  static List<String?> _normalizeAvatars(List<String?>? input) {
    final result = List<String?>.filled(3, null);
    if (input != null) {
      for (var i = 0; i < 3 && i < input.length; i++) {
        result[i] = input[i];
      }
    }
    return List.unmodifiable(result);
  }

  ViewersState copyWith({int? onlineCount, List<String?>? avatarPaths}) =>
      ViewersState(
        onlineCount: onlineCount ?? this.onlineCount,
        avatarPaths: avatarPaths ?? this.avatarPaths,
      );

  Map<String, dynamic> toJson() => {
    'onlineCount': onlineCount,
    'avatarPaths': avatarPaths,
  };

  factory ViewersState.fromJson(Map<String, dynamic> json) => ViewersState(
    onlineCount: _int(json['onlineCount'], 100000),
    avatarPaths: _list(json['avatarPaths'])
        .map((e) => e is String ? e : null)
        .toList(),
  );
}

class MyInfoState {
  final String? avatarPath;
  final String nickname;

  /// Legacy badge index kept for backward compatibility with stored state.
  final int badgeIndex;

  /// My level badge: 0-75 (0 = hidden).
  final int level;

  /// 等级经验（累计消耗钻石）：送礼消耗钻石后累加，按 level_exp 阈值升级。
  final int levelExp;

  /// My fan club badge: 0-20 (0 = hidden).
  final int fanLevel;

  /// Fan badge art version: 1 or 2.
  final int fanBadgeVersion;

  /// Whether the VIP (member) badge is shown.
  final bool isMember;

  /// 会员（璀璨段位）徽章段位 1-5：黄金/铂金/钻石/星耀/王者
  /// （默认 3=钻石，与之前紫色星章观感一致；在控制台 5.我的信息 → 会员 行选择）。
  final int memberTier;

  /// Whether the admin badge is shown.
  final bool isAdmin;

  const MyInfoState({
    this.avatarPath,
    this.nickname = '极光之恋',
    this.badgeIndex = 0,
    this.level = 0,
    this.levelExp = 0,
    this.fanLevel = 20,
    this.fanBadgeVersion = 1,
    this.isMember = false,
    this.memberTier = 3,
    this.isAdmin = false,
  });

  MyInfoState copyWith({
    Object? avatarPath = _unset,
    String? nickname,
    int? badgeIndex,
    int? level,
    int? levelExp,
    int? fanLevel,
    int? fanBadgeVersion,
    bool? isMember,
    int? memberTier,
    bool? isAdmin,
  }) => MyInfoState(
    avatarPath: identical(avatarPath, _unset)
        ? this.avatarPath
        : avatarPath as String?,
    nickname: nickname ?? this.nickname,
    badgeIndex: badgeIndex ?? this.badgeIndex,
    level: level ?? this.level,
    levelExp: levelExp ?? this.levelExp,
    fanLevel: fanLevel ?? this.fanLevel,
    fanBadgeVersion: fanBadgeVersion ?? this.fanBadgeVersion,
    isMember: isMember ?? this.isMember,
    memberTier: (memberTier ?? this.memberTier).clamp(1, 5),
    isAdmin: isAdmin ?? this.isAdmin,
  );

  Map<String, dynamic> toJson() => {
    'avatarPath': avatarPath,
    'nickname': nickname,
    'badgeIndex': badgeIndex,
    'level': level,
    'levelExp': levelExp,
    'fanLevel': fanLevel,
    'fanBadgeVersion': fanBadgeVersion,
    'isMember': isMember,
    'memberTier': memberTier,
    'isAdmin': isAdmin,
  };

  factory MyInfoState.fromJson(Map<String, dynamic> json) => MyInfoState(
    avatarPath: _strOrNull(json['avatarPath']),
    nickname: _str(json['nickname'], '极光之恋'),
    badgeIndex: _int(json['badgeIndex'], 0),
    level: _int(json['level'], 0).clamp(0, 75),
    levelExp: _int(json['levelExp'], 0).clamp(0, 1 << 40),
    fanLevel: _int(json['fanLevel'], 20).clamp(0, 20),
    fanBadgeVersion: _int(json['fanBadgeVersion'], 1).clamp(1, 2),
    isMember: _bool(json['isMember'], false),
    memberTier: _int(json['memberTier'], 3).clamp(1, 5),
    isAdmin: _bool(json['isAdmin'], false),
  );
}

class RankEntry {
  final int votes;
  final String? frameAsset;

  /// 旧版占位徽章索引（保留存档兼容，不再使用）。
  final int badgeIndex;

  /// 该榜位的荣誉等级徽章 0-75（0 = 不显示），对齐 1.1.55 贡献榜徽章设置。
  final int level;

  /// 该榜位的粉丝团徽章 0-20（0 = 不显示）。
  final int fanLevel;

  /// 该榜位是否显示会员徽章。
  final bool isMember;

  /// 该榜位是否显示管理徽章。
  final bool isAdmin;

  const RankEntry({
    this.votes = 0,
    this.frameAsset,
    this.badgeIndex = 0,
    this.level = 0,
    this.fanLevel = 0,
    this.isMember = false,
    this.isAdmin = false,
  });

  RankEntry copyWith({
    int? votes,
    Object? frameAsset = _unset,
    int? badgeIndex,
    int? level,
    int? fanLevel,
    bool? isMember,
    bool? isAdmin,
  }) => RankEntry(
    votes: votes ?? this.votes,
    frameAsset: identical(frameAsset, _unset)
        ? this.frameAsset
        : frameAsset as String?,
    badgeIndex: badgeIndex ?? this.badgeIndex,
    level: level ?? this.level,
    fanLevel: fanLevel ?? this.fanLevel,
    isMember: isMember ?? this.isMember,
    isAdmin: isAdmin ?? this.isAdmin,
  );

  Map<String, dynamic> toJson() => {
    'votes': votes,
    'frameAsset': frameAsset,
    'badgeIndex': badgeIndex,
    'level': level,
    'fanLevel': fanLevel,
    'isMember': isMember,
    'isAdmin': isAdmin,
  };

  factory RankEntry.fromJson(Map<String, dynamic> json) => RankEntry(
    votes: _int(json['votes'], 0),
    frameAsset: _strOrNull(json['frameAsset']),
    badgeIndex: _int(json['badgeIndex'], 0),
    level: _int(json['level'], 0).clamp(0, 75),
    fanLevel: _int(json['fanLevel'], 0).clamp(0, 20),
    isMember: _bool(json['isMember'], false),
    isAdmin: _bool(json['isAdmin'], false),
  );
}

/// 1.1.55：控制台「7. 贡献榜」下方每个观众面板类型（贡献榜/高等级/千钻贡献/
/// 星守护）都有「开启手动数值」（1-99）覆盖分栏括号里的数字。
class AudienceTabOverride {
  final bool enabled;
  final int value;

  const AudienceTabOverride({this.enabled = false, this.value = 99});

  AudienceTabOverride copyWith({bool? enabled, int? value}) =>
      AudienceTabOverride(
        enabled: enabled ?? this.enabled,
        value: (value ?? this.value).clamp(1, 99),
      );

  Map<String, dynamic> toJson() => {'enabled': enabled, 'value': value};

  factory AudienceTabOverride.fromJson(Map<String, dynamic> json) =>
      AudienceTabOverride(
        enabled: _bool(json['enabled'], false),
        value: _int(json['value'], 99).clamp(1, 99),
      );
}

class RanksState {
  final String rank2Nickname;
  final String rank3Nickname;
  final List<RankEntry> entries;
  final AudiencePanelType panelType;

  /// 与 [AudiencePanelType.values] 一一对应的 4 个分栏数字手动覆盖。
  final List<AudienceTabOverride> tabOverrides;

  RanksState({
    this.rank2Nickname = '神秘人 · 泽',
    this.rank3Nickname = '神秘人74521',
    List<RankEntry>? entries,
    this.panelType = AudiencePanelType.contribution,
    List<AudienceTabOverride>? tabOverrides,
  }) : entries = _normalizeEntries(entries),
       tabOverrides = _normalizeOverrides(tabOverrides);

  static const List<int> defaultVotes = [30000, 20000, 12000];

  static List<RankEntry> _normalizeEntries(List<RankEntry>? input) {
    final result = List<RankEntry>.generate(
      3,
      (i) => RankEntry(votes: defaultVotes[i]),
    );
    if (input != null) {
      for (var i = 0; i < 3 && i < input.length; i++) {
        result[i] = input[i];
      }
    }
    return List.unmodifiable(result);
  }

  static List<AudienceTabOverride> _normalizeOverrides(
    List<AudienceTabOverride>? input,
  ) {
    final result = List<AudienceTabOverride>.generate(
      AudiencePanelType.values.length,
      (_) => const AudienceTabOverride(),
    );
    if (input != null) {
      for (var i = 0; i < result.length && i < input.length; i++) {
        result[i] = input[i];
      }
    }
    return List.unmodifiable(result);
  }

  AudienceTabOverride tabOverrideFor(AudiencePanelType type) =>
      tabOverrides[type.index];

  RanksState copyWith({
    String? rank2Nickname,
    String? rank3Nickname,
    List<RankEntry>? entries,
    AudiencePanelType? panelType,
    List<AudienceTabOverride>? tabOverrides,
  }) => RanksState(
    rank2Nickname: rank2Nickname ?? this.rank2Nickname,
    rank3Nickname: rank3Nickname ?? this.rank3Nickname,
    entries: entries ?? this.entries,
    panelType: panelType ?? this.panelType,
    tabOverrides: tabOverrides ?? this.tabOverrides,
  );

  Map<String, dynamic> toJson() => {
    'rank2Nickname': rank2Nickname,
    'rank3Nickname': rank3Nickname,
    'entries': entries.map((e) => e.toJson()).toList(),
    'panelType': panelType.name,
    'tabOverrides': tabOverrides.map((e) => e.toJson()).toList(),
  };

  factory RanksState.fromJson(Map<String, dynamic> json) => RanksState(
    rank2Nickname: _str(json['rank2Nickname'], '神秘人 · 泽'),
    rank3Nickname: _str(json['rank3Nickname'], '神秘人74521'),
    entries: _list(json['entries'])
        .map((e) => RankEntry.fromJson(_map(e)))
        .toList(),
    panelType: enumByName(
      AudiencePanelType.values,
      _strOrNull(json['panelType']),
      AudiencePanelType.contribution,
    ),
    tabOverrides: _list(json['tabOverrides'])
        .map((e) => AudienceTabOverride.fromJson(_map(e)))
        .toList(),
  );
}

class SingleVoteState {
  final String? avatarPath;
  final String nickname;
  final int current;
  final int target;

  const SingleVoteState({
    this.avatarPath,
    this.nickname = '极光之恋',
    this.current = 0,
    this.target = 30000,
  });

  SingleVoteState copyWith({
    Object? avatarPath = _unset,
    String? nickname,
    int? current,
    int? target,
  }) => SingleVoteState(
    avatarPath: identical(avatarPath, _unset)
        ? this.avatarPath
        : avatarPath as String?,
    nickname: nickname ?? this.nickname,
    current: current ?? this.current,
    target: target ?? this.target,
  );

  Map<String, dynamic> toJson() => {
    'avatarPath': avatarPath,
    'nickname': nickname,
    'current': current,
    'target': target,
  };

  factory SingleVoteState.fromJson(Map<String, dynamic> json) =>
      SingleVoteState(
        avatarPath: _strOrNull(json['avatarPath']),
        nickname: _str(json['nickname'], '极光之恋'),
        current: _int(json['current'], 0),
        target: _int(json['target'], 30000),
      );
}

class PkSide {
  final String? avatarPath;
  final String nickname;

  /// Original PK 图标 (pk75/r_X_s_Y.png) chosen in the console.
  final String icon;

  const PkSide({
    this.avatarPath,
    required this.nickname,
    this.icon = 'r_3_s_2',
  });

  PkSide copyWith({
    Object? avatarPath = _unset,
    String? nickname,
    String? icon,
  }) => PkSide(
    avatarPath: identical(avatarPath, _unset)
        ? this.avatarPath
        : avatarPath as String?,
    nickname: nickname ?? this.nickname,
    icon: icon ?? this.icon,
  );

  Map<String, dynamic> toJson() => {
    'avatarPath': avatarPath,
    'nickname': nickname,
    'icon': icon,
  };

  factory PkSide.fromJson(Map<String, dynamic> json) => PkSide(
    avatarPath: _strOrNull(json['avatarPath']),
    nickname: _str(json['nickname'], ''),
    icon: _str(json['icon'], 'r_3_s_2'),
  );
}

class TeamPkState {
  final PkSide left;
  final PkSide right;
  final int leftScore;
  final int rightScore;

  const TeamPkState({
    this.left = const PkSide(
      avatarPath: 'assets/console/group-streaming-avatars-1.png',
      nickname: '琪琪宝贝',
      icon: 'r_3_s_2',
    ),
    this.right = const PkSide(
      avatarPath: 'assets/console/group-streaming-avatars-2.png',
      nickname: '龙儿🐉',
      icon: 'r_2_s_3',
    ),
    this.leftScore = 0,
    this.rightScore = 0,
  });

  TeamPkState copyWith({
    PkSide? left,
    PkSide? right,
    int? leftScore,
    int? rightScore,
  }) => TeamPkState(
    left: left ?? this.left,
    right: right ?? this.right,
    leftScore: leftScore ?? this.leftScore,
    rightScore: rightScore ?? this.rightScore,
  );

  Map<String, dynamic> toJson() => {
    'left': left.toJson(),
    'right': right.toJson(),
    'leftScore': leftScore,
    'rightScore': rightScore,
  };

  factory TeamPkState.fromJson(Map<String, dynamic> json) {
    final left = json['left'];
    final right = json['right'];
    return TeamPkState(
      left: left is Map
          ? PkSide.fromJson(_map(left))
          : const PkSide(
              avatarPath: 'assets/console/group-streaming-avatars-1.png',
              nickname: '琪琪宝贝',
              icon: 'r_3_s_2',
            ),
      right: right is Map
          ? PkSide.fromJson(_map(right))
          : const PkSide(
              avatarPath: 'assets/console/group-streaming-avatars-2.png',
              nickname: '龙儿🐉',
              icon: 'r_2_s_3',
            ),
      leftScore: _int(json['leftScore'], 0),
      rightScore: _int(json['rightScore'], 0),
    );
  }
}

class GroupMember {
  final String? avatarPath;
  final String nickname;

  const GroupMember({this.avatarPath, required this.nickname});

  GroupMember copyWith({Object? avatarPath = _unset, String? nickname}) =>
      GroupMember(
        avatarPath: identical(avatarPath, _unset)
            ? this.avatarPath
            : avatarPath as String?,
        nickname: nickname ?? this.nickname,
      );

  Map<String, dynamic> toJson() => {
    'avatarPath': avatarPath,
    'nickname': nickname,
  };

  factory GroupMember.fromJson(Map<String, dynamic> json) => GroupMember(
    avatarPath: _strOrNull(json['avatarPath']),
    nickname: _str(json['nickname'], ''),
  );
}

class GroupState {
  final GroupMode mode;
  final List<GroupMember> members;

  GroupState({this.mode = GroupMode.none, List<GroupMember>? members})
    : members = _normalizeMembers(members);

  static const List<String> _defaultAvatarAssets = [
    'assets/console/group-streaming-avatars-1.png',
    'assets/console/group-streaming-avatars-2.png',
    'assets/console/group-streaming-avatars-3.png',
  ];
  static const List<String> _defaultNicknames = ['琪琪宝贝', '龙儿🐉', '琦琦宝'];

  static List<GroupMember> _normalizeMembers(List<GroupMember>? input) {
    final result = List<GroupMember>.generate(
      3,
      (i) => GroupMember(
        avatarPath: _defaultAvatarAssets[i],
        nickname: _defaultNicknames[i],
      ),
    );
    if (input != null) {
      for (var i = 0; i < 3 && i < input.length; i++) {
        result[i] = input[i];
      }
    }
    return List.unmodifiable(result);
  }

  GroupState copyWith({GroupMode? mode, List<GroupMember>? members}) =>
      GroupState(mode: mode ?? this.mode, members: members ?? this.members);

  Map<String, dynamic> toJson() => {
    'mode': mode.name,
    'members': members.map((e) => e.toJson()).toList(),
  };

  factory GroupState.fromJson(Map<String, dynamic> json) => GroupState(
    mode: enumByName(
      GroupMode.values,
      _strOrNull(json['mode']),
      GroupMode.none,
    ),
    members: _list(json['members'])
        .map((e) => GroupMember.fromJson(_map(e)))
        .toList(),
  );
}

class DisplayState {
  final bool basicExhibit;
  final bool classicExhibit;
  final bool selectedExhibit;
  final bool cleanScreen;
  final bool luckyBag;
  final bool autoGift;
  final bool cart;
  final bool reminder;
  final bool anonymous;
  final bool enterNotice;
  final bool hideAvatar;
  final int pkDurationMinutes;
  final AiEntryMode aiEntryMode;
  final double danmakuSpeed;
  final int danmakuIntervalMs;

  const DisplayState({
    this.basicExhibit = false,
    this.classicExhibit = false,
    this.selectedExhibit = false,
    this.cleanScreen = false,
    this.luckyBag = false,
    this.autoGift = false,
    this.cart = false,
    this.reminder = true,
    this.anonymous = false,
    this.enterNotice = false,
    this.hideAvatar = false,
    this.pkDurationMinutes = 5,
    this.aiEntryMode = AiEntryMode.smiley,
    this.danmakuSpeed = 1.0,
    this.danmakuIntervalMs = 3000,
  });

  DisplayState copyWith({
    bool? basicExhibit,
    bool? classicExhibit,
    bool? selectedExhibit,
    bool? cleanScreen,
    bool? luckyBag,
    bool? autoGift,
    bool? cart,
    bool? reminder,
    bool? anonymous,
    bool? enterNotice,
    bool? hideAvatar,
    int? pkDurationMinutes,
    AiEntryMode? aiEntryMode,
    double? danmakuSpeed,
    int? danmakuIntervalMs,
  }) => DisplayState(
    basicExhibit: basicExhibit ?? this.basicExhibit,
    classicExhibit: classicExhibit ?? this.classicExhibit,
    selectedExhibit: selectedExhibit ?? this.selectedExhibit,
    cleanScreen: cleanScreen ?? this.cleanScreen,
    luckyBag: luckyBag ?? this.luckyBag,
    autoGift: autoGift ?? this.autoGift,
    cart: cart ?? this.cart,
    reminder: reminder ?? this.reminder,
    anonymous: anonymous ?? this.anonymous,
    enterNotice: enterNotice ?? this.enterNotice,
    hideAvatar: hideAvatar ?? this.hideAvatar,
    pkDurationMinutes: pkDurationMinutes ?? this.pkDurationMinutes,
    aiEntryMode: aiEntryMode ?? this.aiEntryMode,
    danmakuSpeed: danmakuSpeed ?? this.danmakuSpeed,
    danmakuIntervalMs: danmakuIntervalMs ?? this.danmakuIntervalMs,
  );

  Map<String, dynamic> toJson() => {
    'basicExhibit': basicExhibit,
    'classicExhibit': classicExhibit,
    'selectedExhibit': selectedExhibit,
    'cleanScreen': cleanScreen,
    'luckyBag': luckyBag,
    'autoGift': autoGift,
    'cart': cart,
    'reminder': reminder,
    'anonymous': anonymous,
    'enterNotice': enterNotice,
    'hideAvatar': hideAvatar,
    'pkDurationMinutes': pkDurationMinutes,
    'aiEntryMode': aiEntryMode.name,
    'danmakuSpeed': danmakuSpeed,
    'danmakuIntervalMs': danmakuIntervalMs,
  };

  factory DisplayState.fromJson(Map<String, dynamic> json) {
    final speed = _dbl(json['danmakuSpeed'], 1.0).clamp(0.0, 4.0);
    return DisplayState(
      basicExhibit: _bool(json['basicExhibit'], false),
      classicExhibit: _bool(json['classicExhibit'], false),
      selectedExhibit: _bool(json['selectedExhibit'], false),
      cleanScreen: _bool(json['cleanScreen'], false),
      luckyBag: _bool(json['luckyBag'], false),
      autoGift: _bool(json['autoGift'], false) && speed > 0,
      cart: _bool(json['cart'], false),
      reminder: _bool(json['reminder'], true),
      anonymous: _bool(json['anonymous'], false),
      enterNotice: _bool(json['enterNotice'], false),
      hideAvatar: _bool(json['hideAvatar'], false),
      pkDurationMinutes: _int(json['pkDurationMinutes'], 5).clamp(1, 60),
      aiEntryMode: enumByName(
        AiEntryMode.values,
        _strOrNull(json['aiEntryMode']),
        AiEntryMode.smiley,
      ),
      danmakuSpeed: speed,
      danmakuIntervalMs: _int(
        json['danmakuIntervalMs'],
        3000,
      ).clamp(2000, 5000),
    );
  }
}

class RoomState {
  final BackgroundState background;

  /// 控制台输入框里的草稿文本（用户可编辑/剪贴板自动填充，不一定等于当前画面来源）。
  final String captureInput;

  /// 当前正在播放的采集直播间实际使用的原始采集地址（applyCapturedRoom 记录）。
  /// 停止采集后返回直播间按这个地址重新采集，避免误用编辑中的草稿。
  final String capturedInput;
  final String capturedRoomId;
  final DanmakuMode danmakuMode;
  final AnchorState anchor;
  final ViewersState viewers;
  final MyInfoState me;
  final GiftTrayStyle giftTray;
  final RanksState ranks;
  final SingleVoteState singleVote;
  final TeamPkState teamPk;
  final PkMode pkMode;

  /// 双人/四人 PK 最近一次开启时间（epoch ms，0 表示未开始）。
  /// 用于 PK 倒计时、首次送礼 2 倍加成 15 秒窗口及倒计时结束后的血条冻结。
  final int pkStartedAtMs;

  /// 首次送礼 2 倍加成是否已被用掉。
  final bool pkBonusConsumed;

  /// 「PK倒计时结束」弹窗是否已确认过（避免重进直播间重复弹出）。
  final bool pkEndAcknowledged;

  /// 底部输入栏左侧是否显示头像（「我的信息」弹窗的「显示头像」开关，默认开）。
  /// 关闭后隐藏输入框左侧头像，输入胶囊左移对齐抖音。
  final bool showInputAvatar;

  /// 双人/四人 PK 红方/蓝方图标（1.1.55 console_regular_pk_red_icon /
  /// blue_icon，值为 pk75 图标名 r_X_s_Y）。在「选择PK图标」弹窗中设置。
  final String regularPkRedIcon;
  final String regularPkBlueIcon;

  /// 9. 团播双人PK血条（1.1.55 console_dual_pk_*）：独立于直播间双人/四人PK动态血条。
  final bool dualPkEnabled;
  final int dualPkLeftAmount;
  final int dualPkRightAmount;
  final int dualPkLeftWinCount;
  final int dualPkRoundStartMs;
  final String dualPkLeftGift;
  final String dualPkRightGift;
  final GroupState group;
  final DisplayState display;
  final List<CustomDanmaku>? customDanmaku;
  final AppIconVariant iconVariant;

  RoomState({
    this.background = const BackgroundState(),
    this.captureInput = '',
    this.capturedInput = '',
    this.capturedRoomId = '',
    this.danmakuMode = DanmakuMode.system,
    this.anchor = const AnchorState(),
    ViewersState? viewers,
    this.me = const MyInfoState(),
    this.giftTray = GiftTrayStyle.apexKing,
    RanksState? ranks,
    this.singleVote = const SingleVoteState(),
    this.teamPk = const TeamPkState(),
    this.pkMode = PkMode.none,
    this.pkStartedAtMs = 0,
    this.pkBonusConsumed = false,
    this.pkEndAcknowledged = false,
    this.showInputAvatar = false,
    this.regularPkRedIcon = 'r_6_s_1',
    this.regularPkBlueIcon = 'r_5_s_2',
    this.dualPkEnabled = false,
    this.dualPkLeftAmount = 0,
    this.dualPkRightAmount = 0,
    this.dualPkLeftWinCount = 0,
    this.dualPkRoundStartMs = 0,
    this.dualPkLeftGift = '小心心',
    this.dualPkRightGift = '抖音',
    GroupState? group,
    this.display = const DisplayState(),
    this.customDanmaku,
    this.iconVariant = AppIconVariant.defaultIcon,
  }) : viewers = viewers ?? ViewersState(),
       ranks = ranks ?? RanksState(),
       group = group ?? GroupState();

  factory RoomState.initial() => RoomState();

  RoomState copyWith({
    BackgroundState? background,
    String? captureInput,
    String? capturedInput,
    String? capturedRoomId,
    DanmakuMode? danmakuMode,
    AnchorState? anchor,
    ViewersState? viewers,
    MyInfoState? me,
    GiftTrayStyle? giftTray,
    RanksState? ranks,
    SingleVoteState? singleVote,
    TeamPkState? teamPk,
    PkMode? pkMode,
    int? pkStartedAtMs,
    bool? pkBonusConsumed,
    bool? pkEndAcknowledged,
    bool? showInputAvatar,
    String? regularPkRedIcon,
    String? regularPkBlueIcon,
    bool? dualPkEnabled,
    int? dualPkLeftAmount,
    int? dualPkRightAmount,
    int? dualPkLeftWinCount,
    int? dualPkRoundStartMs,
    String? dualPkLeftGift,
    String? dualPkRightGift,
    GroupState? group,
    DisplayState? display,
    List<CustomDanmaku>? customDanmaku,
    bool clearCustomDanmaku = false,
    AppIconVariant? iconVariant,
  }) => RoomState(
    background: background ?? this.background,
    captureInput: captureInput ?? this.captureInput,
    capturedInput: capturedInput ?? this.capturedInput,
    capturedRoomId: capturedRoomId ?? this.capturedRoomId,
    danmakuMode: danmakuMode ?? this.danmakuMode,
    anchor: anchor ?? this.anchor,
    viewers: viewers ?? this.viewers,
    me: me ?? this.me,
    giftTray: giftTray ?? this.giftTray,
    ranks: ranks ?? this.ranks,
    singleVote: singleVote ?? this.singleVote,
    teamPk: teamPk ?? this.teamPk,
    pkMode: pkMode ?? this.pkMode,
    pkStartedAtMs: pkStartedAtMs ?? this.pkStartedAtMs,
    pkBonusConsumed: pkBonusConsumed ?? this.pkBonusConsumed,
    pkEndAcknowledged: pkEndAcknowledged ?? this.pkEndAcknowledged,
    showInputAvatar: showInputAvatar ?? this.showInputAvatar,
    regularPkRedIcon: regularPkRedIcon ?? this.regularPkRedIcon,
    regularPkBlueIcon: regularPkBlueIcon ?? this.regularPkBlueIcon,
    dualPkEnabled: dualPkEnabled ?? this.dualPkEnabled,
    dualPkLeftAmount: dualPkLeftAmount ?? this.dualPkLeftAmount,
    dualPkRightAmount: dualPkRightAmount ?? this.dualPkRightAmount,
    dualPkLeftWinCount: dualPkLeftWinCount ?? this.dualPkLeftWinCount,
    dualPkRoundStartMs: dualPkRoundStartMs ?? this.dualPkRoundStartMs,
    dualPkLeftGift: dualPkLeftGift ?? this.dualPkLeftGift,
    dualPkRightGift: dualPkRightGift ?? this.dualPkRightGift,
    group: group ?? this.group,
    display: display ?? this.display,
    customDanmaku: clearCustomDanmaku
        ? null
        : (customDanmaku ?? this.customDanmaku),
    iconVariant: iconVariant ?? this.iconVariant,
  );

  /// 双人/四人 PK 模式（直播间动态血条）。
  bool get isLivePk => pkMode == PkMode.liveDouble || pkMode == PkMode.liveQuad;

  int get pkDurationMs => display.pkDurationMinutes * 60 * 1000;

  /// 首次送礼 2 倍加成窗口时长（1.1.55：PK 开始后前 15 秒）。
  static const int pkBonusWindowMs = 15000;

  int pkRemainingSecondsAt(int nowMs) {
    if (!isLivePk || pkStartedAtMs <= 0) return 0;
    final left = pkStartedAtMs + pkDurationMs - nowMs;
    if (left <= 0) return 0;
    return (left / 1000).ceil();
  }

  bool isLivePkActiveAt(int nowMs) =>
      isLivePk && pkStartedAtMs > 0 && nowMs < pkStartedAtMs + pkDurationMs;

  /// 团播双人PK每轮时长（1.1.55：60 秒）与前 30 秒「双倍助力」窗口。
  static const int dualPkRoundMs = 60000;
  static const int dualPkBonusMs = 30000;

  int dualPkRoundRemainingSecondsAt(int nowMs) {
    if (!dualPkEnabled || dualPkRoundStartMs <= 0) return 0;
    final pos = (nowMs - dualPkRoundStartMs).clamp(0, 1 << 50) % dualPkRoundMs;
    return ((dualPkRoundMs - pos) / 1000).ceil();
  }

  int dualPkBonusRemainingSecondsAt(int nowMs) {
    if (!dualPkEnabled || dualPkRoundStartMs <= 0) return 0;
    final pos = (nowMs - dualPkRoundStartMs).clamp(0, 1 << 50) % dualPkRoundMs;
    if (pos >= dualPkBonusMs) return 0;
    return ((dualPkBonusMs - pos) / 1000).ceil();
  }

  bool isPkBonusActiveAt(int nowMs) =>
      isLivePkActiveAt(nowMs) &&
      !pkBonusConsumed &&
      nowMs < pkStartedAtMs + pkBonusWindowMs;

  /// 状态版本：2 = 在线人数默认值从 4000 改为 100000（旧存档 4000 自动迁移）。
  static const int currentStateVersion = 2;

  Map<String, dynamic> toJson() => {
    'version': currentStateVersion,
    'background': background.toJson(),
    'captureInput': captureInput,
    'capturedInput': capturedInput,
    'capturedRoomId': capturedRoomId,
    'danmakuMode': danmakuMode.name,
    'anchor': anchor.toJson(),
    'viewers': viewers.toJson(),
    'me': me.toJson(),
    'giftTray': giftTray.name,
    'ranks': ranks.toJson(),
    'singleVote': singleVote.toJson(),
    'teamPk': teamPk.toJson(),
    'pkMode': pkMode.name,
    'pkStartedAtMs': pkStartedAtMs,
    'pkBonusConsumed': pkBonusConsumed,
    'pkEndAcknowledged': pkEndAcknowledged,
    'showInputAvatar': showInputAvatar,
    'regularPkRedIcon': regularPkRedIcon,
    'regularPkBlueIcon': regularPkBlueIcon,
    'dualPkEnabled': dualPkEnabled,
    'dualPkLeftAmount': dualPkLeftAmount,
    'dualPkRightAmount': dualPkRightAmount,
    'dualPkLeftWinCount': dualPkLeftWinCount,
    'dualPkRoundStartMs': dualPkRoundStartMs,
    'dualPkLeftGift': dualPkLeftGift,
    'dualPkRightGift': dualPkRightGift,
    'group': group.toJson(),
    'display': display.toJson(),
    'customDanmaku': customDanmaku?.map((e) => e.toJson()).toList(),
    'iconVariant': iconVariant.name,
  };

  factory RoomState.fromJson(Map<String, dynamic> json) {
    final custom = json['customDanmaku'];
    final anchor = AnchorState.fromJson(_map(json['anchor']));
    final rawMe = MyInfoState.fromJson(_map(json['me']));
    // 主播粉丝牌与我的信息粉丝团是同一个设置：加载旧存档时统一以主播粉丝牌为准。
    final me = rawMe.copyWith(
      fanLevel: anchor.fanClubLevel,
      fanBadgeVersion: anchor.fanBadgeVersion,
    );
    final stateVersion = _int(json['version'], 1);
    var viewers = ViewersState.fromJson(_map(json['viewers']));
    // 旧存档迁移：v1 默认在线人数 4000 → 新默认 100000（只迁移仍是旧默认值的存档）。
    if (stateVersion < RoomState.currentStateVersion &&
        viewers.onlineCount == 4000) {
      viewers = viewers.copyWith(onlineCount: 100000);
    }
    return RoomState(
      background: BackgroundState.fromJson(_map(json['background'])),
      captureInput: _str(json['captureInput'], ''),
      capturedInput: _str(json['capturedInput'], ''),
      capturedRoomId: _str(json['capturedRoomId'], ''),
      danmakuMode: enumByName(
        DanmakuMode.values,
        _strOrNull(json['danmakuMode']),
        DanmakuMode.system,
      ),
      anchor: anchor,
      viewers: viewers,
      me: me,
      giftTray: enumByName(
        GiftTrayStyle.values,
        _strOrNull(json['giftTray']),
        GiftTrayStyle.apexKing,
      ),
      ranks: RanksState.fromJson(_map(json['ranks'])),
      singleVote: SingleVoteState.fromJson(_map(json['singleVote'])),
      teamPk: TeamPkState.fromJson(_map(json['teamPk'])),
      pkMode: enumByName(
        PkMode.values,
        _strOrNull(json['pkMode']),
        PkMode.none,
      ),
      pkStartedAtMs: _int(json['pkStartedAtMs'], 0),
      pkBonusConsumed: _bool(json['pkBonusConsumed'], false),
      pkEndAcknowledged: _bool(json['pkEndAcknowledged'], false),
      showInputAvatar: _bool(json['showInputAvatar'], false),
      regularPkRedIcon: _str(json['regularPkRedIcon'], 'r_6_s_1'),
      regularPkBlueIcon: _str(json['regularPkBlueIcon'], 'r_5_s_2'),
      dualPkEnabled: _bool(json['dualPkEnabled'], false),
      dualPkLeftAmount: _int(json['dualPkLeftAmount'], 0),
      dualPkRightAmount: _int(json['dualPkRightAmount'], 0),
      dualPkLeftWinCount: _int(json['dualPkLeftWinCount'], 0),
      dualPkRoundStartMs: _int(json['dualPkRoundStartMs'], 0),
      dualPkLeftGift: _str(json['dualPkLeftGift'], '小心心'),
      dualPkRightGift: _str(json['dualPkRightGift'], '抖音'),
      group: GroupState.fromJson(_map(json['group'])),
      display: DisplayState.fromJson(_map(json['display'])),
      customDanmaku: custom is List
          ? custom.map((e) => CustomDanmaku.fromJson(_map(e))).toList()
          : null,
      iconVariant: enumByName(
        AppIconVariant.values,
        _strOrNull(json['iconVariant']),
        AppIconVariant.defaultIcon,
      ),
    );
  }
}
