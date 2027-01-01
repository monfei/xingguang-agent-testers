import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';

class AuthFieldLabel extends StatelessWidget {
  const AuthFieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 2),
      child: Text(
        text,
        style: const TextStyle(
            fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white),
      ),
    );
  }
}

class GradientActionButton extends StatelessWidget {
  const GradientActionButton({
    super.key,
    required this.label,
    required this.onTap,
    this.loading = false,
    this.height = 54,
  });

  final String label;
  final VoidCallback? onTap;
  final bool loading;
  final double height;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            colors: [Color(0xFF6D4BF6), Color(0xFF8B5CF6)],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.45),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: loading
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                    strokeWidth: 2.4, color: Colors.white),
              )
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// 表单滚动容器：键盘弹出时自动滚到底部，保证「登录/注册并登录」按钮
/// 露在键盘上方；拖动时收起键盘。
class KeyboardRevealScrollView extends StatefulWidget {
  const KeyboardRevealScrollView({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  State<KeyboardRevealScrollView> createState() =>
      _KeyboardRevealScrollViewState();
}

class _KeyboardRevealScrollViewState extends State<KeyboardRevealScrollView>
    with WidgetsBindingObserver {
  final ScrollController _controller = ScrollController();
  double _lastInset = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    final inset = view?.viewInsets.bottom ?? 0;
    if (inset > 0 && _lastInset == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealAfterKeyboard());
    }
    _lastInset = inset;
  }

  /// 键盘弹起后：有输入框聚焦时只把聚焦的输入框滚到键盘上方可见（不再一律滚到底，
  /// 否则正在输入的手机号/密码框会被顶出屏幕）；没有聚焦输入框时才滚到底部露出主按钮。
  Future<void> _revealAfterKeyboard() async {
    for (final delay in const [120, 380]) {
      await Future<void>.delayed(Duration(milliseconds: delay));
      if (!mounted || !_controller.hasClients) return;
      final focusCtx = FocusManager.instance.primaryFocus?.context;
      if (focusCtx != null && focusCtx.mounted) {
        await Scrollable.ensureVisible(
          focusCtx,
          alignment: 0.12,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
        continue;
      }
      final target = _controller.position.maxScrollExtent;
      if (target <= 0) continue;
      if ((_controller.position.pixels - target).abs() < 1) continue;
      await _controller.animateTo(
        target,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: _controller,
      padding: widget.padding,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: widget.child,
    );
  }
}

/// 「登录/注册即表示同意用户协议和隐私政策」：两个协议可点击查看，
/// 内容取自内置 assets/agreement.txt（隐私政策取其中「五、数据安全与隐私」章节）。
class AgreementNotice extends StatefulWidget {
  const AgreementNotice({super.key, this.prefix = '登录即表示同意'});

  final String prefix;

  @override
  State<AgreementNotice> createState() => _AgreementNoticeState();
}

class _AgreementNoticeState extends State<AgreementNotice> {
  late final TapGestureRecognizer _agreementTap =
      TapGestureRecognizer()..onTap = () => _openDoc(privacy: false);
  late final TapGestureRecognizer _privacyTap =
      TapGestureRecognizer()..onTap = () => _openDoc(privacy: true);

  @override
  void dispose() {
    _agreementTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  Future<void> _openDoc({required bool privacy}) async {
    String text;
    try {
      final raw = await rootBundle.loadString('assets/agreement.txt');
      text = privacy ? _privacySection(raw) : raw;
    } catch (_) {
      text = '文档加载失败，请稍后重试';
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: Text(privacy ? '隐私政策' : '用户协议'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(
              text,
              style: const TextStyle(
                fontSize: 13,
                height: 1.6,
                color: Color(0xFFE3E5F2),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  static String _privacySection(String raw) {
    final start = raw.indexOf('五、数据安全与隐私');
    if (start < 0) return raw;
    var end = raw.indexOf('六、', start);
    if (end < 0) end = raw.length;
    return raw.substring(start, end).trim();
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 780;
    final base = TextStyle(
      color: AppColors.textSecondary,
      fontSize: compact ? 12 : 13,
    );
    final link = base.copyWith(
      color: AppColors.primary,
      fontWeight: FontWeight.w600,
    );
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          TextSpan(text: widget.prefix),
          TextSpan(text: '用户协议', style: link, recognizer: _agreementTap),
          const TextSpan(text: '和'),
          TextSpan(text: '隐私政策', style: link, recognizer: _privacyTap),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}

class AuthFormScaffold extends StatelessWidget {
  const AuthFormScaffold({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(title),
        centerTitle: true,
      ),
      body: Container(
        decoration: authBackgroundDecoration(),
        child: SafeArea(
          child: GestureDetector(
            onTap: () => FocusScope.of(context).unfocus(),
            child: KeyboardRevealScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
