import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'capture_log_service.dart';

@JS('xgLiveVideo.preferNativeHls')
external bool _jsPreferNativeHls();

@JS('xgLiveVideo.play')
external JSPromise<JSAny?> _jsPlay(
  JSString id,
  JSString url,
  JSBoolean muted,
  JSBoolean paused,
  JSBoolean pairTrim,
);

@JS('xgLiveVideo.setPaused')
external void _jsSetPaused(JSString id, JSBoolean paused);

@JS('xgLiveVideo.dispose')
external void _jsDispose(JSString id);

bool preferNativeHlsOnWeb() {
  try {
    return _jsPreferNativeHls();
  } catch (_) {
    return false;
  }
}

bool isWebLiveStreamUrl(String url) {
  final path = url.split('?').first.split('#').first.toLowerCase();
  return path.endsWith('.m3u8') || path.endsWith('.flv');
}

Widget buildWebLiveVideo({
  required String url,
  required bool muted,
  required bool paused,
  required bool pairTrim,
}) {
  return _WebLiveVideoView(
    key: ValueKey('$url|$muted|$pairTrim'),
    url: url,
    muted: muted,
    paused: paused,
    pairTrim: pairTrim,
  );
}

int _viewSeq = 0;

class _WebLiveVideoView extends StatefulWidget {
  const _WebLiveVideoView({
    super.key,
    required this.url,
    required this.muted,
    required this.paused,
    required this.pairTrim,
  });

  final String url;
  final bool muted;
  final bool paused;
  final bool pairTrim;

  @override
  State<_WebLiveVideoView> createState() => _WebLiveVideoViewState();
}

class _WebLiveVideoViewState extends State<_WebLiveVideoView> {
  late final String _viewType;
  late final JSFunction _messageListener;

  @override
  void initState() {
    super.initState();
    _viewType =
        'xg-live-video-${DateTime.now().microsecondsSinceEpoch}-${_viewSeq++}';
    _messageListener = ((web.Event event) {
      try {
        final messageEvent = event as web.MessageEvent;
        if (messageEvent.origin != web.window.location.origin) return;
        final raw = messageEvent.data.dartify();
        if (raw is! Map) return;
        if (raw['source'] != 'xg-live-video' || raw['id'] != _viewType) return;
        final stage = raw['stage']?.toString() ?? '';
        if (stage.isEmpty) return;
        final detail = <String, dynamic>{};
        final rawDetail = raw['detail'];
        if (rawDetail is Map) {
          for (final entry in rawDetail.entries) {
            detail['${entry.key}'] = entry.value;
          }
        }
        final url = detail['url'];
        if (url is String) detail['url'] = CaptureLogService.safeUrl(url);
        detail['webPlayerId'] = _viewType;
        unawaited(CaptureLogService.instance.log(
          stage,
          raw['message']?.toString() ?? '',
          level: raw['level']?.toString() ?? 'error',
          detail: detail,
        ));
      } catch (_) {
        // Diagnostics listener must never affect playback.
      }
    }).toJS;
    web.window.addEventListener('message', _messageListener);
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final element = web.document.createElement('div') as web.HTMLDivElement;
      element.id = _viewType;
      element.style
        ..position = 'absolute'
        ..left = '0'
        ..top = '0'
        ..width = '100%'
        ..height = '100%'
        ..overflow = 'hidden'
        ..pointerEvents = 'none'
        ..backgroundColor = 'transparent';
      return element;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (!mounted) return;
    try {
      await _jsPlay(
        _viewType.toJS,
        widget.url.toJS,
        widget.muted.toJS,
        widget.paused.toJS,
        widget.pairTrim.toJS,
      ).toDart;
    } catch (_) {
      // The web player shows its own error state.
    }
  }

  @override
  void didUpdateWidget(covariant _WebLiveVideoView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paused != widget.paused) {
      try {
        _jsSetPaused(_viewType.toJS, widget.paused.toJS);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    try {
      web.window.removeEventListener('message', _messageListener);
    } catch (_) {}
    try {
      _jsDispose(_viewType.toJS);
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: HtmlElementView(viewType: _viewType),
    );
  }
}
