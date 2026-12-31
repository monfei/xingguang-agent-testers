import 'package:flutter/widgets.dart';

/// 点击空白区域时收起键盘（部分输入法/数字键盘没有收起键，安卓/iOS 都需要）。
/// 输入框、按钮等自身可点击控件仍优先响应，不影响正常操作。
class KeyboardDismissOnTap extends StatelessWidget {
  const KeyboardDismissOnTap({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: child,
    );
  }
}
