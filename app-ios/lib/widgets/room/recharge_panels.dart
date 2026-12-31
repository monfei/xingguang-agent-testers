import 'package:flutter/material.dart';

/// 充值弹层配色（对齐抖音充值页截图，2026-12-30）。
const Color kRechargeTextPrimary = Color(0xFF16161F);
const Color kRechargeTextSecondary = Color(0xFF9A9A9A);
const Color kRechargeCardBg = Color(0xFFF7F7F8);
const Color kRechargePayRed = Color(0xFFFE2C55);
const Color kRechargeLinkBlue = Color(0xFF3D6EF5);
const Color kRechargeOrange = Color(0xFFFF6B2B);

const int kRechargeMaxCustomYuan = 1000000;
const int kRechargeDiamondsPerYuan = 10;
const int kRechargeMaxCustomDiamonds = 10000000;

/// 抖音充值页通用正文字体（常规/中等字重，不用粗体）。
const TextStyle kDyText = TextStyle(
  color: kRechargeTextPrimary,
  fontWeight: FontWeight.w400,
  letterSpacing: 0,
);

/// 底部协议行：抖音风格（常规字重灰字 + 蓝色协议链接），可选红色实心勾选圆点。
class RechargeAgreementRow extends StatelessWidget {
  const RechargeAgreementRow({
    super.key,
    required this.agreed,
    required this.onToggle,
    this.showCheck = true,
  });

  final bool agreed;
  final VoidCallback onToggle;
  final bool showCheck;

  @override
  Widget build(BuildContext context) {
    final text = Text.rich(
      TextSpan(
        style: const TextStyle(
          color: kRechargeTextSecondary,
          fontSize: 11.5,
          fontWeight: FontWeight.w400,
        ),
        children: const [
          TextSpan(text: '已阅读并同意 '),
          TextSpan(
            text: '充值协议',
            style: TextStyle(color: kRechargeLinkBlue),
          ),
          TextSpan(text: ' 和 '),
          TextSpan(
            text: '充值安全提示',
            style: TextStyle(color: kRechargeLinkBlue),
          ),
        ],
      ),
    );
    return GestureDetector(
      key: const Key('rechargeAgreement'),
      behavior: HitTestBehavior.opaque,
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (showCheck) ...[
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: agreed ? kRechargePayRed : Colors.transparent,
                  border: Border.all(
                    color: agreed ? kRechargePayRed : const Color(0xFFC4C4CC),
                    width: 1.4,
                  ),
                ),
                child: agreed
                    ? const Icon(Icons.check, size: 12, color: Colors.white)
                    : null,
              ),
              const SizedBox(width: 5),
            ],
            text,
          ],
        ),
      ),
    );
  }
}

/// 抖音风格充值数字键盘：每行 3 个白色圆角按键（1-9 / 删除），
/// 供「其他金额」页左侧使用，右侧为跨行的红色「充值」大按钮。
class _DyKeyButton extends StatelessWidget {
  const _DyKeyButton({
    super.key,
    required this.child,
    required this.onTap,
  });

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 46,
        margin: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F7FA),
          borderRadius: BorderRadius.circular(8),
        ),
        alignment: Alignment.center,
        child: child,
      ),
    );
  }
}

/// 「其他金额」页（对齐抖音其他金额截图）：
/// 充值金额 / 钻石数量 / 快捷金额 50/200/1000/10000元 / 数字键盘 + 右侧红色「充值」。
class CustomAmountPanel extends StatelessWidget {
  const CustomAmountPanel({
    super.key,
    required this.input,
    required this.diamonds,
    required this.agreed,
    required this.onToggleAgreement,
    required this.onDigit,
    required this.onDelete,
    required this.onQuickAmount,
    required this.onSubmit,
  });

  final String input;
  final int diamonds;
  final bool agreed;
  final VoidCallback onToggleAgreement;
  final ValueChanged<String> onDigit;
  final VoidCallback onDelete;
  final ValueChanged<int> onQuickAmount;
  final VoidCallback onSubmit;

  static const List<int> quickAmounts = [50, 200, 1000, 10000];

