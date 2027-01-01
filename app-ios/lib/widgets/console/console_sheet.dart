import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../pages/guide_page.dart';
import '../../pages/personal_center_page.dart';
import '../../services/benefits_service.dart';
import '../../services/capture_log_service.dart';
import '../../state/room_controller.dart';
import '../../state/session_controller.dart';
import '../room/avatar_view.dart';
import 'app_update_card.dart';
import 'console_widgets.dart';
import 'section10_group.dart';
import 'section11_display.dart';
import 'section12_custom_danmaku.dart';
import 'section1_screen.dart';
import 'section2_danmaku.dart';
import 'section3_anchor.dart';
import 'section4_viewers.dart';
import 'section5_me.dart';
import 'section6_gift_tray.dart';
import 'section7_ranks.dart';
import 'section8_single_vote.dart';
import 'section9_team_pk.dart';

/// Whether the console bottom sheet is currently open (used by clipboard
/// auto-fill so it doesn't stack a second sheet).
bool consoleSheetOpen = false;

Future<void> showConsoleSheet(
  BuildContext context,
  RoomController controller,
) async {
  consoleSheetOpen = true;
  // 线上排查「点控制台闪退」用：先记一条打开日志，崩溃后最后一条日志即定位点。
  unawaited(
    CaptureLogService.instance
        .log('console_open', '打开控制台', level: 'info')
        .catchError((Object _) {}),
  );
  try {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ConsoleSheet(controller: controller),
    );
  } finally {
    consoleSheetOpen = false;
  }
}

class ConsoleSheet extends StatelessWidget {
  const ConsoleSheet({super.key, required this.controller});

