import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../state/room_controller.dart';

/// Original web emoji panel (214 faces from chat71 assets).
Future<void> showEmojiPanel(BuildContext context, RoomController controller) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF161822),
    builder: (_) => _EmojiPanel(controller: controller),
  );
}

class _EmojiPanel extends StatefulWidget {
  const _EmojiPanel({required this.controller});

  final RoomController controller;

  @override
  State<_EmojiPanel> createState() => _EmojiPanelState();
}

class _EmojiPanelState extends State<_EmojiPanel> {
  List<String>? _faces;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final raw = await rootBundle.loadString('assets/config/emoji_faces.json');
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        setState(() => _faces = decoded.map((e) => '$e').toList());
        return;
      }
      setState(() => _error = '表情加载失败');
    } catch (_) {
      setState(() => _error = '表情加载失败');
    }
  }

  void _pick(int index, String name) {
    widget.controller.sendMyDanmaku('[$name]');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final faces = _faces;
    return SafeArea(
      top: false,
      child: SizedBox(
        height: 330,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
              child: Row(
                children: [
                  const Text(
                    '表情',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    key: const Key('emojiCloseButton'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: Colors.white54),
                  ),
                ],
              ),
            ),
            Expanded(
              child: faces == null
                  ? Center(
                      child: _error != null
                          ? Text(
                              _error!,
                              style: const TextStyle(color: Colors.white54),
                            )
                          : const CircularProgressIndicator(strokeWidth: 2),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 8,
                            mainAxisSpacing: 4,
                            crossAxisSpacing: 4,
                            childAspectRatio: 0.78,
                          ),
                      itemCount: faces.length,
                      itemBuilder: (_, index) {
                        final name = faces[index];
                        return GestureDetector(
                          key: Key('emojiItem_$index'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _pick(index, name),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Image.asset(
                                'assets/chat71/$index.png',
                                width: 32,
                                height: 32,
                                errorBuilder: (_, _, _) => const SizedBox(
                                  width: 32,
                                  height: 32,
                                  child: Icon(
                                    Icons.emoji_emotions_outlined,
                                    color: Colors.white24,
                                    size: 22,
                                  ),
                                ),
                              ),
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white60,
                                  fontSize: 8,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
