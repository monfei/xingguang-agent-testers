import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api_client.dart';
import '../../core/money_format.dart';
import '../../services/agent_extra_models.dart';
import '../../services/agent_service.dart';

const Color _kTextPrimary = Color(0xFF16161F);
const Color _kTextSecondary = Color(0xFF8A8A99);
const Color _kBorder = Color(0xFFECECF2);
const Color _kPageBg = Color(0xFFF6F6FA);
const Color _kAccent = Color(0xFF6C4DF6);

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// 金牌代理「开卡」面板：用代理余额按拿货价开卡，生成卡密进入自己的卡池。
class AgentOpenCardPanel extends StatefulWidget {
  const AgentOpenCardPanel({
    super.key,
    required this.service,
    required this.token,
    required this.balanceCents,
    required this.onBalanceChanged,
  });

  final AgentService service;
  final String token;
  final int balanceCents;
  final ValueChanged<int> onBalanceChanged;

  @override
  State<AgentOpenCardPanel> createState() => _AgentOpenCardPanelState();
}

class _AgentOpenCardPanelState extends State<AgentOpenCardPanel> {
  List<AgentPlan> _plans = const [];
  final TextEditingController _qtyCtrl = TextEditingController(text: '1');
  int? _selectedPlanId;
  bool _loading = true;
  bool _submitting = false;
  String _error = '';
  String? _pendingRequestId;
  String? _pendingKey;

