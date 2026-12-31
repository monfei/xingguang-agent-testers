import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/enums.dart';
import '../../state/room_controller.dart';
import '../../state/session_controller.dart';
import 'console_widgets.dart';

class Section11Display extends StatelessWidget {
  const Section11Display({super.key, required this.controller});

  final RoomController controller;

  Future<void> _editPkDuration(BuildContext context) async {
    final current = controller.state.display.pkDurationMinutes;
    final input = TextEditingController(text: '$current');
    final minutes = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('PK时长'),
        content: TextField(
          key: const Key('pkDurationField'),
          controller: input,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(hintText: '分钟（1-60）'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(int.tryParse(input.text.trim())),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    input.dispose();
    if (minutes == null || !context.mounted) return;
    if (minutes < 1 || minutes > 60) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('请输入 1-60 分钟')));
      return;
    }
    controller.setPkDuration(minutes);
  }

  Future<void> _toggleCart(BuildContext context, bool next) async {
    if (next) {
      final isSvip = context.read<SessionController>().isSvipActive;
      if (!isSvip) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: const Color(0xFF1E1D33),
            title: const Text('开通条件'),
            content: const Text('月卡及以上会员可开启。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('知道了'),
              ),
            ],
          ),
        );
        return;
      }
    }
    controller.setCart(next);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(next ? '已开启小黄车' : '已关闭小黄车'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _toggleCleanScreen(BuildContext context, bool next) async {
    controller.setCleanScreen(next);
    if (!next || !context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('清屏提示'),
        content: const Text(
          '清屏以后所有内容消失，不要慌，戳屏幕右下角就可以了，此功能主要用于直播间带弹幕信息的录屏。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final state = controller.state;
        final d = state.display;
        return ConsoleCard(
          title: '11. 显示控制',
          borderColor: AppColors.cyanBorder,
          children: [
            Wrap(
              children: [
                ConsoleChip(
                  label: '基础展馆',
                  selected: d.basicExhibit,
                  onTap: () => controller.setExhibit(basic: !d.basicExhibit),
                ),
                ConsoleChip(
                  label: '经典展馆',
                  selected: d.classicExhibit,
                  onTap: () => controller.setExhibit(classic: !d.classicExhibit),
                ),
                ConsoleChip(
                  label: '甄选展馆',
                  selected: d.selectedExhibit,
                  onTap: () =>
                      controller.setExhibit(selected: !d.selectedExhibit),
                ),
                ConsoleChip(
                  label: '清屏',
                  selected: d.cleanScreen,
                  onTap: () => _toggleCleanScreen(context, !d.cleanScreen),
                ),
                ConsoleChip(
                  label: '福袋',
                  selected: d.luckyBag,
                  onTap: () => controller.update((s) =>
                      s.copyWith(display: s.display.copyWith(luckyBag: !d.luckyBag))),
                ),
                ConsoleChip(
                  label: '自动送礼',
                  selected: d.autoGift,
                  onTap: () => controller.setAutoGift(!d.autoGift),
                ),
                ConsoleChip(
                  label: '小黄车',
                  selected: d.cart,
                  onTap: () => _toggleCart(context, !d.cart),
                ),
                ConsoleChip(
                  label: '提醒',
                  selected: d.reminder,
                  onTap: () => controller.update((s) => s.copyWith(
                      display: s.display.copyWith(reminder: !d.reminder))),
                ),
                ConsoleChip(
                  label: '匿名',
                  selected: d.anonymous,
                  onTap: () => controller.update((s) => s.copyWith(
                      display: s.display.copyWith(anonymous: !d.anonymous))),
                ),
                // 原版「我」：显示/隐藏「说点什么」左侧自己的头像（默认关闭）。
                ConsoleChip(
                  label: '我',
                  selected: state.showInputAvatar,
                  onTap: () => controller.update(
                      (s) => s.copyWith(showInputAvatar: !s.showInputAvatar)),
                ),
                ConsoleChip(
                  label: '进场提示',
                  selected: d.enterNotice,
                  onTap: () => controller.setEnterNotice(!d.enterNotice),
                ),
                ConsoleChip(
                  label: '头像隐藏',
                  selected: d.hideAvatar,
                  onTap: () => controller.setHideAvatar(!d.hideAvatar),
                ),
                // 只保留一个 AI 开关：AI 开=底部显示AI图标（笑脸关）；
                // AI 关=恢复默认笑脸（底部显示笑脸图标）。
                ConsoleChip(
                  label: 'AI',
                  selected: d.aiEntryMode == AiEntryMode.ai,
                  onTap: () => controller.update((s) => s.copyWith(
                      display: s.display.copyWith(
                        aiEntryMode: d.aiEntryMode == AiEntryMode.ai
                            ? AiEntryMode.smiley
                            : AiEntryMode.ai,
                      ))),
                ),
                ConsoleChip(
                  label: 'PK时长 ${d.pkDurationMinutes}分钟',
                  selected: false,
                  onTap: () => _editPkDuration(context),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                color: AppColors.cardInner,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF24306A)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Text('弹幕速度',
                          style:
                              TextStyle(color: Color(0xFF9AA0C0), fontSize: 13)),
                      const Spacer(),
                      Text('0x', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 7),
                            activeTrackColor: AppColors.accentBlue,
                            inactiveTrackColor: const Color(0xFF2A3768),
                            thumbColor: AppColors.accentBlue,
                          ),
                          child: Slider(
                            key: const Key('danmakuSpeedSlider'),
                            value: d.danmakuSpeed,
                            min: 0,
                            max: 4,
                            divisions: 40,
                            onChanged: controller.setDanmakuSpeed,
                          ),
                        ),
                      ),
                      const Text('4.0x',
                          style: TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '当前: ${d.danmakuSpeed.toStringAsFixed(1)}x',
                          key: const Key('danmakuSpeedLabel'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Color(0xFF4DA3FF), fontSize: 13),
                        ),
                      ),
                      Flexible(
                        child: Text(
                          d.danmakuSpeed <= 0
                              ? '间隔: 不滚动'
                              : '间隔: 2000-5000ms',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                              color: Color(0xFF9AA0C0), fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
