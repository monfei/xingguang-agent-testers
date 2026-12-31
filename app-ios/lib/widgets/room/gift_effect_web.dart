import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../../services/capture_log_service.dart';

@JS('xgGiftFx.play')
external JSPromise<JSAny?> _jsPlay(JSString id, JSString url);

@JS('xgGiftFx.dispose')
external void _jsDispose(JSString id);

/// Builds a platform-view canvas backed by `web/xg-gift-fx.js`, which decodes
/// the packed alpha effect video with WebGL (same math as `shaders/gift.frag`).
Widget buildWebGiftEffect({
  required String url,
  required VoidCallback onFinished,
}) {
  return _WebGiftFxView(
    key: ValueKey(url),
    url: url,
    onFinished: onFinished,
  );
}

class _WebGiftFxView extends StatefulWidget {
  const _WebGiftFxView({
    super.key,
    required this.url,
    required this.onFinished,
  });

  final String url;
  final VoidCallback onFinished;

  @override
  State<_WebGiftFxView> createState() => _WebGiftFxViewState();
}

class _WebGiftFxViewState extends State<_WebGiftFxView> {
  // Registered once per effect state so parent rebuilds (combo/banner timers)
  // never replace the DOM host while the effect is playing.
  static const Duration _safetyTimeout = Duration(seconds: 25);
  static int _viewSeq = 0;

  late final String _viewType;
  late final JSFunction _messageListener;
  bool _started = false;
  bool _completed = false;
  Timer? _safetyTimer;

  @override
  void initState() {
    super.initState();
    _viewType =
        'xg-gift-fx-${DateTime.now().microsecondsSinceEpoch}-${_viewSeq++}';
    // 网页版礼物特效诊断日志（xg-gift-fx.js postMessage）→ CaptureLogService，
    // 用于排查 iOS Safari 上“特效视频播放了但画面不显示”的问题。
    _messageListener = ((web.Event event) {
      try {
        final messageEvent = event as web.MessageEvent;
        if (messageEvent.origin != web.window.location.origin) return;
        final raw = messageEvent.data.dartify();
        if (raw is! Map) return;
        if (raw['source'] != 'xg-gift-fx' || raw['id'] != _viewType) return;
        final stage = raw['stage']?.toString() ?? '';
        if (stage.isEmpty) return;
        final detail = <String, dynamic>{};
        final rawDetail = raw['detail'];
        if (rawDetail is Map) {
          for (final entry in rawDetail.entries) {
            detail['${entry.key}'] = entry.value;
          }
        }
        unawaited(CaptureLogService.instance.log(
          stage,
          raw['message']?.toString() ?? '',
          level: raw['level']?.toString() ?? 'info',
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
        ..pointerEvents = 'none'
        ..backgroundColor = 'transparent';
      return element;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (_started || !mounted) return;
    _started = true;
    _safetyTimer = Timer(_safetyTimeout, () {
      if (_completed) return;
      _completed = true;
      _disposeJs();
      if (mounted) widget.onFinished();
    });
    try {
      await _jsPlay(_viewType.toJS, widget.url.toJS).toDart;
    } catch (_) {
      // Playback failures still finish the effect queue.
    }
    if (_completed) return;
    _completed = true;
    _safetyTimer?.cancel();
    if (!mounted) return;
    widget.onFinished();
  }

  void _disposeJs() {
    try {
      _jsDispose(_viewType.toJS);
    } catch (_) {
      // JS cleanup is best-effort.
    }
  }

  @override
  void dispose() {
    _safetyTimer?.cancel();
    if (_started && !_completed) _disposeJs();
    try {
      web.window.removeEventListener('message', _messageListener);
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
