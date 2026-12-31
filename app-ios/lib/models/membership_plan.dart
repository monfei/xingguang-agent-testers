int _asInt(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

String _asStr(Object? v, [String fallback = '']) =>
    v is String ? v : fallback;

/// 用户端可见的会员套餐（只含售价，不含代理价与返点）。
class MembershipPlan {
  const MembershipPlan({
    required this.id,
    required this.name,
    required this.days,
    required this.priceCents,
  });

  final int id;
  final String name;
  final int days;
  final int priceCents;

  factory MembershipPlan.fromJson(Map<String, dynamic> json) => MembershipPlan(
        id: _asInt(json['id']),
        name: _asStr(json['name']),
        days: _asInt(json['days']),
        priceCents: _asInt(json['priceCents']),
      );
}

String formatPlanYuan(int cents) {
  if (cents % 100 == 0) return '¥${cents ~/ 100}';
  return '¥${(cents / 100).toStringAsFixed(2)}';
}