  @override
  void initState() {
    super.initState();
    _loadPlans();
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPlans() async {
    try {
      final plans = await widget.service.fetchPlans(token: widget.token);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '';
        _plans = plans;
        _selectedPlanId =
            plans.any((p) => p.id == _selectedPlanId) ? _selectedPlanId : (plans.isEmpty ? null : plans.first.id);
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
        _error = '加载套餐失败';
      });
    }
  }

  AgentPlan? get _selectedPlan {
    for (final plan in _plans) {
      if (plan.id == _selectedPlanId) return plan;
    }
    return _plans.isEmpty ? null : _plans.first;
  }

  int get _quantity {
    final n = int.tryParse(_qtyCtrl.text.trim());
    if (n == null || n < 1) return 1;
    return n > 200 ? 200 : n;
  }

  Future<void> _submit() async {
    final plan = _selectedPlan;
    if (plan == null || _submitting) return;
    final qty = _quantity;
    if (qty < 1 || qty > 200) {
      _snack(context, '开卡数量需为 1-200 的整数');
      return;
    }
    final total = plan.agentPriceCents * qty;
    if (total <= 0) {
      _snack(context, '该套餐尚未配置有效拿货价');
      return;
    }
    if (widget.balanceCents < total) {
      _snack(context, '代理余额不足，请联系管理员充值');
      return;
    }
    final key = '${plan.id}:$qty';
    _pendingRequestId ??= '';
    if (_pendingKey != key || _pendingRequestId == null || _pendingRequestId!.isEmpty) {
      _pendingKey = key;
      _pendingRequestId =
          'card-${plan.id}-$qty-${DateTime.now().microsecondsSinceEpoch}';
    }
    setState(() => _submitting = true);
    try {
      final result = await widget.service.purchaseCards(
        token: widget.token,
        planId: plan.id,
        quantity: qty,
        requestId: _pendingRequestId,
      );
      if (!mounted) return;
      _pendingKey = null;
      _pendingRequestId = null;
      setState(() => _submitting = false);
      widget.onBalanceChanged(result.balanceCents);
      _snack(context, '开卡成功，已生成 ${result.cards.length} 张卡密');
      final codes = result.cards.map((c) => c.code).toList();
      if (codes.isNotEmpty && mounted) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            key: const Key('agentOpenCardResultDialog'),
            backgroundColor: Colors.white,
            title: Text(
              '开卡成功（${plan.name} ×${codes.length}）',
              style: const TextStyle(
                color: _kTextPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: SizedBox(
              width: 320,
              child: SingleChildScrollView(
                child: SelectableText(
                  codes.join('\n'),
                  key: const Key('agentOpenCardCodesText'),
                  style: const TextStyle(
                    color: _kTextPrimary,
                    fontSize: 12,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                key: const Key('agentOpenCardCopyCodesButton'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: codes.join('\n')));
                  if (dialogContext.mounted) {
                    _snack(dialogContext, '卡密已复制');
                  }
                },
                child: const Text('复制卡密'),
              ),
              TextButton(
                key: const Key('agentOpenCardResultCloseButton'),
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('关闭'),
              ),
            ],
          ),
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      if (e.statusCode != null && e.statusCode! >= 400 && e.statusCode! < 500) {
        _pendingKey = null;
        _pendingRequestId = null;
      }
      _snack(context, e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _snack(context, '开卡失败，请稍后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = _selectedPlan;
    final qty = _quantity;
    final total = plan == null ? 0 : plan.agentPriceCents * qty;
    return Container(
      key: const Key('agentOpenCardCard'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.credit_card, color: _kAccent, size: 18),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  '开卡（余额拿货）',
                  style: TextStyle(
                    color: _kTextPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '余额 ${formatYuanFromCents(widget.balanceCents)}',
                key: const Key('agentOpenCardBalance'),
                style: const TextStyle(
                  color: Color(0xFFB57A00),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          const Text(
            '用代理余额按拿货价开卡，生成的卡密进入您的卡池；复制/导出卡密后填到您自己的星链小铺店铺销售。',
            style: TextStyle(color: _kTextSecondary, fontSize: 11),
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (_error.isNotEmpty)
            Row(
              children: [
                Expanded(
                  child: Text(
                    _error,
                    style: const TextStyle(color: _kTextSecondary, fontSize: 11),
                  ),
                ),
                TextButton(
                  key: const Key('agentOpenCardRetryButton'),
                  onPressed: _loadPlans,
                  child: const Text('重试'),
                ),
              ],
            )
          else if (_plans.isEmpty)
            const Text(
              '暂无可开卡的套餐',
              style: TextStyle(color: _kTextSecondary, fontSize: 12),
            )
          else ...[
            Row(
              key: const Key('agentOpenCardPlansRow'),
              children: [
                for (var i = 0; i < _plans.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: ChoiceChip(
                      key: Key('agentOpenPlan_${_plans[i].id}'),
                      showCheckmark: false,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      labelPadding: EdgeInsets.zero,
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${_plans[i].name} ${formatYuanFromCents(_plans[i].agentPriceCents)}',
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      selected: _plans[i].id == plan?.id,
                      onSelected: (_) =>
                          setState(() => _selectedPlanId = _plans[i].id),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Text(
                  '数量',
                  style: TextStyle(color: _kTextSecondary, fontSize: 12),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 80,
                  child: TextField(
                    key: const Key('agentOpenQtyField'),
                    controller: _qtyCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(3),
                    ],
                    style: const TextStyle(fontSize: 13),
                    decoration: const InputDecoration(isDense: true),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '拿货价 ${formatYuanFromCents(plan?.agentPriceCents ?? 0)} × $qty = ${formatYuanFromCents(total)}',
                    key: const Key('agentOpenCardTotal'),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: _kTextPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              key: const Key('agentOpenCardButton'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kAccent,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 40),
              ),
              onPressed: _submitting ? null : _submit,
              child: Text(_submitting ? '开卡中…' : '确认开卡'),
            ),
          ],
        ],
      ),
    );
  }
}

/// 金牌代理「我的卡池」面板：展示未售/已售卡密、买家会员、所属代理、金额、时间；
/// 支持复制未售卡密和导出明细 CSV。
class AgentCardPoolPanel extends StatefulWidget {
  const AgentCardPoolPanel({
    super.key,
    required this.service,
    required this.token,
  });

  final AgentService service;
  final String token;

  @override
  State<AgentCardPoolPanel> createState() => _AgentCardPoolPanelState();
}

class _AgentCardPoolPanelState extends State<AgentCardPoolPanel> {
  static const List<(String, String)> _cardTypes = [
    ('DAILY', '天卡'),
    ('WEEKLY', '周卡'),
    ('MONTHLY', '月卡'),
    ('QUARTERLY', '季卡'),
    ('YEARLY', '年卡'),
  ];

  String _status = 'all';
  String _cardType = '';
  AgentCardPool _pool = const AgentCardPool();
  bool _loading = true;
  bool _busy = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({String? status, String? cardType}) async {
    if (status != null) _status = status;
    if (cardType != null) _cardType = cardType;
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final pool = await widget.service.fetchCards(
        token: widget.token,
        status: _status,
        cardType: _cardType,
        pageSize: 200,
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _pool = pool;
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
        _error = '加载卡池失败';
      });
    }
  }

  Future<List<AgentCardItem>> _fetchAllCards(String status) async {
    final all = <AgentCardItem>[];
    for (var page = 1; page <= 20; page++) {
      final pool = await widget.service.fetchCards(
        token: widget.token,
        status: status,
        cardType: _cardType,
        page: page,
        pageSize: 200,
      );
      all.addAll(pool.items);
      if (pool.items.length < 200) break;
    }
    return all;
  }

  Future<void> _copyUnused() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final items = await _fetchAllCards('unused');
      final codes = items
          .where((c) => !c.used && !c.revoked)
          .map((c) => c.code)
          .toList();
      await Clipboard.setData(ClipboardData(text: codes.join('\n')));
      if (!mounted) return;
      _snack(
        context,
        codes.isEmpty ? '暂无未售卡密' : '已复制 ${codes.length} 张未售卡密，可粘贴到星链小铺',
      );
    } on ApiException catch (e) {
      if (mounted) _snack(context, e.message);
    } catch (_) {
      if (mounted) _snack(context, '复制失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _csvCell(String value) {
    if (value.contains(',') || value.contains('"') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  Future<void> _exportCsv() async {
    List<AgentCardItem> items = _pool.items;
    try {
      items = await _fetchAllCards('all');
    } catch (_) {
      items = _pool.items;
    }
    final rows = <String>[
      '卡密,天数,状态,买家会员,买家手机号,所属代理,金额(元),卖出时间,开卡时间',
      for (final c in items)
        [
          c.code,
          '${c.days}',
          c.used ? '已售' : '未售',
          c.buyerNickname,
          c.buyerPhone,
          c.usedAgentNickname,
          (c.usedPriceCents / 100).toStringAsFixed(2),
          c.usedAt ?? '',
          c.createdAt ?? '',
        ].map(_csvCell).join(','),
    ];
    await Clipboard.setData(ClipboardData(text: rows.join('\n')));
    if (!mounted) return;
    _snack(context, '已复制卡密明细（CSV），可粘贴到表格/记事本');
  }

  Widget _filterChip(String value, String label, int count) {
    final selected = _status == value;
    return GestureDetector(
      key: Key('agentCardFilter_$value'),
      onTap: () => _load(status: value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFEDE9FF) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? _kAccent : _kBorder),
        ),
        child: Text(
          '$label ($count)',
          style: TextStyle(
            color: selected ? _kAccent : _kTextPrimary,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _typeChip(String type, String label) {
    final selected = _cardType == type;
    return Expanded(
      child: GestureDetector(
        key: Key('agentCardTypeFilter_$type'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _load(cardType: selected ? '' : type),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(vertical: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFEDE9FF) : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: selected ? _kAccent : _kBorder),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? _kAccent : _kTextPrimary,
              fontSize: 11,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  String _emptyText() {
    String? typeLabel;
    for (final (type, label) in _cardTypes) {
      if (type == _cardType) {
        typeLabel = label;
        break;
      }
    }
    final statusLabel = switch (_status) {
      'unused' => '未售',
      'used' => '已售',
      _ => '',
    };
    if (typeLabel == null || typeLabel.isEmpty) {
      return statusLabel.isEmpty
          ? '暂无卡密，请先在上方开卡'
          : '暂无$statusLabel卡密';
    }
    if (statusLabel.isEmpty) return '暂无$typeLabel';
    return '暂无$statusLabel$typeLabel';
  }

  Widget _cardItem(AgentCardItem card, int index) {
    final used = card.used;
    return Container(
      key: Key('agentPoolCard_$index'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _kPageBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  card.code,
                  style: const TextStyle(
                    color: _kTextPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: used
                      ? const Color(0xFFE9F9F1)
                      : const Color(0xFFEFEAFF),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  used ? '已售' : '未售',
                  style: TextStyle(
                    color: used
                        ? const Color(0xFF0E9F6E)
                        : _kAccent,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                key: Key('agentPoolCopy_${card.code}'),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                tooltip: '复制卡密',
                icon: const Icon(Icons.copy, size: 14, color: _kTextSecondary),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: card.code));
                  if (mounted) _snack(context, '卡密已复制');
                },
              ),
            ],
          ),
          Text(
            '${card.days}天${card.cardTypeLabel.isEmpty ? '' : ' · ${card.cardTypeLabel}'} · 开卡 ${card.createdAt ?? '—'}',
            style: const TextStyle(color: _kTextSecondary, fontSize: 10.5),
          ),
          if (used) ...[
            const SizedBox(height: 4),
            Text(
              '买家会员：${card.buyerNickname.isEmpty ? '—' : card.buyerNickname}'
              '${card.buyerPhone.isEmpty ? '' : '（${card.buyerPhone}）'}',
              style: const TextStyle(color: _kTextPrimary, fontSize: 11),
            ),
            const SizedBox(height: 2),
            Text(
              '所属代理：${card.usedAgentNickname.isEmpty ? '—' : card.usedAgentNickname}'
              ' · 金额 ${formatYuanFromCents(card.usedPriceCents)}'
              ' · 卖出 ${card.usedAt ?? '—'}',
              style: const TextStyle(color: _kTextSecondary, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stats = _pool.stats;
    return Container(
      key: const Key('agentCardPoolCard'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.inventory_2_outlined, color: _kAccent, size: 18),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  '我的卡池',
                  style: TextStyle(
                    color: _kTextPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '共 ${stats.total} · 未售 ${stats.unused} · 已售 ${stats.used}',
                key: const Key('agentCardPoolStats'),
                style: const TextStyle(color: _kTextSecondary, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _filterChip('all', '全部', stats.total),
              _filterChip('unused', '未售', stats.unused),
              _filterChip('used', '已售', stats.used),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            key: const Key('agentCardTypeFilterRow'),
            children: [
              for (final (type, label) in _cardTypes) _typeChip(type, label),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('agentCardCopyUnusedButton'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _kAccent,
                    side: const BorderSide(color: _kAccent),
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  onPressed: _busy ? null : _copyUnused,
                  child: const Text('复制未售卡密', style: TextStyle(fontSize: 12)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  key: const Key('agentCardExportButton'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _kAccent,
                    side: const BorderSide(color: _kAccent),
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  onPressed: _pool.items.isEmpty ? null : _exportCsv,
                  child: const Text('导出明细(CSV)', style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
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
                    style: const TextStyle(color: _kTextSecondary, fontSize: 11),
                  ),
                ),
                TextButton(
                  key: const Key('agentCardPoolRetryButton'),
                  onPressed: _load,
                  child: const Text('重试'),
                ),
              ],
            )
          else if (_pool.items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                _emptyText(),
                key: const Key('agentCardPoolEmptyText'),
                style: const TextStyle(color: _kTextSecondary, fontSize: 12),
              ),
            )
          else
            for (var i = 0; i < _pool.items.length; i++)
              _cardItem(_pool.items[i], i),
        ],
      ),
    );
  }
}
