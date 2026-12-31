import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/money_format.dart';
import '../../services/agent_extra_models.dart';
import '../../services/agent_service.dart';
import 'agent_price_utils.dart';

/// 代理页「套餐售价」卡片：代理自设各套餐售价（不得低于平台默认售价）。
/// 设置后，用该代理邀请码注册的用户在 SVIP 页看到的就是这里设置的售价。
class AgentSalePricesCard extends StatefulWidget {
  const AgentSalePricesCard({
    super.key,
    required this.service,
    required this.token,
    this.onSaved,
  });

  final AgentService service;
  final String token;
  final VoidCallback? onSaved;

  @override
  State<AgentSalePricesCard> createState() => _AgentSalePricesCardState();
}

class _AgentSalePricesCardState extends State<AgentSalePricesCard> {
  static const Color _textPrimary = Color(0xFF16161F);
  static const Color _textSecondary = Color(0xFF8A8A99);
  static const Color _border = Color(0xFFECECF2);
  static const Color _pageBg = Color(0xFFF6F6FA);
  static const Color _accent = Color(0xFF6C4DF6);

  List<AgentSalePrice> _items = const [];
  bool _loading = true;
  bool _saving = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.token.isEmpty) {
      setState(() {
        _loading = false;
        _items = const [];
      });
      return;
    }
    try {
      final list = await widget.service.fetchSalePrices(token: widget.token);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '';
        _items = list;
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
        _error = '加载失败';
      });
    }
  }

  Future<void> _edit() async {
    if (_items.isEmpty) return;
    final ctrls = <int, TextEditingController>{
      for (final item in _items)
        item.planId: TextEditingController(
          text: centsToYuanInput(item.salePriceCents),
        ),
    };
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          title: const Text(
            '设置套餐售价',
            style: TextStyle(
              color: _textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: SizedBox(
            width: 340,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '填写您想卖给用户的售价（元）；留空或填 0 表示使用平台默认价。售价不能低于平台默认价，也不能高于平台默认价的 2 倍；您邀请的用户在 SVIP 页看到的就是这里设置的售价。',
                    style: TextStyle(color: _textSecondary, fontSize: 11),
                  ),
                  const SizedBox(height: 10),
                  for (final item in _items) ...[
                    Text(
                      '${item.name}（${item.days}天）· 平台默认 ${formatYuanFromCents(item.platformPriceCents)}',
                      style: const TextStyle(
                        color: _textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      key: Key('agentSalePriceField_${item.planId}'),
                      controller: ctrls[item.planId],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: const TextStyle(color: _textPrimary, fontSize: 13),
                      decoration: InputDecoration(
                        hintText:
                            '默认 ${formatYuanFromCents(item.platformPriceCents)}',
                        isDense: true,
                        suffixText: '元',
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (error != null)
                    Text(
                      error!,
                      style: const TextStyle(
                        color: Color(0xFFD92D20),
                        fontSize: 11,
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              key: const Key('agentSalePricesSaveButton'),
              onPressed: () {
                for (final item in _items) {
                  final cents = parseYuanInputToCents(
                    ctrls[item.planId]?.text ?? '',
                  );
                  if (cents == null) continue;
                  if (cents < 0) {
                    setDialogState(() => error = '${item.name}售价格式不正确');
                    return;
                  }
                  if (cents < item.platformPriceCents) {
                    setDialogState(
                      () => error =
                          '${item.name}售价不能低于平台默认价 ${formatYuanFromCents(item.platformPriceCents)}',
                    );
                    return;
                  }
                  if (cents > item.platformPriceCents * 2) {
                    setDialogState(
                      () => error =
                          '${item.name}售价不能高于平台默认价的 2 倍 ${formatYuanFromCents(item.platformPriceCents * 2)}',
                    );
                    return;
                  }
                }
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      for (final c in ctrls.values) {
        c.dispose();
      }
    });
    if (saved != true || !mounted) return;
    final prices = <int, int?>{
      for (final item in _items)
        item.planId: parseYuanInputToCents(ctrls[item.planId]?.text ?? ''),
    };
    setState(() => _saving = true);
    try {
      final updated = await widget.service.updateSalePrices(
        token: widget.token,
        prices: prices,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _items = updated.isEmpty ? _items : updated;
      });
      widget.onSaved?.call();
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('套餐售价已保存')));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('保存失败，请稍后重试')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('agentSalePricesCard'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.sell_outlined, color: _accent, size: 18),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  '套餐售价',
                  style: TextStyle(
                    color: _textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                key: const Key('agentSalePricesEditButton'),
                onPressed: _loading || _saving || _items.isEmpty ? null : _edit,
                child: Text(
                  _saving ? '保存中…' : '设置/修改',
                  style: const TextStyle(color: _accent, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          const Text(
            '代理可自己设置套餐售价（不低于平台默认价、不高于平台默认价的 2 倍）；您邀请的用户在 SVIP 页看到的就是您设置的价格，未设置则显示平台默认价。',
            style: TextStyle(color: _textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (_error.isNotEmpty)
            Row(
              children: [
                Expanded(
                  child: Text(
                    _error,
                    style: const TextStyle(color: _textSecondary, fontSize: 11),
                  ),
                ),
                TextButton(
                  key: const Key('agentSalePricesRetryButton'),
                  onPressed: _load,
                  child: const Text('重试'),
                ),
              ],
            )
          else
            for (final item in _items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: _pageBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${item.name}（${item.days}天）',
                          style: const TextStyle(
                            color: _textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        item.salePriceCents > 0
                            ? '自设价 ${formatYuanFromCents(item.effectivePriceCents)}'
                            : '平台默认价 ${formatYuanFromCents(item.effectivePriceCents)}',
                        key: Key('agentSalePriceValue_${item.planId}'),
                        style: TextStyle(
                          color: item.salePriceCents > 0
                              ? _accent
                              : _textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
