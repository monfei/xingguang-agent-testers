import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/widgets/keyboard_dismiss.dart';

void main() {
  testWidgets('tapping blank area unfocuses text field', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: KeyboardDismissOnTap(
          child: Scaffold(
            body: Column(
              children: [
                TextField(key: const Key('field'), controller: controller),
                const SizedBox(height: 200),
                ElevatedButton(
                  key: const Key('btn'),
                  onPressed: () => taps++,
                  child: const Text('按钮'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('field')));
    await tester.pump();
    final editable = tester.widget<EditableText>(find.byType(EditableText));
    expect(editable.focusNode.hasFocus, isTrue);

    // 点击空白区域收起键盘（不要求输入法自带收起键）。
    await tester.tapAt(const Offset(20, 300));
    await tester.pump();
    expect(editable.focusNode.hasFocus, isFalse);

    // 按钮等自身可点击控件仍正常响应。
    await tester.tap(find.byKey(const Key('btn')));
    await tester.pump();
    expect(taps, 1);
  });
}
