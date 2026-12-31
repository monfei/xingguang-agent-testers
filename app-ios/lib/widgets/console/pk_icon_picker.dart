import 'package:flutter/material.dart';

/// All original PK icon assets (`assets/pk75/r_X_s_Y.png`) in the same
/// order as the original 1.1.55 「选择PK图标」 dialog (tiers 1..5 × stages 1..5,
/// plus r_6_s_1).
const List<String> kPkIconNames = [
  'r_1_s_1', 'r_1_s_2', 'r_1_s_3', 'r_1_s_4', 'r_1_s_5', //
  'r_2_s_1', 'r_2_s_2', 'r_2_s_3', 'r_2_s_4', 'r_2_s_5', //
  'r_3_s_1', 'r_3_s_2', 'r_3_s_3', 'r_3_s_4', 'r_3_s_5', //
  'r_4_s_1', 'r_4_s_2', 'r_4_s_3', 'r_4_s_4', 'r_4_s_5', //
  'r_5_s_1', 'r_5_s_2', 'r_5_s_3', 'r_5_s_4', 'r_5_s_5', //
  'r_6_s_1', //
];

/// 1.1.55 「选择PK图标」弹窗结果：红方/蓝方各自选中的图标名。
class PkIconSelection {
  const PkIconSelection({required this.red, required this.blue});

  final String red;
  final String blue;
}

String _normalizePkIcon(String? name, String fallback) {
  if (name != null && kPkIconNames.contains(name)) return name;
  return fallback;
}

Future<PkIconSelection?> showPkIconPicker(
  BuildContext context, {
  String? redIcon,
  String? blueIcon,
}) {
  return showDialog<PkIconSelection>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _PkIconPickerDialog(
      initialRed: _normalizePkIcon(redIcon, 'r_6_s_1'),
      initialBlue: _normalizePkIcon(blueIcon, 'r_5_s_2'),
    ),
  );
}

const Color _kDialogBg = Color(0xFF121826);
const Color _kDialogText = Color(0xFFF8FAFC);
const Color _kTabUnselectedBg = Color(0xFF232835);
const Color _kTabUnselectedBorder = Color(0xFF3E424D);
const Color _kTabUnselectedText = Color(0xFFB8BEC9);
const Color _kCellBg = Color(0xFF202633);
const Color _kCellBorder = Color(0xFF363C47);
const Color _kSelectedCellBg = Color(0xFF15274F);
const Color _kSelectedCellBorder = Color(0xFF306FDB);
const Color _kConfirmBlue = Color(0xFF306FDB);
const Color _kRedSide = Color(0xFFEB5BA1);
const Color _kBlueSide = Color(0xFF47B2FF);

class _PkIconPickerDialog extends StatefulWidget {
  const _PkIconPickerDialog({
    required this.initialRed,
    required this.initialBlue,
  });

  final String initialRed;
  final String initialBlue;

  @override
  State<_PkIconPickerDialog> createState() => _PkIconPickerDialogState();
}

class _PkIconPickerDialogState extends State<_PkIconPickerDialog> {
  bool _redSide = true;
  late String _red = widget.initialRed;
  late String _blue = widget.initialBlue;

  String get _activeIcon => _redSide ? _red : _blue;

  void _selectIcon(String name) {
    setState(() {
      if (_redSide) {
        _red = name;
      } else {
        _blue = name;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final dialogWidth = (MediaQuery.sizeOf(context).width * 0.78).clamp(
      280.0,
      330.0,
    );
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      child: Container(
        width: dialogWidth,
        decoration: BoxDecoration(
          color: _kDialogBg,
          borderRadius: BorderRadius.circular(14),
        ),
        padding: const EdgeInsets.fromLTRB(10, 18, 10, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '选择PK图标',
              style: TextStyle(
                color: _kDialogText,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _SideTab(
                    key: const Key('pkIconSideRed'),
                    label: '红方',
                    selected: _redSide,
                    accent: _kRedSide,
                    selectedBg: const Color(0xFF452743),
                    onTap: () => setState(() => _redSide = true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SideTab(
                    key: const Key('pkIconSideBlue'),
                    label: '蓝方',
                    selected: !_redSide,
                    accent: _kBlueSide,
                    selectedBg: const Color(0xFF1D3A56),
                    onTap: () => setState(() => _redSide = false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: kPkIconNames.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 5,
                mainAxisSpacing: 9,
                crossAxisSpacing: 8,
                childAspectRatio: 1,
              ),
              itemBuilder: (_, index) {
                final name = kPkIconNames[index];
                final selected = name == _activeIcon;
                return GestureDetector(
                  key: Key('pkIconOption_$name'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _selectIcon(name),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: selected ? _kSelectedCellBg : _kCellBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected
                            ? _kSelectedCellBorder
                            : _kCellBorder,
                        width: selected ? 1.6 : 1,
                      ),
                    ),
                    child: Image.asset(
                      'assets/pk75/$name.png',
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.image_not_supported,
                        color: Colors.white24,
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: const Key('pkIconCancelButton'),
                  style: TextButton.styleFrom(
                    foregroundColor: _kTabUnselectedText,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text(
                    '取消',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 76,
                  height: 40,
                  child: TextButton(
                    key: const Key('pkIconConfirmButton'),
                    style: TextButton.styleFrom(
                      backgroundColor: _kConfirmBlue,
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.of(context).pop(
                      PkIconSelection(red: _red, blue: _blue),
                    ),
                    child: const Text(
                      '确认',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SideTab extends StatelessWidget {
  const _SideTab({
    super.key,
    required this.label,
    required this.selected,
    required this.accent,
    required this.selectedBg,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final Color selectedBg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? selectedBg : _kTabUnselectedBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? accent : _kTabUnselectedBorder,
            width: selected ? 1.1 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : _kTabUnselectedText,
            fontSize: 14,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
