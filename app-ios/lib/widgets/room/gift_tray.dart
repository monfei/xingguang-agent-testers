import '../../models/enums.dart';

/// 1.1.55「6. 礼物托盘」：大礼物连击横幅的托盘动画皮肤。
///
/// 原版逻辑（console_selected_gift_tray_asset + aPF）：只有当礼物单价
/// ≥ 999 钻且走连击/大礼物横幅时才在横幅上叠加选中的托盘动画
/// （巅峰王者 / 玫瑰公爵 / 都市游侠），不是常驻在直播间底部的装饰。
const int kGiftTrayMinPrice = 999;

String? giftTrayAsset(GiftTrayStyle style) => switch (style) {
  GiftTrayStyle.apexKing => 'assets/console/apex_king.image',
  GiftTrayStyle.roseDuke => 'assets/console/rose_duke.image',
  GiftTrayStyle.urbanRanger => 'assets/console/urban_ranger.image',
  GiftTrayStyle.off => null,
};
