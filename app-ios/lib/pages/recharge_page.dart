import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../services/benefits_service.dart';
import '../state/session_controller.dart';
import '../widgets/room/recharge_panels.dart';

enum _RechargeStage { main, custom, confirm, methods, paying, success }

/// 钻石充值页（对齐抖音充值页截图，2026-12-30）：
/// 顶部提示条 + 白色圆角面板（标题「充值」/ 余额 / 档位 60/100/200/300/500 钻 +
/// 其他金额（最低可充1元）/ 支付方式 / 支付优惠 / 红色「免密支付 X元」按钮 / 协议）。
/// 子页面：其他金额键盘页、支付方式选择页、免密支付确认页、支付成功页。
/// 本应用不接真实支付：确认后仅调整当前账号钻石余额（1 元 = 10 钻，不扣款）。
Future<void> showRechargeSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black54,
    builder: (_) => const RechargePage(),
  );
}

class RechargePage extends StatefulWidget {
  const RechargePage({super.key});

  static const int diamondsPerYuan = 10;
  static const int maxDiamonds = 99999999;

  /// 抖音充值档位（钻石数, 金额元）：60/100/200/300/500。
  static const List<(int, int)> packages = [
    (60, 6),
    (100, 10),
    (200, 20),
    (300, 30),
    (500, 50),
  ];

  static const int defaultPackageIndex = 2;

  @override
  State<RechargePage> createState() => _RechargePageState();
}

class _RechargePageState extends State<RechargePage> {
  static const Color _textPrimary = kRechargeTextPrimary;
  static const Color _textSecondary = kRechargeTextSecondary;
  static const Color _payRed = kRechargePayRed;
  static const Color _orange = kRechargeOrange;
  static const Color _selectedPink = Color(0xFFE92B52);

  int? _selectedPackageIndex = RechargePage.defaultPackageIndex;
  int _selectedMethodIndex = 1;
  _RechargeStage _stage = _RechargeStage.main;
  _RechargeStage _returnStage = _RechargeStage.main;
  String _customInput = '';
  int _payYuan = 0;
  int _payDiamonds = 0;
  bool _processing = false;
  bool _noRemind = false;
  DateTime? _paidAt;
  int? _successBalance;
  bool _agreed = true;

  int? get _yuan {
    final index = _selectedPackageIndex;
    if (index == null || index < 0 || index >= RechargePage.packages.length) {
      return null;
    }
    return RechargePage.packages[index].$2;
  }

  int get _customYuan => int.tryParse(_customInput) ?? 0;

  int get _customDiamonds => math.min(
    _customYuan * kRechargeDiamondsPerYuan,
    kRechargeMaxCustomDiamonds,
  );

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// 充值前置条件：仅月卡及以上会员（isSvipActive）可充值。
  /// 档位/其他金额/支付方式各入口统一走这里，避免有的入口漏校验后
  /// 走到服务端才报「仅 SVIP 会员可修改钻石余额」。
  bool _canRecharge() {
    final isSvip = context.read<SessionController>().isSvipActive;
    if (!isSvip) {
      _snack('仅月卡及以上会员可充值');
      return false;
    }
    return true;
  }

  Future<void> _confirmPay() async {
    final yuan = _yuan;
    if (yuan == null) {
      _snack('最低可充1元');
      return;
    }
    if (!_canRecharge()) return;
    _openConfirm(yuan, returnTo: _RechargeStage.main);
  }

  void _openCustomAmount() {
    setState(() {
      _customInput = '';
      _stage = _RechargeStage.custom;
    });
  }

  void _openMethods() {
    setState(() => _stage = _RechargeStage.methods);
  }

  void _onCustomDigit(String digit) {
    final text = '$_customInput$digit';
    var value = int.tryParse(text) ?? 0;
    if (value > kRechargeMaxCustomYuan) value = kRechargeMaxCustomYuan;
    setState(() => _customInput = '$value');
  }

  void _onCustomDelete() {
    if (_customInput.isEmpty) return;
    setState(() {
      _customInput = _customInput.substring(0, _customInput.length - 1);
    });
  }

  void _onCustomQuick(int yuan) {
    setState(() => _customInput = '$yuan');
  }

  void _submitCustomAmount() {
    final yuan = _customYuan;
    if (yuan < 1) {
      _snack('最低可充1元');
      return;
    }
    if (!_canRecharge()) return;
    _openConfirm(yuan, returnTo: _RechargeStage.custom);
  }

  void _openConfirm(int yuan, {required _RechargeStage returnTo}) {
    final diamonds = math.min(
      yuan * kRechargeDiamondsPerYuan,
      kRechargeMaxCustomDiamonds,
    );
    setState(() {
      _payYuan = yuan;
      _payDiamonds = diamonds;
      _returnStage = returnTo;
      _stage = _RechargeStage.confirm;
    });
  }

