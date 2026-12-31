import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:provider/provider.dart';

import '../../state/room_controller.dart';
import '../console/console_sheet.dart';
import 'gift_panel.dart';

/// 原版「说点什么」输入面板快速表情（对应 chat71 表情序号，取自原版顺序）。
const List<String> roomQuickEmojiNames = [
  '捂脸',
  '看',
  '比心',
  '打call',
  '流泪',
  '鼓掌',
  '爱心',
  '赞',
  '抱抱你',
  '玫瑰',
  '呲牙',
  '666',
];

/// 原版输入流程：点击底部「说点什么…」后，不直接在胶囊里编辑，
/// 而是弹出白色输入面板并贴合在输入法上方：
/// 上方是圆角输入框（灰底 #F3F3F3、黑字、粉色光标、提示「说点什么」），
/// 下方是快捷表情条 + 表情按钮 + 红色「发送」按钮（无内容时灰色禁用）。
/// 点表情按钮可在面板下方展开全部 214 个表情（chat71/0..213.png）。
Future<void> showRoomInputPanel(
  BuildContext context, {
  required ValueChanged<String> onSend,
  String? initialText,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: Colors.black26,
    builder: (_) => RoomInputPanel(onSend: onSend, initialText: initialText),
  );
}

class RoomInputPanel extends StatefulWidget {
  const RoomInputPanel({
    super.key,
    required this.onSend,
    this.initialText,
    this.embedded = false,
    this.onClose,
  });

  final ValueChanged<String> onSend;
  final String? initialText;

  /// 嵌入直播间页面底部（随键盘顶起，直播间画面同步缩放）而非模态弹窗。
  final bool embedded;

  /// 嵌入模式下关闭输入区的回调；不传则沿用弹窗关闭。
  final VoidCallback? onClose;

  @override
  State<RoomInputPanel> createState() => _RoomInputPanelState();
}