  String _trimmed(String raw) {
    if (raw.isEmpty) return '0';
    final v = int.tryParse(raw) ?? 0;
    return '$v';
  }

  Widget _digitKey(String key) {
    return Expanded(
      child: _DyKeyButton(
        key: Key('rechargeKey_$key'),
        onTap: () => onDigit(key),
        child: Text(
          key,
          style: const TextStyle(
            color: kRechargeTextPrimary,
            fontSize: 20,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _deleteKey() {
    return Expanded(
      child: _DyKeyButton(
        key: const Key('rechargeKeyDelete'),
        onTap: onDelete,
        child: const Icon(
          Icons.backspace_outlined,
          size: 20,
          color: Color(0xFF9A9A9A),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final amountText = _trimmed(input);
    final diamondText = '$diamonds';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: kRechargeCardBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Text(
                  '充值金额',
                  key: Key('rechargeCustomTitle'),
                  style: TextStyle(
                    color: kRechargeTextPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                const Spacer(),
                Text.rich(
                  key: const Key('rechargeCustomAmount'),
                  TextSpan(
                    children: [
                      TextSpan(
                        text: amountText,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w500,
                          color: kRechargeTextPrimary,
                        ),
                      ),
                      const TextSpan(
                        text: ' 元',
                        style: TextStyle(
                          fontSize: 13,
                          color: kRechargeTextPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              const Text(
                '钻石数量',
                style: TextStyle(
                  color: kRechargeTextPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const Spacer(),
              Text(
                '$diamondText钻',
                key: const Key('rechargeCustomDiamonds'),
                style: const TextStyle(
                  color: kRechargeTextPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              for (final yuan in quickAmounts) ...[
                Expanded(
                  child: GestureDetector(
                    key: Key('rechargeQuick_$yuan'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onQuickAmount(yuan),
                    child: Container(
                      height: 32,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: kRechargeCardBg,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '$yuan元',
                        style: const TextStyle(
                          color: kRechargeTextPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11),
          child: Column(
            children: [
              Row(
                children: [
                  _digitKey('1'),
                  _digitKey('2'),
                  _digitKey('3'),
                  _deleteKey(),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: Column(
                      children: [
                        Row(
                          children: [
                            _digitKey('4'),
                            _digitKey('5'),
                            _digitKey('6'),
                          ],
                        ),
                        Row(
                          children: [
                            _digitKey('7'),
                            _digitKey('8'),
                            _digitKey('9'),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: _DyKeyButton(
                                key: const Key('rechargeKey_0'),
                                onTap: () => onDigit('0'),
                                child: const Text(
                                  '0',
                                  style: TextStyle(
                                    color: kRechargeTextPrimary,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 1,
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: GestureDetector(
                        key: const Key('rechargeCustomSubmit'),
                        behavior: HitTestBehavior.opaque,
                        onTap: onSubmit,
                        child: Container(
                          height: 46 * 3 + 6,
                          decoration: BoxDecoration(
                            color: kRechargePayRed,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          alignment: Alignment.center,
                          child: const Text(
                            '充值',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        RechargeAgreementRow(
          agreed: agreed,
          onToggle: onToggleAgreement,
        ),
        const SizedBox(height: 6),
      ],
    );
  }
}

/// 免密支付确认弹层（对齐抖音「免密支付」确认页）：
/// 左上关闭 X / ¥xx.00 / 返600支付积分 / 已开通免密支付，无需验证密码 /
/// 「30天内不再提示」勾选 + 红色「本单免密支付」按钮。
class PayConfirmPanel extends StatelessWidget {
  const PayConfirmPanel({
    super.key,
    required this.yuan,
    required this.processing,
    required this.noRemind,
    required this.onToggleNoRemind,
    required this.onClose,
    required this.onConfirm,
  });

  final int yuan;
  final bool processing;
  final bool noRemind;
  final VoidCallback onToggleNoRemind;
  final VoidCallback onClose;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: GestureDetector(
              key: const Key('payConfirmClose'),
              behavior: HitTestBehavior.opaque,
              onTap: onClose,
              child: Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(
                  color: Color(0xFFF2F2F5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.close,
                  size: 16,
                  color: Color(0xFF8A8A8A),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text.rich(
            key: const Key('payConfirmAmount'),
            TextSpan(
              children: [
                const TextSpan(
                  text: '¥',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: kRechargeTextPrimary,
                  ),
                ),
                TextSpan(
                  text: '$yuan.00',
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w600,
                    color: kRechargeTextPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '返600支付积分',
            style: TextStyle(
              color: kRechargeOrange,
              fontSize: 13,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            '已开通免密支付，无需验证密码',
            style: TextStyle(
              color: kRechargeTextPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 26),
          Row(
            children: [
              GestureDetector(
                key: const Key('payConfirmNoRemind'),
                behavior: HitTestBehavior.opaque,
                onTap: onToggleNoRemind,
                child: Row(
                  children: [
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: noRemind ? kRechargePayRed : Colors.transparent,
                        border: Border.all(
                          color: noRemind
                              ? kRechargePayRed
                              : const Color(0xFFC4C4CC),
                          width: 1.4,
                        ),
                      ),
                      child: noRemind
                          ? const Icon(Icons.check, size: 12, color: Colors.white)
                          : null,
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      '30天内不再提示',
                      style: TextStyle(
                        color: Color(0xFF666666),
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              key: const Key('payConfirmButton'),
              style: ElevatedButton.styleFrom(
                backgroundColor: kRechargePayRed,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: processing ? null : onConfirm,
              child: Text(
                processing ? '正在支付…' : '本单免密支付',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// 支付方式选择页（对齐抖音支付方式截图）：
/// ¥xx.00 / 返600支付积分 / XX钻石 / 抖音支付卡片（亲情卡、农业银行储蓄卡…）/
/// 底部红色「免密支付」按钮。
class PayMethodPanel extends StatelessWidget {
  const PayMethodPanel({
    super.key,
    required this.yuan,
    required this.diamonds,
    required this.selectedIndex,
    required this.onSelect,
    required this.onClose,
    required this.onPay,
  });

  final int yuan;
  final int diamonds;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onClose;
  final VoidCallback onPay;

  static const List<String> methods = [
    '亲情卡（地铁13号线）',
    '农业银行储蓄卡 (4373)',
    '农业银行储蓄卡 (8875)',
  ];

  Widget _radio(bool selected) {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? kRechargePayRed : Colors.transparent,
        border: Border.all(
          color: selected ? kRechargePayRed : const Color(0xFFC9C9CF),
          width: 1.4,
        ),
      ),
      child: selected
          ? const Icon(Icons.check, size: 13, color: Colors.white)
          : null,
    );
  }

  Widget _methodRow(int index) {
    final selected = selectedIndex == index;
    final label = methods[index];
    return GestureDetector(
      key: Key('payMethod_$index'),
      behavior: HitTestBehavior.opaque,
      onTap: () => onSelect(index),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: index == 0
                    ? const Color(0xFFFFB300)
                    : const Color(0xFF2E8B57),
              ),
              child: Icon(
                index == 0 ? Icons.card_giftcard : Icons.account_balance,
                size: 15,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: kRechargeTextPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
            if (index != 0) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  border: Border.all(color: kRechargePayRed, width: 0.8),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: const Text(
                  '返600支付积分',
                  style: TextStyle(
                    color: kRechargePayRed,
                    fontSize: 10,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 8),
            _radio(selected),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: GestureDetector(
                  key: const Key('payMethodClose'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onClose,
                  child: const Icon(
                    Icons.close,
                    size: 22,
                    color: Color(0xFF8A8A8A),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(
                      text: '¥',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: kRechargeTextPrimary,
                      ),
                    ),
                    TextSpan(
                      text: '$yuan.00',
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w600,
                        color: kRechargeTextPrimary,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '返600支付积分',
                style: TextStyle(color: kRechargeOrange, fontSize: 13),
              ),
              const SizedBox(height: 2),
              Text(
                '$diamonds钻石',
                style: const TextStyle(
                  color: kRechargeTextSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              children: [
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFFFFF0F3), Color(0xFFFFFFFF)],
                          ),
                        ),
                        child: Row(
                          children: [
                            Image.asset(
                              'assets/recharge/dy.png',
                              height: 20,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.music_note, size: 18),
                            ),
                            const SizedBox(width: 6),
                            const Text(
                              '抖音支付',
                              style: TextStyle(
                                color: kRechargeTextPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: kRechargePayRed,
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: const Text(
                                '推荐',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                            const Spacer(),
                            const Text(
                              '最近使用过',
                              style: TextStyle(
                                color: kRechargeTextSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      for (var i = 0; i < methods.length; i++)
                        _methodRow(i),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(14, 4, 14, 12),
                        child: Row(
                          children: [
                            Text(
                              '更换等支付方式，最高立减0.5元',
                              style: TextStyle(
                                color: kRechargeTextSecondary,
                                fontSize: 13,
                              ),
                            ),
                            Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: kRechargeTextSecondary,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.bolt,
                        size: 20,
                        color: Color(0xFF3D6EF5),
                      ),
                      SizedBox(width: 6),
                      Text(
                        '抖音极速付',
                        style: TextStyle(
                          color: kRechargeTextPrimary,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              key: const Key('payMethodSubmit'),
              style: ElevatedButton.styleFrom(
                backgroundColor: kRechargePayRed,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: onPay,
              child: const Text(
                '免密支付',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 「支付成功」页面：成功状态 / 金额与钻石 / 支付信息 / 可兑话费红包 / 完成。
class PaySuccessPanel extends StatelessWidget {
  const PaySuccessPanel({
    super.key,
    required this.yuan,
    required this.diamonds,
    required this.paidAtText,
    required this.balance,
    required this.onDone,
    required this.onClaimRedpacket,
  });

  final int yuan;
  final int diamonds;
  final String paidAtText;
  final int balance;
  final VoidCallback onDone;
  final VoidCallback onClaimRedpacket;

  Widget _infoRow(String label, String value, {Key? valueKey, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(color: kRechargeTextSecondary, fontSize: 13),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              key: valueKey,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color ?? kRechargeTextPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 14),
          const Icon(Icons.check_circle, color: Color(0xFF22C55E), size: 46),
          const SizedBox(height: 6),
          const Text(
            '支付成功',
            key: Key('rechargeSuccessTitle'),
            style: TextStyle(
              color: kRechargeTextPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '￥$yuan',
                key: const Key('rechargeSuccessAmount'),
                style: const TextStyle(
                  color: kRechargeTextPrimary,
                  fontSize: 24,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 14),
              const Icon(Icons.diamond, color: Color(0xFFFFB300), size: 20),
              const SizedBox(width: 4),
              Text(
                '$diamonds 钻',
                key: const Key('rechargeSuccessDiamonds'),
                style: const TextStyle(
                  color: kRechargeTextPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: kRechargeCardBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              children: [
                _infoRow('支付方式', '农业银行储蓄卡 (4373)'),
                _infoRow('支付优惠', '返600支付积分', color: kRechargeOrange),
                _infoRow(
                  '支付时间',
                  paidAtText,
                  valueKey: const Key('rechargeSuccessTime'),
                ),
                _infoRow(
                  '钻石数量',
                  '+$diamonds 钻',
                  valueKey: const Key('rechargeSuccessDiamondRow'),
                ),
                _infoRow(
                  '当前余额',
                  '$balance 钻',
                  valueKey: const Key('rechargeSuccessBalance'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          GestureDetector(
            key: const Key('rechargeRedpacket'),
            behavior: HitTestBehavior.opaque,
            onTap: onClaimRedpacket,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4E5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                children: [
                  Expanded(
                    child: Text(
                      '可兑话费红包',
                      style: TextStyle(
                        color: kRechargeTextPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Text(
                    '点击领',
                    style: TextStyle(
                      color: kRechargePayRed,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            alignment: Alignment.center,
            child: const Text(
              '抖音支付  |  过亿人都在用',
              style: TextStyle(
                color: kRechargeTextSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              key: const Key('rechargeDoneButton'),
              style: ElevatedButton.styleFrom(
                backgroundColor: kRechargePayRed,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: onDone,
              child: const Text(
                '完成',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
