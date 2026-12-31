import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/validators.dart';
import '../state/session_controller.dart';
import '../widgets/auth_widgets.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _inviteCode = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    _confirm.dispose();
    _inviteCode.dispose();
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
    final phone = _phone.text.trim();
    final password = _password.text;
    final error = validatePhone(phone) ??
        validatePassword(password) ??
        (_confirm.text != password ? '两次输入的密码不一致' : null) ??
        (_inviteCode.text.trim().isEmpty ? '请填写邀请码' : null);
    if (error != null) {
      _snack(error);
      return;
    }
    setState(() => _submitting = true);
    try {
      await context
          .read<SessionController>()
          .register(phone, password, inviteCode: _inviteCode.text);
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } catch (_) {
      if (mounted) _snack('注册失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // 大字体 / 矮屏时收紧间距，避免「注册并登录」按钮被底边截断。
    final dense = MediaQuery.textScalerOf(context).scale(1.0) > 1.15 ||
        MediaQuery.sizeOf(context).height < 720;
    final gap = dense ? 8.0 : 14.0;
    return AuthFormScaffold(
      title: '注册',
      children: [
        const SizedBox(height: 10),
        const AuthFieldLabel('手机号'),
        Semantics(
          label: '手机号',
          child: TextField(
            key: const Key('registerPhoneField'),
            controller: _phone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            maxLength: 11,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              counterText: '',
              hintText: '请输入11位手机号',
            ),
          ),
        ),
        SizedBox(height: gap),
        const AuthFieldLabel('密码'),
        Semantics(
          label: '密码',
          child: TextField(
            key: const Key('registerPasswordField'),
            controller: _password,
            keyboardType: TextInputType.visiblePassword,
            obscureText: _obscure,
            maxLength: 64,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              counterText: '',
              hintText: '请输入密码（6-64位）',
              suffixIcon: IconButton(
                tooltip: _obscure ? '显示密码' : '隐藏密码',
                icon: Icon(
                  _obscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: const Color(0xFF9A9AB5),
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
        ),
        SizedBox(height: gap),
        const AuthFieldLabel('确认密码'),
        Semantics(
          label: '确认密码',
          child: TextField(
            key: const Key('registerConfirmField'),
            controller: _confirm,
            keyboardType: TextInputType.visiblePassword,
            obscureText: _obscure,
            maxLength: 64,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              counterText: '',
              hintText: '请再次输入密码',
            ),
          ),
        ),
        SizedBox(height: gap),
        const AuthFieldLabel('邀请码（必填）'),
        Semantics(
          label: '邀请码',
          child: TextField(
            key: const Key('inviteCodeField'),
            controller: _inviteCode,
            textCapitalization: TextCapitalization.characters,
            maxLength: 20,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submitting ? null : _submit(),
            decoration: const InputDecoration(
              counterText: '',
              hintText: '请输入邀请码',
            ),
          ),
        ),
        SizedBox(height: dense ? 14 : 28),
        GradientActionButton(
          key: const Key('registerSubmitButton'),
          label: '注册并登录',
          loading: _submitting,
          height: dense ? 48 : 54,
          onTap: _submitting ? null : _submit,
        ),
        const SizedBox(height: 12),
        const AgreementNotice(prefix: '注册即表示同意'),
      ],
    );
  }
}
