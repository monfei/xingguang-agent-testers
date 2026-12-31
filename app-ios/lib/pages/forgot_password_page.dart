import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../widgets/auth_widgets.dart';

class ForgotPasswordPage extends StatelessWidget {
  const ForgotPasswordPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AuthFormScaffold(
      title: '忘记密码',
      children: [
        const SizedBox(height: 48),
        const Icon(Icons.lock_reset, size: 72, color: AppColors.primary),
        const SizedBox(height: 18),
        const Text(
          '暂不支持找回密码',
          textAlign: TextAlign.center,
          style: TextStyle(
              color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        const Text(
          '当前未接入短信验证，无法安全地验证身份。\n请登录后在「个人中心 → 修改密码」中修改密码。',
          textAlign: TextAlign.center,
          style: TextStyle(
              color: AppColors.textSecondary, fontSize: 14, height: 1.6),
        ),
        const SizedBox(height: 32),
        GradientActionButton(
          label: '返回登录',
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
