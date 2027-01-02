class User {
  final int id;
  final String phone;
  final String nickname;
  final int diamonds;
  final bool isSvip;
  final String? svipExpiresAt;
  final String createdAt;
  final String avatar;

  /// 服务端按账号下发的底部 tab 隐藏标记（如 ['svip','agent']）。
  /// 只在 iOS 原生 App 生效；安卓端/网页版忽略。
  final List<String> hideTabs;

  const User({
    required this.id,
    required this.phone,
    required this.nickname,
    this.diamonds = 0,
    this.isSvip = false,
    this.svipExpiresAt,
    this.createdAt = '',
    this.avatar = '',
    this.hideTabs = const [],
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
        id: (json['id'] as num?)?.toInt() ?? 0,
        phone: json['phone'] as String? ?? '',
        nickname: json['nickname'] as String? ?? '',
        diamonds: (json['diamonds'] as num?)?.toInt() ?? 0,
        isSvip: json['isSvip'] == true,
        svipExpiresAt: json['svipExpiresAt'] is String
            ? json['svipExpiresAt'] as String
            : null,
        createdAt: json['createdAt'] as String? ?? '',
        avatar: json['avatar'] as String? ?? '',
        hideTabs: json['hideTabs'] is List
            ? (json['hideTabs'] as List)
                .map((e) => '$e')
                .toList(growable: false)
            : const [],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'phone': phone,
        'nickname': nickname,
        'diamonds': diamonds,
        'isSvip': isSvip,
        'svipExpiresAt': svipExpiresAt,
        'createdAt': createdAt,
        'avatar': avatar,
        'hideTabs': hideTabs,
      };

  User copyWith({int? diamonds, String? nickname, String? avatar}) => User(
        id: id,
        phone: phone,
        nickname: nickname ?? this.nickname,
        diamonds: diamonds ?? this.diamonds,
        isSvip: isSvip,
        svipExpiresAt: svipExpiresAt,
        createdAt: createdAt,
        avatar: avatar ?? this.avatar,
        hideTabs: hideTabs,
      );
}
