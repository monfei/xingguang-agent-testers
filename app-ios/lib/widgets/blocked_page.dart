import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/session_controller.dart';

/// 服务端 user.hideTabs 下发的隐藏标记是否对当前账号/平台生效：
/// 仅 iOS 原生 App 且白名单账号（如 18250108856）才生效；安卓端/网页版不受影响。
bool isTabBlocked(BuildContext context, String tabKey) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return false;
  final user = context.watch<SessionController>().user;
  return user != null && user.hideTabs.contains(tabKey);
}

/// 被隐藏 tab 的整页占位：整个页面无法访问（不显示 SVIP 卡片/套餐或代理内容）。
class BlockedTabPage extends StatelessWidget {
  const BlockedTabPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('tabBlockedPage'),
      backgroundColor: const Color(0xFFF6F6FA),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.block_outlined, size: 56, color: Color(0xFFB0B0BC)),
            SizedBox(height: 12),
            Text(
              '页面暂时无法访问',
              style: TextStyle(color: Color(0xFF8A8A99), fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}
