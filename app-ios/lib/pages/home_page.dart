import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_notice_service.dart';
import '../services/app_update_service.dart';
import '../state/session_controller.dart';

/// 底部栏「首页」页（白底黑字）：展示当前账号概况（昵称/账号/钻石/SVIP）
/// 与「进入直播间」「开通会员」两个大卡片入口。
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.onNavigate});

  /// 切换底部栏页签：0 首页 / 1 SVIP / 2 开始 / 3 代理 / 4 设置。
  final ValueChanged<int> onNavigate;

  static const Color _pageBg = Color(0xFFF6F6FA);
  static const Color _textPrimary = Color(0xFF16161F);
  static const Color _textSecondary = Color(0xFF8A8A99);
  static const Color _cardBorder = Color(0xFFECECF2);
  static const Color _accent = Color(0xFF6C4DF6);

  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user;
    final isSvip = context.watch<SessionController>().isSvipActive;
    return Scaffold(
      backgroundColor: _pageBg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          children: [
            const Row(
              children: [
                Icon(Icons.auto_awesome, color: _accent),
                SizedBox(width: 8),
                Text(
                  '极光之恋',
                  style: TextStyle(
                    color: _textPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const _ActivityBanner(),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user?.nickname ?? '极光之恋',
                    key: const Key('homeNickname'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _textPrimary,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '账号 ${user?.phone ?? '—'}',
                        key: const Key('homeAccount'),
                        style: const TextStyle(
                          color: _textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.diamond,
                            color: Color(0xFF39A6E8),
                            size: 16,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '钻石 ${user?.diamonds ?? 0}',
                            key: const Key('homeDiamonds'),
                            style: const TextStyle(
                              color: _textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isSvip
                              ? const Color(0xFFFFF3D6)
                              : const Color(0xFFF0F0F4),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          isSvip ? 'SVIP' : '未开通 SVIP',
                          key: const Key('homeSvipStatus'),
                          style: TextStyle(
                            color: isSvip
                                ? const Color(0xFFB57A00)
                                : _textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _HomeBigCard(
              key: const Key('homeStartButton'),
              icon: Icons.play_circle_fill_rounded,
              colors: const [Color(0xFF7C5CFF), Color(0xFF5B3DF5)],
              title: '进入直播间',
              subtitle: '进入直播间画面',
              onTap: () => onNavigate(2),
            ),
            const SizedBox(height: 14),
            _HomeBigCard(
              key: const Key('homeSvipButton'),
              icon: Icons.workspace_premium_rounded,
              colors: const [Color(0xFF3AA7F0), Color(0xFF2B6FD8)],
              title: '开通会员',
              subtitle: 'SVIP 开通与到期查询',
              onTap: () => onNavigate(1),
            ),
            const SizedBox(height: 22),
            const Center(
              child: Text(
                'app仅供本地娱乐，不产生任何真实数据',
                style: TextStyle(color: _textSecondary, fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 首页两个醒目的大卡片按钮。
class _HomeBigCard extends StatelessWidget {
  const _HomeBigCard({
    super.key,
    required this.icon,
    required this.colors,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final List<Color> colors;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ),
            boxShadow: [
              BoxShadow(
                color: colors.last.withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: Colors.white, size: 34),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.82),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_rounded,
                color: Colors.white,
                size: 26,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 首页活动 Banner：读取后台「运营配置」中的活动 Banner，开关关闭时不占空间。
class _ActivityBanner extends StatefulWidget {
  const _ActivityBanner();

  @override
  State<_ActivityBanner> createState() => _ActivityBannerState();
}

class _ActivityBannerState extends State<_ActivityBanner> {
  late final Future<AppNoticeConfig?> _future = const AppNoticeService().fetch();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppNoticeConfig?>(
      future: _future,
      builder: (context, snapshot) {
        final cfg = snapshot.data;
        if (cfg == null || !cfg.bannerEnabled || cfg.bannerUrl.isEmpty) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GestureDetector(
            key: const Key('homeActivityBanner'),
            behavior: HitTestBehavior.opaque,
            onTap: cfg.bannerLink.isEmpty
                ? null
                : () => const AppUpdateService().openDownloadPage(cfg.bannerLink),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.network(
                cfg.bannerUrl,
                height: 100,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
    );
  }
}