  String _formatPaidAt(DateTime time) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }

  Future<void> _submitPayment() async {
    if (_processing) return;
    final session = context.read<SessionController>();
    final token = session.token;
    if (token == null) return;
    final current = session.user?.diamonds ?? 0;
    final add = _payDiamonds;
    final target = current + add;
    if (target > RechargePage.maxDiamonds) {
      _snack('钻石余额不能超过 ${RechargePage.maxDiamonds}');
      setState(() => _stage = _RechargeStage.confirm);
      return;
    }
    setState(() {
      _processing = true;
      _stage = _RechargeStage.paying;
    });
    try {
      final newBalance = await context.read<BenefitsService>().setDiamonds(
        token: token,
        diamonds: target,
      );
      await session.applyDiamonds(newBalance);
      await session.refreshUser();
      if (!mounted) return;
      setState(() {
        _processing = false;
        _paidAt = DateTime.now();
        _successBalance = newBalance;
        _stage = _RechargeStage.success;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'UNAUTHORIZED') {
        await session.logout();
        if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
        return;
      }
      setState(() {
        _processing = false;
        _stage = _RechargeStage.confirm;
      });
      _snack(e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _processing = false;
        _stage = _RechargeStage.confirm;
      });
      _snack('支付失败，请稍后重试');
    }
  }

  Widget _packageCard({
    required Key key,
    required String title,
    required String unit,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
    bool singleWeight = false,
  }) {
    return Expanded(
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 66,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFFFF3F5) : kRechargeCardBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? _payRed : Colors.transparent,
              width: 1.2,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (singleWeight)
                Text(
                  title,
                  style: const TextStyle(
                    color: _textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w500,
                  ),
                )
              else
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: title,
                        style: TextStyle(
                          color: selected ? _selectedPink : _textPrimary,
                          fontSize: 23,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      TextSpan(
                        text: unit,
                        style: TextStyle(
                          color: selected ? _selectedPink : _textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(
                  color: _textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _packageRow(int startIndex) {
    final total = RechargePage.packages.length; // 5
    return Row(
      children: [
        for (var i = startIndex; i < startIndex + 3; i++)
          if (i < total)
            _packageCard(
              key: Key('rechargePackage_${RechargePage.packages[i].$2}'),
              title: '${RechargePage.packages[i].$1}',
              unit: '钻',
              subtitle: '${RechargePage.packages[i].$2}元',
              selected: _selectedPackageIndex == i,
              onTap: () => setState(() => _selectedPackageIndex = i),
            )
          else if (i == total)
            _packageCard(
              key: const Key('rechargePackageCustom'),
              title: '其他金额',
              unit: '',
              subtitle: '最低可充1元',
              selected: false,
              singleWeight: true,
              onTap: _openCustomAmount,
            )
          else
            const Expanded(child: SizedBox.shrink()),
      ],
    );
  }

  Widget _buildMainPanel(BuildContext context, int diamonds, int? yuan) {
    final methodName = PayMethodPanel.methods[_selectedMethodIndex.clamp(
      0,
      PayMethodPanel.methods.length - 1,
    )];
    final confirmText = yuan == null ? '免密支付' : '免密支付 ${yuan}元';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        const Text(
          '充值',
          style: TextStyle(
            color: _textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '余额：$diamonds 钻',
                  key: const Key('rechargeBalance'),
                  style: const TextStyle(
                    color: Color(0xFF4A4A4A),
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                if (!context.read<SessionController>().isSvipActive) ...[
                  const SizedBox(height: 8),
                  Container(
                    key: const Key('rechargeSvipNotice'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF4E5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.info_outline, size: 15, color: _orange),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '仅月卡及以上会员可充值，开通会员后可在此充值钻石',
                            style: TextStyle(color: _orange, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                _packageRow(0),
                const SizedBox(height: 8),
                _packageRow(3),
                const SizedBox(height: 14),
                GestureDetector(
                  key: const Key('rechargePayMethod'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _openMethods,
                  child: Row(
                    children: [
                      const Text(
                        '支付方式',
                        style: TextStyle(
                          color: Color(0xFF666666),
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      const Spacer(),
                      Image.asset(
                        'assets/recharge/dy.png',
                        height: 18,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        methodName,
                        style: const TextStyle(
                          color: _textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right,
                        color: Color(0xFFB0B0B8),
                        size: 20,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text(
                      '支付优惠',
                      style: TextStyle(
                        color: Color(0xFF666666),
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const Spacer(),
                    const Text(
                      '返600支付积分',
                      key: Key('rechargeDiscount'),
                      style: TextStyle(
                        color: _orange,
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              key: const Key('confirmPayButton'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _payRed,
                disabledBackgroundColor: const Color(0xFFFFC2CE),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _processing ? null : _confirmPay,
              child: Text(
                _processing ? '正在支付…' : confirmText,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom > 0
                ? MediaQuery.paddingOf(context).bottom + 4
                : 8,
          ),
          child: RechargeAgreementRow(
            agreed: _agreed,
            showCheck: false,
            onToggle: () => setState(() => _agreed = !_agreed),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user;
    final yuan = _yuan;
    final media = MediaQuery.of(context);
    final screenHeight = media.size.height;
    final availableHeight = screenHeight - media.viewInsets.bottom;
    // 抖音弹层约半屏：主页/其他金额约 50% 屏高，支付方式约 53%，确认页自适应。
    final mainHeight = math.min(
      math.max(screenHeight * 0.50, 420.0),
      560.0,
    );
    final customHeight = math.min(
      math.max(screenHeight * 0.52, 420.0),
      600.0,
    );
    final methodsHeight = math.min(
      math.max(screenHeight * 0.53, 440.0),
      620.0,
    );
    final double? panelHeight = switch (_stage) {
      _RechargeStage.main => mainHeight,
      _RechargeStage.custom => customHeight,
      _RechargeStage.methods => methodsHeight,
      _RechargeStage.confirm || _RechargeStage.paying => null,
      _RechargeStage.success => null,
    };
    final maxPanelHeight = math.min(
      panelHeight ?? math.min(screenHeight * 0.78, 580.0),
      math.max(260.0, availableHeight - 44.0),
    );
    // 充值面板按抖音固定尺寸排版：200% 字号下档位格会裁切重叠，这里封顶到 1.0。
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.8,
      maxScaleFactor: 1.0,
      child: PopScope(
      canPop: _stage == _RechargeStage.main || _stage == _RechargeStage.success,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        setState(() {
          if (_stage == _RechargeStage.custom ||
              _stage == _RechargeStage.methods) {
            _stage = _RechargeStage.main;
          } else if (_stage == _RechargeStage.confirm) {
            _stage = _returnStage;
          }
        });
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Align(
          alignment: Alignment.bottomCenter,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => FocusScope.of(context).unfocus(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 顶部提示条：平台倡导量入为出，理性消费
                Container(
                  height: 32,
                  padding: const EdgeInsets.only(left: 12, right: 6),
                  color: const Color(0xFF6F6F76),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: Colors.white,
                        size: 16,
                      ),
                      const SizedBox(width: 5),
                      const Expanded(
                        child: Text(
                          '平台倡导量入为出，理性消费',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
                      GestureDetector(
                        key: const Key('rechargeCloseButton'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.of(context).maybePop(),
                        child: const Padding(
                          padding: EdgeInsets.all(5),
                          child: Icon(Icons.close, color: Colors.white, size: 19),
                        ),
                      ),
                    ],
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxPanelHeight),
                  child: Container(
                    key: const Key('rechargeSheetPanel'),
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(14),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: SizedBox(
                      height: panelHeight == null
                          ? null
                          : math.min(panelHeight, maxPanelHeight),
                      child: Stack(
                        children: [
                          if (_stage == _RechargeStage.main)
                            _buildMainPanel(
                              context,
                              user?.diamonds ?? 0,
                              yuan,
                            ),
                          if (_stage == _RechargeStage.custom)
                            SingleChildScrollView(
                              child: CustomAmountPanel(
                                input: _customInput,
                                diamonds: _customDiamonds,
                                agreed: _agreed,
                                onToggleAgreement: () =>
                                    setState(() => _agreed = !_agreed),
                                onDigit: _onCustomDigit,
                                onDelete: _onCustomDelete,
                                onQuickAmount: _onCustomQuick,
                                onSubmit: _submitCustomAmount,
                              ),
                            ),
                          if (_stage == _RechargeStage.methods)
                            PayMethodPanel(
                              yuan: yuan ?? 0,
                              diamonds: (yuan ?? 0) * kRechargeDiamondsPerYuan,
                              selectedIndex: _selectedMethodIndex,
                              onSelect: (i) =>
                                  setState(() => _selectedMethodIndex = i),
                              onClose: () =>
                                  setState(() => _stage = _RechargeStage.main),
                              onPay: () {
                                if (!_canRecharge()) return;
                                _openConfirm(
                                  yuan ?? 20,
                                  returnTo: _RechargeStage.main,
                                );
                              },
                            ),
                          if (_stage == _RechargeStage.confirm ||
                              _stage == _RechargeStage.paying)
                            PayConfirmPanel(
                              yuan: _payYuan,
                              processing: _stage == _RechargeStage.paying ||
                                  _processing,
                              noRemind: _noRemind,
                              onToggleNoRemind: () =>
                                  setState(() => _noRemind = !_noRemind),
                              onClose: () =>
                                  setState(() => _stage = _returnStage),
                              onConfirm: _submitPayment,
                            ),
                          if (_stage == _RechargeStage.success)
                            PaySuccessPanel(
                              yuan: _payYuan,
                              diamonds: _payDiamonds,
                              paidAtText: _formatPaidAt(
                                _paidAt ?? DateTime.now(),
                              ),
                              balance:
                                  _successBalance ?? (user?.diamonds ?? 0),
                              onDone: () => Navigator.of(context).maybePop(),
                              onClaimRedpacket: () => _snack('暂无可领取的话费红包'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}
