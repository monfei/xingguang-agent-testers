import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../services/avatar_upload_helper.dart';
import '../../services/level_config.dart';
import '../../services/profile_edit_helper.dart';
import '../../state/room_controller.dart';
import '../gift_icon.dart';
import '../room/avatar_view.dart';
import 'console_widgets.dart';

class Section5Me extends StatefulWidget {
  const Section5Me({super.key, required this.controller});

  final RoomController controller;

  @override
  State<Section5Me> createState() => _Section5MeState();
}

class _Section5MeState extends State<Section5Me> {
  late final TextEditingController _nickname;
  late final TextEditingController _levelCtrl;
  late final TextEditingController _fanCtrl;
  final FocusNode _levelFocus = FocusNode();
  final FocusNode _fanFocus = FocusNode();
  Timer? _nicknameSaveTimer;
  int _lastLevel = 1;
  int _lastFanLevel = 1;

  @override
  void initState() {
    super.initState();
    final me = widget.controller.state.me;
    _nickname = TextEditingController(text: me.nickname);
    _levelCtrl = TextEditingController(text: me.level > 0 ? '${me.level}' : '');
    _fanCtrl = TextEditingController(
      text: me.fanLevel > 0 ? '${me.fanLevel}' : '',
    );
    if (me.level > 0) _lastLevel = me.level;
    if (me.fanLevel > 0) _lastFanLevel = me.fanLevel;
    widget.controller.addListener(_syncFromController);
  }

  @override
  void dispose() {
    _nicknameSaveTimer?.cancel();
    widget.controller.removeListener(_syncFromController);
    _nickname.dispose();
    _levelCtrl.dispose();
    _fanCtrl.dispose();
    _levelFocus.dispose();
    _fanFocus.dispose();
    super.dispose();
  }

  void _syncFromController() {
    final me = widget.controller.state.me;
    if (me.nickname != _nickname.text) {
      _nickname.value = TextEditingValue(
        text: me.nickname,
        selection: TextSelection.collapsed(offset: me.nickname.length),
      );
    }
    final levelText = me.level > 0 ? '${me.level}' : '';
    if (!_levelFocus.hasFocus && _levelCtrl.text != levelText) {
      _levelCtrl.text = levelText;
    }
    if (me.level > 0) _lastLevel = me.level;
    final fanText = me.fanLevel > 0 ? '${me.fanLevel}' : '';
    if (!_fanFocus.hasFocus && _fanCtrl.text != fanText) {
      _fanCtrl.text = fanText;
    }
    if (me.fanLevel > 0) _lastFanLevel = me.fanLevel;
  }

