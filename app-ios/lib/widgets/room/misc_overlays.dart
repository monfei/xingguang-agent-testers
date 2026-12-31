import 'package:flutter/material.dart';

class LuckyBagOverlay extends StatelessWidget {
  const LuckyBagOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/console/lucky_bag.png',
          height: 64,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
        const Text(
          '福袋',
          style: TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
          ),
        ),
      ],
    );
  }
}

class CartOverlay extends StatelessWidget {
  const CartOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/console/car.png',
          height: 52,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
        const Text(
          '小黄车',
          style: TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
          ),
        ),
      ],
    );
  }
}
