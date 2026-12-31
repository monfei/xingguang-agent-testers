import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/room_state.dart';
import 'package:xingguangzhilian/widgets/room/exhibit_overlay.dart';

import '../helpers/test_harness.dart';

void main() {
  testWidgets(
    'basic exhibit overlay uses transparent webp animation instead of black video box',
    (tester) async {
      configurePhoneView(tester);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ExhibitOverlay(
              display: DisplayState(basicExhibit: true),
            ),
          ),
        ),
      );
      final finder = find.byKey(const Key('basicExhibitOverlay'));
      expect(finder, findsOneWidget);
      final image = tester.widget<Image>(finder);
      expect(
        (image.image as AssetImage).assetName,
        'assets/videos/basic_exhibit_transparent.webp',
      );
      expect(image.fit, BoxFit.contain);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
    },
  );
}
