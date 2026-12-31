import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/app_config.dart';
import '../core/storage.dart';
import '../core/theme.dart';
import '../core/validators.dart';
import '../services/auth_service.dart';
import '../state/session_controller.dart';
import '../widgets/auth_widgets.dart';
import 'forgot_password_page.dart';
import 'register_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscure = true;
  // 网页端默认勾选「记住密码」（账号和密码都会保存在浏览器本地）。
  bool _remember = kIsWeb;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _restoreRemembered();
  }

  Future<void> _restoreRemembered() async {
    try {
      final saved = await context
          .read<AppStorage>()
          .readRememberedCredentials();
      if (!mounted) return;
      setState(() {
        // 网页端默认保持勾选；非网页端沿用已保存的勾选状态。
        _remember = kIsWeb ? true : saved.enabled;
        if (saved.enabled) {
          _phoneController.text = saved.phone;
          _passwordController.text = saved.password;
        }
      });
    } catch (_) {
      // Ignore storage errors on startup.
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final phone = _phoneController.text.trim();
    final password = _passwordController.text;
    final error = validatePhone(phone) ?? validatePassword(password);
    if (error != null) {
      _snack(error);
      return;
    }
    setState(() => _submitting = true);
    final storage = context.read<AppStorage>();
    final session = context.read<SessionController>();
    try {
      await session.login(phone, password);
      await storage.saveRememberedCredentials(
        enabled: _remember,
        phone: _remember ? phone : null,
        password: _remember ? password : null,
      );
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } catch (_) {
      if (mounted) _snack('登录失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _cancelAccount() async {
    final phoneController = TextEditingController(text: _phoneController.text);
    final passwordController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('注销账号'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('请输入手机号和密码确认注销，注销后账号数据无法恢复。'),
            const SizedBox(height: 12),
            TextField(
              controller: phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(hintText: '手机号'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: passwordController,
              obscureText: true,
              decoration: const InputDecoration(hintText: '密码'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              '确认注销',
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
    final phone = phoneController.text.trim();
    final password = passwordController.text;
    phoneController.dispose();
    passwordController.dispose();
    if (confirmed != true || !mounted) return;
    final error = validatePhone(phone) ?? validatePassword(password);
    if (error != null) {
      _snack(error);
      return;
    }
    try {
      // Use the auth service directly so the session/root gate does not
      // switch to the live room while the account is being deleted.
      final auth = context.read<AuthService>();
      final result = await auth.login(phone, password);
      await auth.deleteAccount(result.token, password);
      if (mounted) _snack('账号已注销');
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } catch (_) {
      if (mounted) _snack('注销失败，请稍后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    // 矮屏（如 iPhone Safari 带底部工具栏的网页版）整体收紧登录页，
    // 让「立即注册」按钮也能在首屏直接看到，不需要往下滚。
    final compact = MediaQuery.sizeOf(context).height < 860;
    // 大字体（系统字号 > 1.15）时再收紧一档，保证小屏 + 大字号也能首屏看到「立即注册」。
    final dense = compact && MediaQuery.textScalerOf(context).scale(1.0) > 1.15;
    final logoSize = dense ? 64.0 : (compact ? 96.0 : 150.0);
    final fieldPadding = dense
        ? const EdgeInsets.symmetric(horizontal: 16, vertical: 8)
        : compact
            ? const EdgeInsets.symmetric(horizontal: 16, vertical: 12)
            : null;
    final linkStyle = compact
        ? TextButton.styleFrom(
            minimumSize: const Size(0, 32),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          )
        : null;
    return Scaffold(
      body: Container(
        decoration: authBackgroundDecoration(),
        child: SafeArea(
          child: GestureDetector(
            onTap: () => FocusScope.of(context).unfocus(),
            child: KeyboardRevealScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: dense ? 2 : (compact ? 8 : 26)),
                  Center(
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.55),
                            blurRadius: compact ? 26 : 40,
                            spreadRadius: compact ? 2 : 6,
                          ),
                        ],
                      ),
                      child: Image.asset(
                        'assets/room/mysterious_person.png',
                        height: logoSize,
                        width: logoSize,
                      ),
                    ),
                  ),
                  SizedBox(height: dense ? 2 : (compact ? 4 : 10)),
                  Center(
                    child: Text(
                      '极光之恋',
                      style: TextStyle(
                        fontSize: dense ? 23 : (compact ? 27 : 34),
                        fontWeight: FontWeight.w800,
                        letterSpacing: dense ? 4 : (compact ? 6 : 8),
                        color: Colors.white,
                        shadows: const [
                          Shadow(color: Color(0xAA8B5CF6), blurRadius: 18),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: dense ? 6 : (compact ? 12 : 22)),
                  const AuthFieldLabel('手机号'),
                  Semantics(
                    label: '手机号',
                    child: TextField(
                      key: const Key('phoneField'),
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      maxLength: 11,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(fontSize: 16),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: '请输入11位手机号',
                        contentPadding: fieldPadding,
                        prefixIcon: const Icon(
                          Icons.phone_iphone,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: dense ? 4 : (compact ? 8 : 14)),
                  const AuthFieldLabel('密码'),
                  Semantics(
                    label: '密码',
                    child: TextField(
                      key: const Key('passwordField'),
                      controller: _passwordController,
                      keyboardType: TextInputType.visiblePassword,
                      obscureText: _obscure,
                      maxLength: 64,
                      textInputAction: TextInputAction.done,
                      style: const TextStyle(fontSize: 16),
                      onSubmitted: (_) => _submitting ? null : _submit(),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: '请输入密码',
                        contentPadding: fieldPadding,
                        prefixIcon: const Icon(
                          Icons.lock_outline,
                          color: AppColors.textSecondary,
                        ),
                        suffixIcon: IconButton(
                          tooltip: _obscure ? '显示密码' : '隐藏密码',
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: AppColors.textSecondary,
                          ),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: dense ? 2 : (compact ? 4 : 8)),
                  Row(
                    children: [
                      Semantics(
                        label: '记住密码',
                        checked: _remember,
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Center(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: Checkbox(
                                key: const Key('rememberCheckbox'),
                                value: _remember,
                                activeColor: AppColors.primary,
                                side: const BorderSide(
                                  color: AppColors.textSecondary,
                                  width: 1.5,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                onChanged: (v) =>
                                    setState(() => _remember = v ?? false),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _remember = !_remember),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '记住密码',
                                maxLines: 1,
                                softWrap: false,
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      TextButton(
                        key: const Key('forgotPasswordLink'),
                        style: linkStyle,
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ForgotPasswordPage(),
                          ),
                        ),
                        child: const Text(
                          '忘记密码？',
                          style: TextStyle(color: AppColors.primary),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: dense ? 4 : (compact ? 8 : 12)),
                  GradientActionButton(
                    key: const Key('loginButton'),
                    label: '登录',
                    loading: _submitting,
                    height: dense ? 42 : (compact ? 48 : 54),
                    onTap: _submitting ? null : _submit,
                  ),
                  SizedBox(height: dense ? 6 : (compact ? 12 : 22)),
                  const AgreementNotice(),
                  SizedBox(height: dense ? 0 : (compact ? 2 : 6)),
                  Text(
                    AppConfig.versionLabel,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: compact ? 12 : 13,
                    ),
                  ),
                  SizedBox(height: dense ? 6 : (compact ? 12 : 26)),
                  Row(
                    children: [
                      const Expanded(
                        child: Divider(color: AppColors.fieldBorder),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          '还没有账号？',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: compact ? 13 : 14,
                          ),
                        ),
                      ),
                      const Expanded(
                        child: Divider(color: AppColors.fieldBorder),
                      ),
                    ],
                  ),
                  SizedBox(height: dense ? 6 : (compact ? 10 : 18)),
                  OutlinedButton(
                    key: const Key('registerButton'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: Size.fromHeight(dense ? 40 : (compact ? 46 : 54)),
                      side: const BorderSide(
                        color: AppColors.primary,
                        width: 1.4,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const RegisterPage()),
                    ),
                    child: Text(
                      '立即注册',
                      style: TextStyle(
                        fontSize: compact ? 16 : 18,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  SizedBox(height: dense ? 4 : (compact ? 8 : 14)),
                  Center(
                    child: TextButton(
                      key: const Key('deleteAccountLink'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: _cancelAccount,
                      child: const Text(
                        '注销账号',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: dense ? 8 : (compact ? 14 : 24)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
