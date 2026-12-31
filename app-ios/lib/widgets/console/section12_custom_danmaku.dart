import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../state/room_controller.dart';
import 'console_widgets.dart';

class Section12CustomDanmaku extends StatefulWidget {
  const Section12CustomDanmaku({super.key, required this.controller});

  final RoomController controller;

  @override
  State<Section12CustomDanmaku> createState() => _Section12CustomDanmakuState();
}

class _Section12CustomDanmakuState extends State<Section12CustomDanmaku> {
  late final TextEditingController _text;

  @override
  void initState() {
    super.initState();
    final custom = widget.controller.state.customDanmaku;
    _text = TextEditingController(
      text: custom == null
          ? ''
          : custom.map((e) => e.toLine()).join('\n'),
    );
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final error = widget.controller.saveCustomDanmaku(_text.text);
    if (error != null) {
      showConsoleSnack(context, '第 ${error.line} 行：${error.message}');
    } else {
      showConsoleSnack(context, '已启用自定义弹幕');
    }
  }

  void _restore() {
    widget.controller.restoreCustomDanmaku();
    showConsoleSnack(context, '已恢复默认弹幕');
  }

  @override
  Widget build(BuildContext context) {
    return ConsoleCard(
      title: '12. 自定义弹幕-高阶玩法',
      subtitle: '格式：等级@粉丝团@段位@管理@昵称@内容',
      borderColor: const Color(0xFFF0569E),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF101B3A),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF2A3768)),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('格式：等级@粉丝团@段位@管理@昵称@内容',
                  style: TextStyle(
                      color: Color(0xFF4DA3FF),
                      fontSize: 13,
                      fontWeight: FontWeight.w600)),
              SizedBox(height: 6),
              Text('· 等级: 0-75（0=不显示等级徽章）',
                  style: TextStyle(color: Color(0xFFC9CDE6), fontSize: 12, height: 1.6)),
              Text('· 粉丝团: 0-20（0=不显示粉丝团徽章）',
                  style: TextStyle(color: Color(0xFFC9CDE6), fontSize: 12, height: 1.6)),
              Text('· 段位: 1=显示璀璨段位徽章，0=不显示',
                  style: TextStyle(color: Color(0xFFC9CDE6), fontSize: 12, height: 1.6)),
              Text('· 管理: 1=显示管理徽章，0=不显示',
                  style: TextStyle(color: Color(0xFFC9CDE6), fontSize: 12, height: 1.6)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('customDanmakuField'),
          controller: _text,
          maxLines: 4,
          minLines: 4,
          style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.5),
          decoration: InputDecoration(
            hintText:
                '75@0@0@1@极光之恋@你好啊\n15@20@1@0@秋刀鱼@哈哈哈\n0@0@0@0@匿名用户@路过\n34@12@1@1@土豪大哥@这是很长的内容',
            hintMaxLines: 4,
            hintStyle: const TextStyle(color: Color(0xFF6A7098), fontSize: 13, height: 1.5),
            filled: true,
            fillColor: AppColors.cardInner,
            contentPadding: const EdgeInsets.all(12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFF2A3768)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFF2A3768)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide:
                  const BorderSide(color: AppColors.accentBlue, width: 1.4),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: ConsoleActionButton(
                key: const Key('saveCustomDanmakuButton'),
                label: '保存自定义弹幕',
                onTap: _save,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ConsoleActionButton(
                key: const Key('restoreCustomDanmakuButton'),
                label: '恢复',
                background: Colors.transparent,
                foreground: Colors.white,
                borderColor: const Color(0xFF3C4260),
                onTap: _restore,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
