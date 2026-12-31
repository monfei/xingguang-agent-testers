part of '../../pages/exhibition_page.dart';

class _HallSlot extends StatelessWidget {
  const _HallSlot({
    required this.gift,
    required this.lit,
    required this.have,
    required this.need,
    required this.lightAsset,
    required this.u,
    required this.keyPrefix,
    this.onTap,
  });

  static const List<double> _grayscale = [
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ];

  final GiftItem gift;
  final bool lit;
  final int have;
  final int need;
  final String lightAsset;
  final double u;
  final String keyPrefix;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final iconSize = 58 * u;
    Widget icon = GiftIcon(
      iconKey: gift.iconKey,
      width: iconSize,
      height: iconSize,
      fit: BoxFit.contain,
      fallbackIconSize: iconSize * 0.7,
    );
    if (!lit) {
      icon = Opacity(
        opacity: 0.65,
        child: ColorFiltered(
          colorFilter: const ColorFilter.matrix(_grayscale),
          child: icon,
        ),
      );
    }
    return Semantics(
      label: '${gift.name} $have/$need',
      button: true,
      child: GestureDetector(
        key: Key('${keyPrefix}_${gift.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            if (lit)
              Positioned.fill(
                child: TweenAnimationBuilder<double>(
                  key: Key('${keyPrefix}Light_${gift.name}'),
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 330),
                  builder: (_, opacity, child) =>
                      Opacity(opacity: opacity, child: child),
                  child: Image.asset(
                    lightAsset,
                    fit: BoxFit.fill,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            Positioned(top: 24 * u, child: icon),
            Positioned(
              bottom: 9 * u,
              child: Container(
                width: 34 * u,
                height: 17 * u,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  image: DecorationImage(
                    image: AssetImage('assets/hall/count.png'),
                    fit: BoxFit.fill,
                  ),
                ),
                child: Text(
                  '$have/$need',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11 * u,
                    height: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
