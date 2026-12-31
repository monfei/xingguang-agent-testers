import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../models/membership_plan.dart';
import '../../services/app_update_service.dart';
import '../../services/benefits_service.dart';
import '../../state/session_controller.dart';

/// 会员开通面板（直接嵌入 SVIP 页面，不再使用弹窗）：
/// - 选择会员套餐（显示售价）；
/// - 原版两步卡密流程：第1步 点击购买卡密 → 第2步 粘贴已购买卡密 → 验证开通。
class SvipPurchasePanel extends StatefulWidget {
  const SvipPurchasePanel({super.key});

  @override
  State<SvipPurchasePanel> createState() => _SvipPurchasePanelState();
}

class _SvipPurchasePanelState extends State<SvipPurchasePanel> {
  static const Color _pageBg = Color(0xFFF6F6FA);
  static const Color _textPrimary = Color(0xFF16161F);
  static const Color _textSecondary = Color(0xFF8A8A99);
  static const Color _border = Color(0xFFECECF2);
  static const Color _accent = Color(0xFF6C4DF6);

  final TextEditingController _cardCtrl = TextEditingController();
  List<MembershipPlan> _plans = const [];
  bool _loading = true;
  bool _busy = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _loadPlans();
  }

  @override
  void dispose() {
    _cardCtrl.dispose();
    super.dispose();
  }

  BenefitsService get _benefits => context.read<BenefitsService>();
  SessionController get _session => context.read<SessionController>();

  Future<void> _loadPlans() async {
    final token = _session.token;
    if (token == null) {
      setState(() {
        _loading = false;
        _error = '请先登录账号';
      });
      return;
    }
    if (mounted) {
      setState(() {
        _loading = true;
        _error = '';
      });
    }
    try {
      final plans = await _benefits.fetchMembershipPlans(token: token);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _plans = plans;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '套餐加载失败，请稍后重试';
      });
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openPurchaseUrl(String url, {VoidCallback? onOpened}) async {
    final opened = await const AppUpdateService().openDownloadPage(url);
    if (!mounted) return;
    if (opened) {
      onOpened?.call();
      _snack('已打开购买页面，完成购卡后回来粘贴卡密');
      return;
    }
    _snack('浏览器未能打开，请复制链接或点击“打开链接”重试');
  }

  Future<void> _buyCard({int? planId}) async {
    if (_busy) return;
    final token = _session.token;
    if (token == null) return;
    setState(() => _busy = true);
    try {
      final url = await _benefits.purchaseRedirectUrl(
        token,
        planId: planId,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      if (!mounted) return;
      if (url.isEmpty) {
        _snack('未配置购买链接，请联系管理员或代理');
        return;
      }
      final opened = await const AppUpdateService().openDownloadPage(url);
      if (!mounted) return;
      if (opened) {
        _snack('已打开购买页面，完成购卡后回来粘贴卡密');
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: Colors.white,
          title: const Text(
            '点击购买卡密',
            style: TextStyle(
              color: _textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                key: const Key('svipPurchaseLinkText'),
                onTap: () => _openPurchaseUrl(
                  url,
                  onOpened: () {
                    if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                  },
                ),
                child: Text(
                  url,
                  style: const TextStyle(
                    color: _accent,
                    fontSize: 12,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '若浏览器没有自动打开，可点击“打开链接”或复制链接到浏览器访问',
                style: TextStyle(color: _textSecondary, fontSize: 11),
              ),
            ],
          ),
          actions: [
            TextButton(
              key: const Key('svipPurchaseOpenLinkButton'),
              onPressed: () => _openPurchaseUrl(
                url,
                onOpened: () {
                  if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                },
              ),
              child: const Text('打开链接'),
            ),
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: url));
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                _snack('购买链接已复制');
              },
              child: const Text('复制链接'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('关闭'),
            ),
          ],
        ),
      );
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _snack(e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        _snack('获取购买链接失败，请稍后重试');
      }
    }
  }

  Future<void> _verifyCard() async {
    final token = _session.token;
    final code = _cardCtrl.text.trim();
    if (token == null) return;
    if (code.isEmpty) {
      _snack('请输入购买的卡密');
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final data = await _benefits.verifySvipCard(token: token, code: code);
      // 卡密兑换下方已有「开通成功」弹窗，不再触发全局的开通提示弹窗。
      await _session.refreshUserSilently(announceSvipGrant: false);
      if (!mounted) return;
      final days = data['days'];
      final expiryRaw = data['svipExpiresAt'];
      final expiry =
          expiryRaw is String ? DateTime.tryParse(expiryRaw)?.toLocal() : null;
      final expiryLabel = expiry == null
          ? ''
          : '${expiry.year}-${expiry.month.toString().padLeft(2, '0')}-${expiry.day.toString().padLeft(2, '0')}';
      setState(() => _busy = false);
      // 开通成功后是有效会员，显示有效期与到期日期；到期后页面不再显示日期。
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: Colors.white,
          title: const Text(
            '开通成功',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          content: Text(
            '开通成功！\n有效期：${days ?? ''} 天'
            '${expiryLabel.isEmpty ? '' : '\n到期时间：$expiryLabel'}',
            style: const TextStyle(height: 1.5),
          ),
          actions: [
            TextButton(
              key: const Key('svipCardSuccessConfirmButton'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('确定'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (confirmed == true) {
        _cardCtrl.clear();
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('SVIP 开通成功')),
          );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (e.code == 'UNAUTHORIZED') {
        await _session.logout();
        return;
      }
      _snack(e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack('验证失败，请稍后重试');
    }
  }

  Widget _planCard(MembershipPlan plan) {
    // 套餐卡片展示价格，点击后直接跳转该套餐对应的商品购买链接。
    return Expanded(
      child: GestureDetector(
        key: Key('svipPlan_${plan.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: _busy ? null : () => _buyCard(planId: plan.id),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  plan.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${plan.days}天',
                style: const TextStyle(color: _textSecondary, fontSize: 10),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatPlanYuan(plan.priceCents),
                  style: const TextStyle(
                    color: Color(0xFFB57A00),
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('svipPurchasePanel'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: _loading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          : _error.isNotEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _error,
                        style: const TextStyle(
                          color: _textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        key: const Key('svipPurchaseRetryButton'),
                        onPressed: _loadPlans,
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '开通会员',
                      style: TextStyle(
                        color: _textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '选择会员套餐',
                      style: TextStyle(
                        color: _textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_plans.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          '暂无可开通的套餐，请联系管理员',
                          style: TextStyle(
                            color: _textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      )
                    else
                      // 每排显示两个套餐商品卡片（5 个套餐排成 2+2+1）。
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < _plans.length; i += 2) ...[
                            if (i > 0) const SizedBox(height: 8),
                            Row(
                              children: [
                                _planCard(_plans[i]),
                                const SizedBox(width: 8),
                                if (i + 1 < _plans.length)
                                  _planCard(_plans[i + 1])
                                else
                                  const Expanded(child: SizedBox.shrink()),
                              ],
                            ),
                          ],
                        ],
                      ),
                    if (_plans.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      const Text(
                        '点击套餐可直接跳转对应商品；点击“点击进入商铺”进入店铺链接',
                        style: TextStyle(color: _textSecondary, fontSize: 10),
                      ),
                    ],
                    const SizedBox(height: 16),
                    const Row(
                      children: [
                        Expanded(child: Divider(color: _border)),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            '使用卡密开通',
                            style: TextStyle(
                              color: _textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        Expanded(child: Divider(color: _border)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        key: const Key('svipPurchaseBuyCardButton'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _accent,
                          side: const BorderSide(color: _accent),
                          minimumSize: const Size.fromHeight(44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _busy ? null : () => _buyCard(),
                        child: const Text(
                          '点击进入商铺',
                          style: TextStyle(fontSize: 14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('svipPurchaseCardField'),
                      controller: _cardCtrl,
                      style: const TextStyle(
                        color: _textPrimary,
                        fontSize: 14,
                      ),
                      decoration: InputDecoration(
                        hintText: '第2步：此处粘贴已购买的卡密',
                        hintStyle: const TextStyle(
                          color: Color(0xFF9A9AA8),
                          fontSize: 13,
                        ),
                        fillColor: _pageBg,
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: _accent,
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        key: const Key('svipPurchaseVerifyButton'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                              _busy ? const Color(0xFFB9A8F5) : _accent,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _busy ? null : _verifyCard,
                        child: Text(
                          _busy ? '正在验证…' : '验证开通',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}
