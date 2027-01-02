import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/session_controller.dart';
import '../widgets/blocked_page.dart';
import '../widgets/room/svip_purchase_sheet.dart';

/// 底部栏「SVIP」页（白底黑字）：
/// - 已开通：显示「您已是尊贵的SVIP」+ 到期时间；
/// - 未开通/已过期：显示「未开通 SVIP」；
/// - 开通会员面板直接嵌入页面（选套餐 / 购买卡密 / 验证开通）。
class SvipPage extends StatelessWidget {
  const SvipPage({super.key});

  static const Color _pageBg = Color(0xFFF6F6FA);
  static const Color _textPrimary = Color(0xFF16161F);
  static const Color _textSecondary = Color(0xFF8A8A99);
  static const Color _border = Color(0xFFECECF2);

  @override
  Widget build(BuildContext context) {
    // iOS 白名单账号（服务端 hideTabs 含 svip）：整个 SVIP 页面不可访问。
    if (isTabBlocked(context, 'svip')) return const BlockedTabPage();
    final session = context.watch<SessionController>();
    final isSvip = session.isSvipActive;
    final rawExpiry = session.user?.svipExpiresAt;
    final expiry = (isSvip && rawExpiry != null && rawExpiry.isNotEmpty)
        ? rawExpiry.split('T').first
        : null;
    // 嵌在 MainShell 的 Scaffold 里：外层已按键盘高度收缩，这里不再二次收缩。
    return MediaQuery.removeViewInsets(
      context: context,
      removeBottom: true,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: _pageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: const Text(
          'SVIP',
          style: TextStyle(color: _textPrimary, fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _border),
            ),
            child: Column(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSvip
                        ? const Color(0xFFFFF3D6)
                        : const Color(0xFFF0F0F4),
                  ),
                  child: Icon(
                    Icons.workspace_premium,
                    size: 36,
                    color: isSvip
                        ? const Color(0xFFD99A1E)
                        : const Color(0xFFB0B0BC),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  isSvip ? '您已是尊贵的SVIP' : '未开通 SVIP',
                  key: const Key('svipStatusTitle'),
                  style: const TextStyle(
                    color: _textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                if (isSvip)
                  Text(
                    expiry != null ? 'SVIP到期时间：$expiry' : 'SVIP已开通',
                    key: const Key('svipExpiryText'),
                    style: const TextStyle(
                      color: Color(0xFFB57A00),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else
                  const Text(
                    '开通 SVIP 享受会员专属功能',
                    style: TextStyle(
                      color: _textSecondary,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const SvipPurchasePanel(),
        ],
      ),
      ),
    );
  }
}
