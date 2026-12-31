import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/widgets/auth_widgets.dart';

void main() {
  testWidgets('AgreementNotice opens user agreement and privacy policy dialogs',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: AgreementNotice(),
          ),
        ),
      ),
    );

    // 点「用户协议」→ 弹出用户协议对话框，可关闭。
    await tester.tapOnText(find.textRange.ofSubstring('用户协议'));
    await tester.pumpAndSettle();
    expect(find.text('用户协议'), findsWidgets);
    expect(find.text('关闭'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

    // 点「隐私政策」→ 弹出隐私政策对话框，可关闭。
    await tester.tapOnText(find.textRange.ofSubstring('隐私政策'));
    await tester.pumpAndSettle();
    expect(find.text('隐私政策'), findsWidgets);
    expect(find.text('关闭'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.text('关闭'), findsNothing);
  });
}
