import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/widgets/room/avatar_crop_page.dart';

Future<Uint8List> _makeTestPng(int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = const Color(0xFF3366FF),
  );
  canvas.drawCircle(
    Offset(width / 2, height / 2),
    width / 4,
    Paint()..color = const Color(0xFFFF3366),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  testWidgets('large avatar image is auto compressed to small square PNG', (
    tester,
  ) async {
    final png = await tester.runAsync(() => _makeTestPng(1200, 800));
    expect(png, isNotNull);
    final out = await tester.runAsync(() => compressAvatarBytes(png!));
    expect(out, isNotNull);
    expect(out!.length, lessThanOrEqualTo(kAvatarMaxBytes));
    expect(out.length, lessThan(png!.length));
    final decoded = await tester.runAsync(() => decodeAvatarImage(out));
    expect(decoded!.width, kAvatarOutputSize);
    expect(decoded.height, kAvatarOutputSize);
    decoded.dispose();
  });

  testWidgets('crop page shows circular crop viewport and buttons', (
    tester,
  ) async {
    final png = await tester.runAsync(() => _makeTestPng(600, 600));
    await tester.pumpWidget(MaterialApp(home: AvatarCropPage(bytes: png!)));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    expect(find.byKey(const Key('avatarCropPage')), findsOneWidget);
    expect(find.byKey(const Key('avatarCropViewport')), findsOneWidget);
    expect(find.text('裁剪'), findsOneWidget);
    expect(find.byKey(const Key('avatarCropCancelButton')), findsOneWidget);
    expect(find.byKey(const Key('avatarCropSaveButton')), findsOneWidget);
    expect(find.byType(ClipOval), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
