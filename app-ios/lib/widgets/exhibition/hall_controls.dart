part of '../../pages/exhibition_page.dart';

class _HallPillButton extends StatelessWidget {
  const _HallPillButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xCC161616),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: const Color(0x33FFFFFF)),
        ),
        child: Text(
          label,
          style: const TextStyle(color: Color(0xFFFFF2E1), fontSize: 12),
        ),
      ),
    );
  }
}

class _HallGoldButton extends StatelessWidget {
  const _HallGoldButton({super.key, required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.55 : 1,
        child: Container(
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFF9DEBF), Color(0xFFF6D6B0)],
            ),
          ),
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xFFB65D19),
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

class _JumpButton extends StatelessWidget {
  const _JumpButton({
    super.key,
    required this.u,
    required this.onTap,
    this.flipped = false,
  });

  final double u;
  final VoidCallback onTap;
  final bool flipped;

  @override
  Widget build(BuildContext context) {
    final arrow = Image.asset(
      'assets/hall/arrow.png',
      width: 36 * u,
      height: 36 * u,
      errorBuilder: (_, _, _) => Icon(
        flipped ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up,
        color: Colors.white70,
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 36 * u,
        height: 36 * u,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0x66000000),
        ),
        child: flipped ? RotatedBox(quarterTurns: 2, child: arrow) : arrow,
      ),
    );
  }
}
