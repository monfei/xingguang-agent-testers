import 'package:flutter/material.dart';

import '../../models/enums.dart';
import '../../state/room_controller.dart';
import 'console_widgets.dart';

class Section6GiftTray extends StatelessWidget {
  const Section6GiftTray({super.key, required this.controller});

  final RoomController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final current = controller.state.giftTray;
        Widget option(String label, GiftTrayStyle style) => Expanded(
              child: ConsoleSelectButton(
                label: label,
                selected: current == style,
                inactiveColor: const Color(0xFF26272F),
                onTap: () =>
                    controller.update((s) => s.copyWith(giftTray: style)),
              ),
            );
        return ConsoleCard(
          title: '6. 礼物托盘',
          borderColor: const Color(0xFFF0569E),
          children: [
            Row(children: [
              option('巅峰王者', GiftTrayStyle.apexKing),
              const SizedBox(width: 10),
              option('玫瑰公爵', GiftTrayStyle.roseDuke),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              option('都市游侠', GiftTrayStyle.urbanRanger),
              const SizedBox(width: 10),
              option('关闭', GiftTrayStyle.off),
            ]),
          ],
        );
      },
    );
  }
}
