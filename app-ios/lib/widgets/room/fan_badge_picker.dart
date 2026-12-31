import 'package:flutter/material.dart';

/// 粉丝团徽章选择器：V1（会员）/V2（V年）样式 + 等级 0-20（0=不显示）。
/// 主播粉丝牌、我的信息粉丝团、主播信息弹窗共用同一套设置。
Future<({int level, int version})?> showFanBadgePicker(
  BuildContext context, {
  required int level,
  required int version,
}) {
  return showDialog<({int level, int version})>(
    context: context,
    builder: (dialogContext) => _FanBadgePickerDialog(
      level: level,
      version: version,
    ),
  );
}

class _FanBadgePickerDialog extends StatefulWidget {
  const _FanBadgePickerDialog({required this.level, required this.version});

  final int level;
  final int version;

  @override
  State<_FanBadgePickerDialog> createState() => _FanBadgePickerDialogState();
}

class _FanBadgePickerDialogState extends State<_FanBadgePickerDialog> {
  late int _version = widget.version.clamp(1, 2);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1E1E25),
      title: const Text('选择粉丝团徽章'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ChoiceChip(
                key: const Key('fanVersion1'),
                label: const Text('V1 版本'),
                selected: _version == 1,
                onSelected: (_) => setState(() => _version = 1),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                key: const Key('fanVersion2'),
                label: const Text('V2 版本'),
                selected: _version == 2,
                onSelected: (_) => setState(() => _version = 2),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: 280,
            height: 260,
            child: GridView.count(
              crossAxisCount: 5,
              children: [
                GestureDetector(
                  key: const Key('fanLevel0'),
                  onTap: () => Navigator.of(context).pop(
                    (level: 0, version: _version),
                  ),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x1AFFFFFF),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        '不显示',
                        style: TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ),
                  ),
                ),
                for (var i = 1; i <= 20; i++)
                  GestureDetector(
                    key: Key('fanLevel$i'),
                    onTap: () => Navigator.of(context).pop(
                      (level: i, version: _version),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Image.asset(
                          'assets/fan_lv/v$_version/$i.png',
                          height: 42,
                          errorBuilder: (_, _, _) => Image.asset(
                            'assets/fanlevel/$i.png',
                            height: 42,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                        Text(
                          '$i',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
