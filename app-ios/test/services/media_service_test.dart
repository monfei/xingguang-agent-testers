import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/services/media_service.dart';

void main() {
  test('isVideoMediaPath distinguishes gallery video from image', () {
    expect(isVideoMediaPath('/data/media/media_1.mp4'), isTrue);
    expect(isVideoMediaPath('/data/media/media_1.MOV'), isTrue);
    expect(isVideoMediaPath('/data/media/media_1.webm'), isTrue);
    expect(isVideoMediaPath('/data/media/media_1.jpg'), isFalse);
    expect(isVideoMediaPath('/data/media/media_1.jpeg'), isFalse);
    expect(isVideoMediaPath('/data/media/media_1.png'), isFalse);
    expect(isVideoMediaPath('/data/media/media_1.webp'), isFalse);
  });

  test('readBytes reads local picked media on native platforms', () async {
    final dir = await Directory.systemTemp.createTemp('xg_media_test');
    try {
      final file = File('${dir.path}${Platform.pathSeparator}picked.bin');
      await file.writeAsBytes([1, 2, 3, 4]);
      final bytes = await MediaService().readBytes(file.path);
      expect(bytes, [1, 2, 3, 4]);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('isVideoPickedFile classifies web blob URLs by name or MIME type', () {
    expect(
      isVideoPickedFile(
        path: 'blob:https://newtokenapi.cc/abc',
        name: 'clip.MP4',
      ),
      isTrue,
    );
    expect(
      isVideoPickedFile(
        path: 'blob:https://newtokenapi.cc/abc',
        mimeType: 'video/webm',
      ),
      isTrue,
    );
    expect(
      isVideoPickedFile(
        path: 'blob:https://newtokenapi.cc/abc',
        name: 'photo.jpg',
        mimeType: 'image/jpeg',
      ),
      isFalse,
    );
    expect(
      isVideoPickedFile(path: '/data/media/media_1.webm', name: 'blob'),
      isTrue,
    );
  });
}