  final RoomController controller;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    // 键盘弹起时面板高度收缩到键盘上方剩余空间：否则 0.92 屏高的面板会向上溢出，
    // 顶部标题和关闭按钮被顶出屏幕（点右上角 X 会误点到列表里的邀请横幅）。
    final height = math.min(
      media.size.height * 0.92,
      math.max(0.0, media.size.height - keyboard),
    );
    // 控制台以模态底部弹层展示，必须自带 ScaffoldMessenger/Scaffold，
    // 否则 showConsoleSnack 的提示会显示在弹层背后的页面底部，用户看不到。
    // 键盘弹起时整块弹层上移键盘高度，内部 Scaffold 不再二次收缩（否则内容会被裁成顶部一条）。
    return ScaffoldMessenger(
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: MediaQuery.removeViewInsets(
          context: context,
          removeBottom: true,
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            backgroundColor: Colors.transparent,
            body: Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                key: const Key('consoleSheetPanel'),
                height: height,
                decoration: const BoxDecoration(
                  color: AppColors.consoleBg,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: SafeArea(
                  top: false,
                  child: ConsoleBody(
                    controller: controller,
                    title: '控制台',
                    showCloseButton: true,
                    showDragHandle: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 底部栏「设置」页：原直播间右下角箭头（分享/控制台）弹窗作为整页展示。
class ConsolePage extends StatelessWidget {
  const ConsolePage({super.key, required this.controller});

  final RoomController controller;

  @override
  Widget build(BuildContext context) {
    // 该页嵌在 MainShell 的 Scaffold 里：外层已按键盘高度收缩，这里不能再收缩一次
    // （否则键盘弹起时内容只剩顶部一条），同时去掉残留 viewInsets 避免列表底部多出空白。
    return MediaQuery.removeViewInsets(
      context: context,
      removeBottom: true,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: AppColors.consoleBg,
        body: SafeArea(
          bottom: false,
          child: ConsoleBody(
            controller: controller,
            title: '设置',
            showVersionCard: true,
            showLogout: true,
          ),
        ),
      ),
    );
  }
}

/// 控制台内容主体：既用于直播间底部箭头弹出的 ConsoleSheet，
/// 也用于底部栏「设置」页（ConsolePage）。
class ConsoleBody extends StatelessWidget {
  const ConsoleBody({
    super.key,
    required this.controller,
    required this.title,
    this.showCloseButton = false,
    this.showDragHandle = false,
    this.showVersionCard = false,
    this.showLogout = false,
  });

  final RoomController controller;
  final String title;
  final bool showCloseButton;
  final bool showDragHandle;
  final bool showVersionCard;
  final bool showLogout;

  Future<void> _showInviteCode(BuildContext context) async {
    final token = context.read<SessionController>().token;
    if (token == null) return;
    try {
      final data = await context.read<BenefitsService>().fetchInviteCode(token);
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: const Color(0xFF1E1D33),
          title: const Text('我的邀请码'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableText(
                '${data['inviteCode'] ?? ''}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 4,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '已邀请 ${data['invitedCount'] ?? 0} 人',
                style: const TextStyle(color: Color(0xFF9A9AB5), fontSize: 12),
              ),
              if (data['isAgent'] == false) ...[
                const SizedBox(height: 4),
                const Text(
                  '还不是代理：邀请好友注册无返点，升级代理后可得返点',
                  style: TextStyle(color: Color(0xFF9A9AB5), fontSize: 10),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('关闭'),
            ),
          ],
        ),
      );
    } on ApiException catch (e) {
      if (context.mounted) showConsoleSnack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    // 控制台按固定尺寸排版：超大字号（2.0x）下标签会被挤成一字一行，这里封顶到 1.0。
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.8,
      maxScaleFactor: 1.0,
      child: Column(
      children: [
        if (showDragHandle) ...[
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
        SizedBox(
          height: 56,
          width: double.infinity,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Positioned(
                left: 16,
                top: 6,
                child: GestureDetector(
                  key: const Key('guideButton'),
                  onTap: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute(builder: (_) => const GuidePage())),
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.menu_book, color: Colors.white, size: 22),
                      Text(
                        '使用指南',
                        style: TextStyle(color: Colors.white70, fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ),
              if (showCloseButton)
                Positioned(
                  right: 16,
                  child: GestureDetector(
                    key: const Key('consoleCloseButton'),
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            key: const Key('consoleListView'),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              GestureDetector(
                key: const Key('inviteBanner'),
                onTap: () => _showInviteCode(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2A1F0E),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.warning.withValues(alpha: 0.45),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.campaign, color: AppColors.warning, size: 20),
                      Spacer(),
                      Text(
                        '邀请好友赚积分兑换好礼！',
                        style: TextStyle(
                          color: AppColors.warning,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              GestureDetector(
                key: const Key('personalCenterCard'),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const PersonalCenterPage(),
                  ),
                ),
                child: Container(
                  height: 84,
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: const LinearGradient(
                      colors: [Color(0xFF2B6FD8), Color(0xFF3F8BE8)],
                    ),
                  ),
                  child: const Row(
                    children: [
                      AvatarView(
                        path: null,
                        fallbackAsset: 'assets/room/mysterious_person.png',
                        size: 44,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '进入个人中心',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              '修改钻石、开通 SVIP',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: Colors.white),
                    ],
                  ),
                ),
              ),
              if (showVersionCard) ...[
                const SizedBox(height: 12),
                const AppUpdateCard(),
              ],
              const SizedBox(height: 14),
              Section1Screen(controller: controller),
              Section2Danmaku(controller: controller),
              Section3Anchor(controller: controller),
              Section4Viewers(controller: controller),
              Section5Me(controller: controller),
              if (!context.watch<SessionController>().giftTrayDisabled)
                Section6GiftTray(controller: controller),
              Section7Ranks(controller: controller),
              Section8SingleVote(controller: controller),
              Section9TeamPk(controller: controller),
              Section10Group(controller: controller),
              Section11Display(controller: controller),
              Section12CustomDanmaku(controller: controller),
              if (showLogout) ...[
                const SizedBox(height: 2),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    key: const Key('settingsLogoutButton'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      foregroundColor: AppColors.danger,
                      side: const BorderSide(color: AppColors.danger),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () async {
                      await context.read<SessionController>().logout();
                    },
                    child: const Text(
                      '退出登录',
                      style: TextStyle(fontSize: 16),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
      ),
    );
  }
}