  void _onNicknameChanged(String value) {
    widget.controller.update(
      (s) => s.copyWith(me: s.me.copyWith(nickname: value)),
    );
    _nicknameSaveTimer?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed.length > 24) return;
    _nicknameSaveTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) unawaited(saveMyNickname(context, trimmed));
    });
  }

  Future<void> _changeAvatar() async {
    final bytes = await pickAndCropAvatar(context);
    if (bytes == null || !mounted) return;
    try {
      await uploadMyAvatarBytes(context, bytes);
    } on ApiException catch (e) {
      if (mounted) showConsoleSnack(context, e.message);
    } catch (_) {
      if (mounted) showConsoleSnack(context, '头像上传失败，请稍后重试');
    }
  }

  void _setLevel(int level) {
    final lv = level.clamp(0, 75);
    if (lv > 0) _lastLevel = lv;
    // 手动改等级时把等级经验重置到该等级阈值，之后送礼从这里继续累计。
    final table = LevelConfig.cached;
    final exp = table == null ? 0 : LevelConfig.expForLevel(table, lv);
    widget.controller.update(
      (s) => s.copyWith(
        me: s.me.copyWith(level: lv, levelExp: exp),
      ),
    );
  }

  void _onLevelText(String raw) {
    final parsed = int.tryParse(raw.trim());
    _setLevel(parsed ?? 0);
  }

  void _toggleLevel(bool on) {
    if (on) {
      final value = _lastLevel > 0 ? _lastLevel : 1;
      _levelCtrl.text = '$value';
      _levelCtrl.selection = TextSelection.collapsed(offset: '$value'.length);
      _setLevel(value);
    } else {
      _levelCtrl.clear();
      _setLevel(0);
    }
  }

  void _setFanLevel(int level) {
    final lv = level.clamp(0, 20);
    if (lv > 0) _lastFanLevel = lv;
    widget.controller.setFanBadge(
      level: lv,
      version: widget.controller.state.me.fanBadgeVersion,
    );
  }

  void _onFanText(String raw) {
    final parsed = int.tryParse(raw.trim());
    _setFanLevel(parsed ?? 0);
  }

  void _toggleFan(bool on) {
    if (on) {
      final value = _lastFanLevel > 0 ? _lastFanLevel : 1;
      _fanCtrl.text = '$value';
      _fanCtrl.selection = TextSelection.collapsed(offset: '$value'.length);
      _setFanLevel(value);
    } else {
      _fanCtrl.clear();
      _setFanLevel(0);
    }
  }

  void _setFanVersion(int version) {
    final me = widget.controller.state.me;
    widget.controller.setFanBadge(
      level: me.fanLevel,
      version: version.clamp(1, 2),
    );
  }

  Widget _compactNumberField({
    required Key key,
    required TextEditingController controller,
    required FocusNode focusNode,
    required ValueChanged<String> onChanged,
    required int maxDigits,
  }) {
    return SizedBox(
      width: 48,
      height: 32,
      child: TextField(
        key: key,
        controller: controller,
        focusNode: focusNode,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(maxDigits),
        ],
        onChanged: onChanged,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white, fontSize: 13),
        decoration: InputDecoration(
          hintText: '0',
          hintStyle: const TextStyle(color: Color(0xFF7C82A8), fontSize: 12),
          filled: true,
          fillColor: AppColors.cardInner,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 4,
            vertical: 8,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFF2A3768)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFF2A3768)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: AppColors.accentBlue),
          ),
        ),
      ),
    );
  }

  Widget _badgeRow({
    required String label,
    required Widget preview,
    required Widget middle,
    required bool enabled,
    required ValueChanged<bool> onToggle,
    required Key switchKey,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFF9AA0C0), fontSize: 12),
            ),
          ),
          const SizedBox(width: 6),
          Opacity(opacity: enabled ? 1 : 0.28, child: preview),
          const SizedBox(width: 8),
          Expanded(child: middle),
          Switch(
            key: switchKey,
            value: enabled,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: onToggle,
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
        final me = widget.controller.state.me;
        return ConsoleCard(
          title: '5. 我的信息-点击头像可替换',
          borderColor: const Color(0xFF3EC5E8),
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: _changeAvatar,
                  child: AvatarView(
                    path: me.avatarPath,
                    fallbackAsset: 'assets/room/mysterious_person.png',
                    size: 56,
                    borderRadius: 14,
                    dottedBorder: true,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ConsoleInput(
                    key: const Key('myNicknameField'),
                    controller: _nickname,
                    hint: '昵称',
                    onChanged: _onNicknameChanged,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '我的徽章',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _badgeRow(
              label: '等级',
              preview: LevelBadge(
                level: me.level > 0 ? me.level : 1,
                height: 18,
              ),
              middle: Row(
                children: [
                  _compactNumberField(
                    key: const Key('myLevelField'),
                    controller: _levelCtrl,
                    focusNode: _levelFocus,
                    onChanged: _onLevelText,
                    maxDigits: 2,
                  ),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      '0-75，0不显示',
                      style: TextStyle(color: Color(0xFF9AA0C0), fontSize: 10),
                    ),
                  ),
                ],
              ),
              enabled: me.level > 0,
              onToggle: _toggleLevel,
              switchKey: const Key('myLevelSwitch'),
            ),
            _badgeRow(
              label: '粉丝团',
              preview: me.fanLevel > 0
                  ? Image.asset(
                      'assets/fan_lv/v${me.fanBadgeVersion.clamp(1, 2)}/${me.fanLevel}.png',
                      height: 22,
                      errorBuilder: (_, _, _) => Image.asset(
                        'assets/fanlevel/${me.fanLevel}.png',
                        height: 18,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    )
                  : Image.asset('assets/fanlevel/1.png', height: 18),
              middle: Row(
                children: [
                  _compactNumberField(
                    key: const Key('myFanLevelField'),
                    controller: _fanCtrl,
                    focusNode: _fanFocus,
                    onChanged: _onFanText,
                    maxDigits: 2,
                  ),
                  const SizedBox(width: 4),
                  _fanVersionChip(1, me.fanBadgeVersion),
                  const SizedBox(width: 3),
                  _fanVersionChip(2, me.fanBadgeVersion),
                ],
              ),
              enabled: me.fanLevel > 0,
              onToggle: _toggleFan,
              switchKey: const Key('myFanSwitch'),
            ),
            _badgeRow(
              label: '会员',
              preview: RankBadge(height: 18, tier: me.memberTier),
              middle: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (var i = 1; i <= RankBadge.tierCount; i++)
                    _memberTierChip(i, me.memberTier),
                ],
              ),
              enabled: me.isMember,
              onToggle: (v) => widget.controller.update(
                (s) => s.copyWith(me: s.me.copyWith(isMember: v)),
              ),
              switchKey: const Key('myMemberSwitch'),
            ),
            _badgeRow(
              label: '管理',
              preview: Image.asset(
                'assets/console/admin.png',
                height: 18,
                errorBuilder: (_, _, _) =>
                    const SizedBox(width: 18, height: 18),
              ),
              middle: const Text(
                '管理徽章',
                style: TextStyle(color: Color(0xFF9AA0C0), fontSize: 11),
              ),
              enabled: me.isAdmin,
              onToggle: (v) => widget.controller.update(
                (s) => s.copyWith(me: s.me.copyWith(isAdmin: v)),
              ),
              switchKey: const Key('myAdminSwitch'),
            ),
          ],
        );
      },
    );
  }

  /// 会员（璀璨段位）徽章段位选择：抖音有不同段位的徽章，点选切换段位样式。
  Widget _memberTierChip(int tier, int current) {
    final selected = current == tier;
    return GestureDetector(
      key: Key('myMemberTier_$tier'),
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.controller.update(
        (s) => s.copyWith(me: s.me.copyWith(memberTier: tier)),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.accentBlue.withValues(alpha: 0.25)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: selected ? AppColors.accentBlue : const Color(0xFF2A3768),
          ),
        ),
        child: RankBadge(height: 14, tier: tier),
      ),
    );
  }

  Widget _fanVersionChip(int version, int current) {
    final selected = current == version;
    return GestureDetector(
      key: Key('myFanVersion$version'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _setFanVersion(version),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        decoration: BoxDecoration(
          color: selected ? AppColors.accentBlue : AppColors.cardInner,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? AppColors.accentBlue : const Color(0xFF2A3768),
          ),
        ),
        child: Text(
          'V$version',
          style: TextStyle(
            color: selected ? Colors.white : const Color(0xFF9AA0C0),
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
