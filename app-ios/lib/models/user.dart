class User {
  final int id;
  final String phone;
  final String nickname;
  final int diamonds;
  final bool isSvip;
  final String? svipExpiresAt;
  final String createdAt;
  final String avatar;

  const User({
    required this.id,
    required this.phone,
    required this.nickname,
    this.diamonds = 0,
    this.isSvip = false,
    this.svipExpiresAt,
    this.createdAt = '',
    this.avatar = '',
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
      );
}
