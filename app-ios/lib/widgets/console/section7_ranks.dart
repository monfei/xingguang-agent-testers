import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show FilteringTextInputFormatter, LengthLimitingTextInputFormatter;

import '../../core/theme.dart';
import '../../data/asset_presets.dart';
import '../../models/enums.dart';
import '../../models/room_state.dart';
import '../../state/room_controller.dart';
import '../room/audience_sheet.dart';
import '../room/avatar_view.dart';
import 'console_widgets.dart';

class Section7Ranks extends StatefulWidget {
  const Section7Ranks({super.key, required this.controller});

  final RoomController controller;

  @override
  State<Section7Ranks> createState() => _Section7RanksState();
}

class _Section7RanksState extends State<Section7Ranks> {
  late final TextEditingController _rank2;
  late final TextEditingController _rank3;
  final Map<AudiencePanelType, TextEditingController> _overrideControllers = {};

  @override
  void initState() {
    super.initState();
    final ranks = widget.controller.state.ranks;
    _rank2 = TextEditingController(text: ranks.rank2Nickname);
    _rank3 = TextEditingController(text: ranks.rank3Nickname);
  }

  @override
  void dispose() {
    _rank2.dispose();
    _rank3.dispose();
    for (final c in _overrideControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _updateEntry(int index, RankEntry Function(RankEntry) transform) {
    widget.controller.update((s) {
      final entries = List<RankEntry>.from(s.ranks.entries);
      entries[index] = transform(entries[index]);
      return s.copyWith(ranks: s.ranks.copyWith(entries: entries));
    });
  }

  /// 1.1.55：贡献榜每一行的「徽章」弹窗，可设置该榜位的
  /// 等级（0-75）、粉丝团（0-20）、会员、管理 4 个徽章。
  Future<void> _editBadges(int index, String title) async {
    final entry = widget.controller.state.ranks.entries[index];
    final result = await showDialog<RankBadgeResult>(
      context: context,
      builder: (_) => _RankBadgeDialog(title: title, entry: entry),
    );
    if (result == null) return;
    _updateEntry(
      index,
      (e) => e.copyWith(
        level: result.level,
        fanLevel: result.fanLevel,
        isMember: result.isMember,
        isAdmin: result.isAdmin,
      ),
    );
  }

  /// 1.1.55：贡献榜点击头像弹出「选择头像框」弹窗（18 个头像框）。
  /// 头像照片本身不在这里换：榜一跟随 5.我的信息头像，榜二/榜三跟随 4.观众席头像。
  Future<void> _pickFrame(int index) async {
    final state = widget.controller.state;
    final selected =
        state.ranks.entries[index].frameAsset ?? kAvatarFrameNone;
    final picked = await showDialog<String>(
      context: context,
      builder: (_) => _AvatarFramePickerDialog(
        selected: selected,
        avatarPath: index == 0
            ? state.me.avatarPath
            : state.viewers.avatarPaths[index],
        fallbackAvatar: defaultRankAvatars[index],
      ),
    );
    if (picked == null) return;
    _updateEntry(
      index,
      (e) => e.copyWith(frameAsset: picked.isEmpty ? null : picked),
    );
  }

  Widget _rankAvatar(RoomState state, int index) {
    final entry = state.ranks.entries[index];
    final String? photo = index == 0
        ? ((state.me.avatarPath != null && state.me.avatarPath!.isNotEmpty)
            ? state.me.avatarPath
            : state.viewers.avatarPaths[0])
        : state.viewers.avatarPaths[index];
    final frame = entry.frameAsset ?? kAvatarFrameNone;
    return GestureDetector(
      key: Key('rankAvatar_$index'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _pickFrame(index),
      child: SizedBox(
        key: index == 0 ? const Key('consoleRank1Avatar') : null,
        width: 38,
        height: 38,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipOval(
              child: AvatarView(
                path: photo,
                fallbackAsset: defaultRankAvatars[index],
                size: 38,
              ),
            ),
            if (frame.isNotEmpty)
              IgnorePointer(
                child: Image.asset(
                  frame,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _editVotes(int index, String title) async {
    final entries = widget.controller.state.ranks.entries;
    final value = await showDialog<int>(
      context: context,
      builder: (_) => _VotesDialog(
        title: '$title票数',
        initial: entries[index].votes,
        validate: (v) => validateRankVotes(entries, index, v),
      ),
    );
    if (value == null) return;
    _updateEntry(index, (e) => e.copyWith(votes: value));
  }

  Widget _rankRow({
    required int index,
    required String prefix,
    required String nickname,
    required Color color,
    Widget? editableNickname,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.cardInner,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF24306A)),
      ),
      child: Row(
        children: [
          _rankAvatar(widget.controller.state, index),
          const SizedBox(width: 8),
          if (editableNickname == null) ...[
            Text('$prefix：',
                style: TextStyle(
                    color: color, fontSize: 13, fontWeight: FontWeight.w700)),
            Expanded(
              child: Text(nickname,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 13)),
            ),
          ] else ...[
            Text('$prefix：',
                style: TextStyle(
                    color: color, fontSize: 12, fontWeight: FontWeight.w700)),
            Expanded(child: editableNickname),
          ],
          const SizedBox(width: 6),
          _SquareIconButton(
            icon: Icons.shield_outlined,
            onTap: () => _editBadges(index, prefix),
          ),
          const SizedBox(width: 6),
          _SquareIconButton(
            label: '票',
            onTap: () => _editVotes(index, '$prefix${index + 1}'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final state = widget.controller.state;
        return ConsoleCard(
          title: '7. 贡献榜',
          borderColor: const Color(0xFF3EC5E8),
          children: [
            _rankRow(
              index: 0,
              prefix: '榜一',
              nickname: state.me.nickname,
              color: const Color(0xFFFF5A6E),
            ),
            _rankRow(
              index: 1,
              prefix: '榜二',
              nickname: state.ranks.rank2Nickname,
              color: const Color(0xFFFFA24D),
              editableNickname: ConsoleInput(
                key: const Key('rank2Field'),
                controller: _rank2,
                onChanged: (v) => widget.controller.update((s) => s.copyWith(
                    ranks: s.ranks.copyWith(rank2Nickname: v))),
              ),
            ),
            _rankRow(
              index: 2,
              prefix: '榜三',
              nickname: state.ranks.rank3Nickname,
              color: const Color(0xFFFFD24D),
              editableNickname: ConsoleInput(
                key: const Key('rank3Field'),
                controller: _rank3,
                onChanged: (v) => widget.controller.update((s) => s.copyWith(
                    ranks: s.ranks.copyWith(rank3Nickname: v))),
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              children: [
                for (final type in AudiencePanelType.values)
                  ConsoleChip(
                    label: audienceTabName(type),
                    selected: state.ranks.panelType == type,
                    onTap: () => widget.controller.update((s) => s.copyWith(
                        ranks: s.ranks.copyWith(panelType: type))),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            for (final type in AudiencePanelType.values)
              _tabOverrideRow(type),
          ],
        );
      },
    );
  }
  Widget _tabOverrideRow(AudiencePanelType type) {
    final overrides = widget.controller.state.ranks.tabOverrides;
    final override = overrides[type.index];
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          SizedBox(
            width: 58,
            child: Text(
              audienceTabName(type),
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
          Transform.scale(
            scale: 0.82,
            child: Switch(
              key: Key('tabOverrideSwitch_${type.name}'),
              value: override.enabled,
              activeThumbColor: const Color(0xFF3D8BFF),
              onChanged: (v) {
                final next = List<AudienceTabOverride>.from(overrides);
                next[type.index] = override.copyWith(enabled: v);
                widget.controller.update(
                  (s) => s.copyWith(ranks: s.ranks.copyWith(tabOverrides: next)),
                );
              },
            ),
          ),
          const Text(
            '开启手动数值',
            style: TextStyle(color: Colors.white60, fontSize: 11),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 30,
              child: TextField(
                key: Key('tabOverrideField_${type.name}'),
                enabled: override.enabled,
                keyboardType: TextInputType.number,
                controller: _overrideController(type, override.value),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(2),
                ],
                style: const TextStyle(color: Colors.white, fontSize: 12),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: '1-99',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 11),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  filled: true,
                  fillColor: const Color(0xFF10182E),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: const BorderSide(color: Color(0xFF2B4A7A)),
                  ),
                  disabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: const BorderSide(color: Color(0xFF243047)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: const BorderSide(color: Color(0xFF3D8BFF)),
                  ),
                ),
                onChanged: (v) {
                  final raw = int.tryParse(v.trim());
                  if (raw == null) return;
                  final clamped = raw.clamp(1, 99);
                  if (clamped != raw) {
                    // 在 onChanged 内规范化文本，避免在 build 中改 controller。
                    final text = '$clamped';
                    final ctrl = _overrideControllers[type];
                    if (ctrl != null) {
                      ctrl.value = TextEditingValue(
                        text: text,
                        selection: TextSelection.collapsed(
                          offset: text.length,
                        ),
                      );
                    }
                  }
                  final next = List<AudienceTabOverride>.from(overrides);
                  next[type.index] = override.copyWith(value: clamped);
                  widget.controller.update(
                    (s) =>
                        s.copyWith(ranks: s.ranks.copyWith(tabOverrides: next)),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  TextEditingController _overrideController(AudiencePanelType type, int value) {
    // 只在首次创建时设置初始文本；之后由 onChanged 维护，不在 build 中修改。
    return _overrideControllers.putIfAbsent(
      type,
      () => TextEditingController(text: '$value'),
    );
  }
}

/// 1.1.55「选择头像框」弹窗：5 列网格展示 18 个头像框，叠加在头像上预览。
class _AvatarFramePickerDialog extends StatelessWidget {
  const _AvatarFramePickerDialog({
    required this.selected,
    required this.avatarPath,
    required this.fallbackAvatar,
  });

  final String selected;
  final String? avatarPath;
  final String fallbackAvatar;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1E1D33),
      title: const Text(
        '选择头像框',
        style: TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: SizedBox(
        width: 300,
        height: 320,
        child: GridView.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 5,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
          ),
          // 第 0 格是「无」（不戴头像框），后面 18 格是头像框。
          itemCount: kAvatarFrameAssets.length + 1,
          itemBuilder: (_, index) {
            if (index == 0) {
              final isNoneSelected = selected.isEmpty;
              return GestureDetector(
                key: const Key('avatarFrameOption_none'),
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).pop(kAvatarFrameNone),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: isNoneSelected
                        ? const Color(0x3DED004A)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isNoneSelected
                          ? const Color(0xFFED004A)
                          : Colors.white12,
                      width: isNoneSelected ? 1.6 : 1,
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipOval(
                        child: AvatarView(
                          path: avatarPath,
                          fallbackAsset: fallbackAvatar,
                          size: 44,
                        ),
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          decoration: BoxDecoration(
                            color: const Color(0x99000000),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            '无',
                            style: TextStyle(color: Colors.white, fontSize: 10),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
            final asset = kAvatarFrameAssets[index - 1];
            final isSelected = asset == selected;
            return GestureDetector(
              key: Key('avatarFrameOption_${index - 1}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(asset),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0x3DED004A)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFFED004A)
                        : Colors.white12,
                    width: isSelected ? 1.6 : 1,
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipOval(
                      child: AvatarView(
                        path: avatarPath,
                        fallbackAsset: fallbackAvatar,
                        size: 44,
                      ),
                    ),
                    Image.asset(
                      asset,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image, color: Colors.white24),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
      ],
    );
  }
}

class _SquareIconButton extends StatelessWidget {
  const _SquareIconButton({this.icon, this.label, required this.onTap});

  final IconData? icon;
  final String? label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFF15325E),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF3D7BD8)),
        ),
        child: label != null
            ? Text(label!,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600))
            : Icon(icon, color: const Color(0xFF7FB6FF), size: 18),
      ),
    );
  }
}


/// 1.1.55 贡献榜票数校验：票数须为正整数，且榜一 > 榜二 > 榜三。
String? validateRankVotes(List<RankEntry> entries, int index, int? value) {
  if (value == null || value <= 0) return '票数须为正整数';
  if (index == 0 && entries.length > 1 && value <= entries[1].votes) {
    return '榜一票数须严格大于榜二';
  }
  if (index == 1) {
    if (entries.isNotEmpty && value >= entries[0].votes) {
      return '榜二票数须严格小于榜一';
    }
    if (entries.length > 2 && value <= entries[2].votes) {
      return '榜三票数须严格小于榜二（且小于榜一）';
    }
  }
  if (index == 2 && entries.length > 1 && value >= entries[1].votes) {
    return '榜三票数须严格小于榜二（且小于榜一）';
  }
  return null;
}

class RankBadgeResult {
  const RankBadgeResult({
    required this.level,
    required this.fanLevel,
    required this.isMember,
    required this.isAdmin,
  });

  final int level;
  final int fanLevel;
  final bool isMember;
  final bool isAdmin;
}

class _RankBadgeDialog extends StatefulWidget {
  const _RankBadgeDialog({required this.title, required this.entry});

  final String title;
  final RankEntry entry;

  @override
  State<_RankBadgeDialog> createState() => _RankBadgeDialogState();
}

class _RankBadgeDialogState extends State<_RankBadgeDialog> {
  late final TextEditingController _levelCtrl;
  late final TextEditingController _fanCtrl;
  late bool _isMember;
  late bool _isAdmin;
  String? _error;

  @override
  void initState() {
    super.initState();
    _levelCtrl = TextEditingController(text: '${widget.entry.level}');
    _fanCtrl = TextEditingController(text: '${widget.entry.fanLevel}');
    _isMember = widget.entry.isMember;
    _isAdmin = widget.entry.isAdmin;
  }

  @override
  void dispose() {
    _levelCtrl.dispose();
    _fanCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final level = int.tryParse(_levelCtrl.text.trim());
    final fan = int.tryParse(_fanCtrl.text.trim());
    if (level == null || level < 0 || level > 75) {
      setState(() => _error = '等级须为 0-75 的整数');
      return;
    }
    if (fan == null || fan < 0 || fan > 20) {
      setState(() => _error = '粉丝团须为 0-20 的整数');
      return;
    }
    Navigator.of(context).pop(
      RankBadgeResult(
        level: level,
        fanLevel: fan,
        isMember: _isMember,
        isAdmin: _isAdmin,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1E1E25),
      title: Text('${widget.title}徽章'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 56,
                child: Text('等级', style: TextStyle(fontSize: 13)),
              ),
              Expanded(
                child: TextField(
                  key: const Key('rankBadgeLevelField'),
                  controller: _levelCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(2),
                  ],
                  decoration: const InputDecoration(hintText: '0-75'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const SizedBox(
                width: 56,
                child: Text('粉丝团', style: TextStyle(fontSize: 13)),
              ),
              Expanded(
                child: TextField(
                  key: const Key('rankBadgeFanField'),
                  controller: _fanCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(2),
                  ],
                  decoration: const InputDecoration(hintText: '0-20'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Expanded(child: Text('会员徽章', style: TextStyle(fontSize: 13))),
              Switch(
                key: const Key('rankBadgeMemberSwitch'),
                value: _isMember,
                onChanged: (v) => setState(() => _isMember = v),
              ),
            ],
          ),
          Row(
            children: [
              const Expanded(child: Text('管理徽章', style: TextStyle(fontSize: 13))),
              Switch(
                key: const Key('rankBadgeAdminSwitch'),
                value: _isAdmin,
                onChanged: (v) => setState(() => _isAdmin = v),
              ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _error!,
                style: const TextStyle(color: Color(0xFFFF6B6B), fontSize: 12),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          key: const Key('rankBadgeSaveButton'),
          onPressed: _submit,
          child: const Text('确定'),
        ),
      ],
    );
  }
}

class _VotesDialog extends StatefulWidget {
  const _VotesDialog({
    required this.title,
    required this.initial,
    required this.validate,
  });

  final String title;
  final int initial;
  final String? Function(int? value) validate;

  @override
  State<_VotesDialog> createState() => _VotesDialogState();
}

class _VotesDialogState extends State<_VotesDialog> {
  late final TextEditingController _ctrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: '${widget.initial}');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final value = int.tryParse(_ctrl.text.trim());
    final error = widget.validate(value);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1E1E25),
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('rankVotesField'),
            controller: _ctrl,
            keyboardType: TextInputType.number,
            autofocus: true,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(9),
            ],
            decoration: const InputDecoration(hintText: '输入票数'),
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: const TextStyle(color: Color(0xFFFF6B6B), fontSize: 12),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          key: const Key('rankVotesSaveButton'),
          onPressed: _submit,
          child: const Text('确定'),
        ),
      ],
    );
  }
}