class _RoomInputPanelState extends State<RoomInputPanel> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _hasText = false;
  bool _showFaces = false;
  bool _showQuickEmojis = false;
  bool _clapPressed = false;
  List<String>? _faces;
  Map<String, int> _faceIndex = const {};

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText ?? '');
    _hasText = _controller.text.trim().isNotEmpty;
    _loadFaces();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadFaces() async {
    try {
      final raw = await rootBundle.loadString('assets/config/emoji_faces.json');
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final faces = decoded.map((e) => '$e').toList(growable: false);
      final index = <String, int>{
        for (var i = 0; i < faces.length; i++) faces[i]: i,
      };
      if (!mounted) return;
      setState(() {
        _faces = faces;
        _faceIndex = index;
      });
    } catch (_) {
      // Emoji quick bar is optional when config is unavailable.
    }
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    widget.onSend(text);
    if (widget.embedded) {
      widget.onClose?.call();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _toggleFaces() {
    if (_faces == null) return;
    setState(() => _showFaces = !_showFaces);
  }

  RoomController? _roomController() {
    try {
      return context.read<RoomController>();
    } catch (_) {
      return null;
    }
  }

  /// 对齐抖音：快捷表情/表情面板点一下直接作为弹幕发出（不是只塞进输入框）。
  void _sendEmoji(String name) {
    final controller = _roomController();
    if (controller == null) return;
    controller.sendMyDanmaku('[$name]');
  }

  /// 抖音工具条上的 👏：点一下直接发送鼓掌表情。
  Future<void> _sendClapEmoji() async {
    _sendEmoji('鼓掌');
    if (!mounted) return;
    setState(() => _clapPressed = true);
    await Future<void>.delayed(const Duration(milliseconds: 140));
    if (mounted) setState(() => _clapPressed = false);
  }

  /// 抖音活动入口 banner：打开礼物面板对应分类（null = 默认推荐）。
  void _openGiftCategory(String? categoryId) {
    FocusScope.of(context).unfocus();
    showGiftPanel(context, initialCategoryId: categoryId);
  }

  void _openConsole() {
    FocusScope.of(context).unfocus();
    final controller = _roomController();
    if (controller == null) return;
    showConsoleSheet(context, controller);
  }

  void _showVoiceHint() {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(const SnackBar(content: Text('语音弹幕暂未开放')));
  }

  Widget _toolIcon({
    required Key key,
    required String asset,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Image.asset(
        asset,
        width: 24,
        height: 24,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const SizedBox(width: 24, height: 24),
      ),
    );
  }

  Widget _quickEmoji(String name) {
    final index = _faceIndex[name];
    if (index == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: GestureDetector(
        key: Key('quickEmoji_$name'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _sendEmoji(name),
        child: Image.asset(
          'assets/chat71/$index.png',
          width: 36,
          height: 36,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const SizedBox(width: 36, height: 36),
        ),
      ),
    );
  }

  Widget _sendButton() {
    return GestureDetector(
      key: const Key('roomInputSendButton'),
      behavior: HitTestBehavior.opaque,
      onTap: _hasText ? _send : null,
      child: Container(
        width: 64,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _hasText ? null : const Color(0xFFE9E9EE),
          gradient: _hasText
              ? const LinearGradient(
                  colors: [Color(0xFFFF4E7A), Color(0xFFFE2C55)],
                )
              : null,
          borderRadius: BorderRadius.circular(17),
        ),
        child: Text(
          '发送',
          style: TextStyle(
            color: _hasText ? Colors.white : const Color(0xFFB4B4B6),
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final faces = _faces;
    final content = Material(
      color: Colors.white,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 第一排：输入框 + 发送按钮（对齐抖音：发送按钮在输入框右侧）。
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 38,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F3F3),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: TextField(
                        key: const Key('roomInputField'),
                        controller: _controller,
                        focusNode: _focusNode,
                        autofocus: true,
                        maxLength: 100,
                        maxLines: 1,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        onChanged: (value) {
                          final has = value.trim().isNotEmpty;
                          if (has != _hasText) setState(() => _hasText = has);
                        },
                        style: const TextStyle(
                          color: Color(0xFF222222),
                          fontSize: 16,
                          height: 1.2,
                        ),
                        cursorColor: const Color(0xFFFE2C55),
                        decoration: const InputDecoration(
                          isCollapsed: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          counterText: '',
                          hintText: '说点什么',
                          hintStyle: TextStyle(
                            color: Color(0xFFB4B4B6),
                            fontSize: 16,
                            height: 1.2,
                          ),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _sendButton(),
                ],
              ),
            ),
            // 第二排：对齐抖音输入面板下方工具条：
            // [嘉年华加油!] [拿下!] 👏 + 视频/特效、语音、表情、更多 4 个圆形按钮。
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
              child: SizedBox(
                height: 30,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      GestureDetector(
                        key: const Key('inputBannerCarnival'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _openGiftCategory('horse_year'),
                        child: Image.asset(
                          'assets/room/input_banner_carnival.png',
                          width: 73,
                          height: 26,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) =>
                              const SizedBox(width: 73, height: 26),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        key: const Key('inputBannerTakewin'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _openGiftCategory(null),
                        child: Image.asset(
                          'assets/room/input_banner_takewin.png',
                          width: 74,
                          height: 25,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) =>
                              const SizedBox(width: 74, height: 25),
                        ),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        key: const Key('inputClapButton'),
                        behavior: HitTestBehavior.opaque,
                        onTap: _sendClapEmoji,
                        child: AnimatedScale(
                          scale: _clapPressed ? 1.18 : 1.0,
                          duration: const Duration(milliseconds: 120),
                          child: Image.asset(
                            'assets/room/input_clap.png',
                            width: 27,
                            height: 28,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) =>
                                const SizedBox(width: 27, height: 28),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      _toolIcon(
                        key: const Key('inputPlaySparkleButton'),
                        asset: 'assets/room/input_play_sparkle.png',
                        onTap: _openConsole,
                      ),
                      const SizedBox(width: 8),
                      _toolIcon(
                        key: const Key('inputVoiceButton'),
                        asset: 'assets/room/input_voice_wave.png',
                        onTap: _showVoiceHint,
                      ),
                      const SizedBox(width: 8),
                      _toolIcon(
                        key: const Key('roomInputSmileyButton'),
                        asset: 'assets/room/input_face.png',
                        onTap: _toggleFaces,
                      ),
                      const SizedBox(width: 8),
                      _toolIcon(
                        key: const Key('roomInputMoreButton'),
                        asset: 'assets/room/input_plus.png',
                        onTap: () => setState(
                          () => _showQuickEmojis = !_showQuickEmojis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // 点 ⊕ 展开更多快捷表情：点一下直接发弹幕（不是插入输入框）。
            if (_showQuickEmojis)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 14, 6),
                child: SizedBox(
                  height: 42,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final name in roomQuickEmojiNames)
                          _quickEmoji(name),
                      ],
                    ),
                  ),
                ),
              ),
            if (_showFaces && faces != null)
              Container(
                height: 210,
                color: const Color(0xFFF6F6F8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                child: GridView.builder(
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 2,
                    crossAxisSpacing: 2,
                  ),
                  itemCount: faces.length,
                  itemBuilder: (_, index) => GestureDetector(
                    key: Key('roomInputFace_$index'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _sendEmoji(faces[index]),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Image.asset(
                        'assets/chat71/$index.png',
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (widget.embedded) return content;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: content,
    );
  }
}
