import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/enums.dart';
import '../../services/icon_channel.dart';
import '../../state/room_controller.dart';
import 'console_widgets.dart';

class Section13AppIcon extends StatefulWidget {
  const Section13AppIcon({super.key, required this.controller});

  final RoomController controller;

  @override
  State<Section13AppIcon> createState() => _Section13AppIconState();
}

class _Section13AppIconState extends State<Section13AppIcon> {
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _syncCurrent();
  }

  Future<void> _syncCurrent() async {
    try {
      final current = await context.read<IconChannel>().getCurrentAppIcon();
      if (!mounted) return;
      if (current != widget.controller.state.iconVariant) {
        widget.controller.update((s) => s.copyWith(iconVariant: current));
      }
    } catch (_) {
      // Non-fatal: keep persisted state.
    }
  }

  Future<void> _switch(AppIconVariant variant) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await context.read<IconChannel>().setAppIcon(variant);
      widget.controller.update((s) => s.copyWith(iconVariant: variant));
      if (mounted) showConsoleSnack(context, '已切换图标，请返回桌面查看效果');
    } on IconChannelException catch (e) {
      if (mounted) showConsoleSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final current = widget.controller.state.iconVariant;
        final isDefault = current == AppIconVariant.defaultIcon;
        return ConsoleCard(
          title: '13.app图标更改',
          borderColor: const Color(0xFFF0569E),
          children: [
            Row(
              children: [
                Expanded(
                  child: ConsoleSelectButton(
                    key: const Key('defaultIconButton'),
                    label: isDefault ? '默认图标（当前）' : '默认图标',
                    selected: isDefault,
                    onTap: () => _switch(AppIconVariant.defaultIcon),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ConsoleSelectButton(
                    key: const Key('dylogoIconButton'),
                    label: isDefault ? '抖音图标' : '抖音图标（当前）',
                    selected: !isDefault,
                    inactiveColor: const Color(0xFF11162E),
                    onTap: () => _switch(AppIconVariant.dylogo),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              '切到抖音图标后，安卓桌面显示名会变成“抖音”',
              style: TextStyle(color: Color(0xFF9AA0C0), fontSize: 12),
            ),
          ],
        );
      },
    );
  }
}
