import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api_client.dart';
import '../../core/money_format.dart';
import '../../services/agent_extra_models.dart';
import '../../services/agent_service.dart';
import 'agent_price_utils.dart';

const Color _tPrimary = Color(0xFF16161F);
const Color _tSecondary = Color(0xFF8A8A99);
const Color _tBorder = Color(0xFFECECF2);
const Color _tPageBg = Color(0xFFF6F6FA);
const Color _tAccent = Color(0xFF6C4DF6);

void _showSnack(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// 金牌代理：设置自己的星链小铺总代对接码（下级代理可见）。
class AgentDockCodeCard extends StatefulWidget {
  const AgentDockCodeCard({
    super.key,
    required this.service,
    required this.token,
    required this.dockCode,
    this.onSaved,
  });

  final AgentService service;
  final String token;
  final String dockCode;
  final ValueChanged<String>? onSaved;

  @override
  State<AgentDockCodeCard> createState() => _AgentDockCodeCardState();
}

class _AgentDockCodeCardState extends State<AgentDockCodeCard> {
  late final TextEditingController _ctrl;
  String _savedCode = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _savedCode = widget.dockCode.trim();
    _ctrl = TextEditingController(text: _savedCode);
  }

  @override
  void didUpdateWidget(covariant AgentDockCodeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dockCode != widget.dockCode) {
      final code = widget.dockCode.trim();
      _savedCode = code;
      if (_ctrl.text != code) _ctrl.text = code;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final code = _ctrl.text.trim();
    if (!RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(code)) {
      _showSnack(context, '总代对接码需为 1-64 位字母、数字、下划线或横线');
      return;
    }
    setState(() => _saving = true);
    try {
      final saved = await widget.service.updateDockCode(
        token: widget.token,
        dockCode: code,
      );
      if (!mounted) return;
      final savedCode = saved.trim().isEmpty ? code : saved.trim();
      setState(() {
        _saving = false;
        _savedCode = savedCode;
        _ctrl.text = savedCode;
      });
      widget.onSaved?.call(savedCode);
      _showSnack(context, '总代对接码已保存');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showSnack(context, e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showSnack(context, '保存失败，请稍后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('agentDockCodeCard'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _tBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.link_outlined, color: _tAccent, size: 18),
              SizedBox(width: 6),
              Text(
                '我的星链小铺总代对接码',
                style: TextStyle(
                  color: _tPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            '填写您在星链小铺的总代对接码；您招的代理在代理页可以看到并复制此对接码，在星链小铺开店时输入即可对接您的店铺。',
            style: TextStyle(color: _tSecondary, fontSize: 11),
          ),
          if (_savedCode.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              key: const Key('agentDockCodeSavedView'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: _tPageBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _tBorder),
              ),
              child: Row(
                children: [
                  const Text(
                    '你的对接码：',
                    style: TextStyle(
                      color: _tSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Expanded(
                    child: SelectableText(
                      _savedCode,
                      key: const Key('agentDockCodeSavedText'),
                      style: const TextStyle(
                        color: _tPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  OutlinedButton(
                    key: const Key('agentDockCodeCopyButton'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _tAccent,
                      side: const BorderSide(color: _tAccent),
                      minimumSize: const Size(0, 30),
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: _savedCode));
                      if (context.mounted) {
                        _showSnack(context, '总代对接码已复制');
                      }
                    },
                    child: const Text('复制', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('agentDockCodeField'),
                  controller: _ctrl,
                  style: const TextStyle(color: _tPrimary, fontSize: 13),
                  decoration: const InputDecoration(
                    hintText: '请输入总代对接码',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                key: const Key('agentDockCodeSaveButton'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _tAccent,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(64, 38),
                ),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? '保存中…' : '保存'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 普通代理：查看/复制上级金牌代理的总代对接码。
class AgentParentDockCodeCard extends StatelessWidget {
  const AgentParentDockCodeCard({
    super.key,
    required this.parentNickname,
    required this.dockCode,
  });

  final String parentNickname;
  final String dockCode;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('agentParentDockCodeCard'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _tBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.link_outlined, color: _tAccent, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '上级金牌代理${parentNickname.isEmpty ? '' : '（$parentNickname）'}的总代对接码',
                  style: const TextStyle(
                    color: _tPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            '在星链小铺开店时输入此总代对接码对接上级金牌代理店铺，您的店铺商品将使用上级金牌代理的卡密。',
            style: TextStyle(color: _tSecondary, fontSize: 11),
          ),
          const SizedBox(height: 8),
          if (dockCode.isEmpty)
            const Text(
              '上级金牌代理尚未设置总代对接码，请联系上级金牌代理设置',
              style: TextStyle(color: _tSecondary, fontSize: 12),
            )
          else
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _tPageBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _tBorder),
                    ),
                    child: Row(
                      children: [
                        const Text(
                          '你的对接码：',
                          style: TextStyle(
                            color: _tSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Expanded(
                          child: SelectableText(
                            dockCode,
                            key: const Key('agentParentDockCodeText'),
                            style: const TextStyle(
                              color: _tPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  key: const Key('agentCopyParentDockCodeButton'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _tAccent,
                    side: const BorderSide(color: _tAccent),
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: dockCode));
                    if (context.mounted) _showSnack(context, '总代对接码已复制');
                  },
                  child: const Text('复制', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// 金牌代理：下级代理列表，可设置每个下级代理的拿货价（分套餐）。
class AgentSubAgentsPanel extends StatefulWidget {
  const AgentSubAgentsPanel({
    super.key,
    required this.service,
    required this.token,
  });

  final AgentService service;
  final String token;

  @override
  State<AgentSubAgentsPanel> createState() => _AgentSubAgentsPanelState();
}

class _AgentSubAgentsPanelState extends State<AgentSubAgentsPanel> {
  List<AgentSubAgent> _items = const [];
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final list = await widget.service.fetchSubAgents(token: widget.token);
      if (!mounted) return;
      setState(() {
        _loading = false;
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
        _error = '加载下级代理失败';
      });
    }
  }

  Future<void> _editCostPrices(AgentSubAgent sub) async {
    final ctrls = <int, TextEditingController>{
      for (final p in sub.prices)
        p.planId: TextEditingController(
          text: centsToYuanInput(p.overrideCostCents),
        ),
    };
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          title: Text(
            '设置下级拿货价（${sub.nickname}）',
            style: const TextStyle(
              color: _tPrimary,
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
                    '填写该下级代理的拿货价（元）；留空或填 0 使用默认（当前金牌代理拿货价）。',
                    style: TextStyle(color: _tSecondary, fontSize: 11),
                  ),
                  const SizedBox(height: 10),
                  for (final p in sub.prices) ...[
                    Text(
                      '${p.name}（${p.days}天）· 默认 ${formatYuanFromCents(p.defaultCostCents)}',
                      style: const TextStyle(
                        color: _tPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      key: Key('agentSubCostField_${sub.userId}_${p.planId}'),
                      controller: ctrls[p.planId],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: const TextStyle(color: _tPrimary, fontSize: 13),
                      decoration: InputDecoration(
                        hintText:
                            '默认 ${formatYuanFromCents(p.defaultCostCents)}',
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
              key: Key('agentSubCostSave_${sub.userId}'),
              onPressed: () {
                for (final p in sub.prices) {
                  final cents = parseYuanInputToCents(
                    ctrls[p.planId]?.text ?? '',
                  );
                  if (cents != null && cents < 0) {
                    setDialogState(() => error = '${p.name}拿货价格式不正确');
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
      for (final p in sub.prices)
        p.planId: parseYuanInputToCents(ctrls[p.planId]?.text ?? ''),
    };
    try {
      final updated = await widget.service.updateSubAgentCostPrices(
        token: widget.token,
        userId: sub.userId,
        prices: prices,
      );
      if (!mounted) return;
      setState(() {
        _items = [
          for (final item in _items)
            if (item.userId == sub.userId)
              AgentSubAgent(
                userId: item.userId,
                nickname: item.nickname,
                phone: item.phone,
                level: item.level,
                levelName: item.levelName,
                isActive: item.isActive,
                balanceCents: item.balanceCents,
                shopComplete: item.shopComplete,
                prices: updated,
              )
            else
              item,
        ];
      });
      _showSnack(context, '下级代理拿货价已保存');
    } on ApiException catch (e) {
      if (mounted) _showSnack(context, e.message);
    } catch (_) {
      if (mounted) _showSnack(context, '保存失败，请稍后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('agentSubAgentsCard'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _tBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.groups_outlined, color: _tAccent, size: 18),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  '我的下级代理',
                  style: TextStyle(
                    color: _tPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                key: const Key('agentSubAgentsRefreshButton'),
                onPressed: _load,
                child: const Text(
                  '刷新',
                  style: TextStyle(color: _tAccent, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          const Text(
            '下级代理由后台设置归属到您；可在这里查看并设置每个下级代理的拿货价。',
            style: TextStyle(color: _tSecondary, fontSize: 11),
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(8),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (_error.isNotEmpty)
            Text(
              _error,
              style: const TextStyle(color: _tSecondary, fontSize: 11),
            )
          else if (_items.isEmpty)
            const Text(
              '暂无下级代理',
              style: TextStyle(color: _tSecondary, fontSize: 12),
            )
          else
            for (final sub in _items)
              Container(
                key: Key('agentSubAgentCard_${sub.userId}'),
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _tPageBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _tBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${sub.nickname}（${sub.phone}）',
                            style: const TextStyle(
                              color: _tPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        OutlinedButton(
                          key: Key('agentSubAgentEditPrices_${sub.userId}'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _tAccent,
                            side: const BorderSide(color: _tAccent),
                            minimumSize: const Size(0, 30),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => _editCostPrices(sub),
                          child: const Text(
                            '设置拿货价',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${sub.isActive ? '有效代理' : '已停用/过期'} · 余额 ${formatYuanFromCents(sub.balanceCents)} · ${sub.shopComplete ? '店铺已完善' : '未完善店铺信息'}',
                      style: const TextStyle(color: _tSecondary, fontSize: 11),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final p in sub.prices)
                          Text(
                            '${p.name} ${formatYuanFromCents(p.effectiveCostCents)}${p.overrideCostCents > 0 ? '（自设）' : '（默认）'}',
                            style: const TextStyle(
                              color: _tPrimary,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

/// 会员记录：金牌代理可看到自己或下级代理开通的会员、所属代理、金额。
class AgentMembersPanel extends StatefulWidget {
  const AgentMembersPanel({
    super.key,
    required this.service,
    required this.token,
  });

  final AgentService service;
  final String token;

  @override
  State<AgentMembersPanel> createState() => _AgentMembersPanelState();
}

class _AgentMembersPanelState extends State<AgentMembersPanel> {
  AgentMembers _members = const AgentMembers();
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final data = await widget.service.fetchMembers(token: widget.token);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _members = data;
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
        _error = '加载会员记录失败';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('agentMembersCard'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _tBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.receipt_long_outlined, color: _tAccent, size: 18),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  '会员记录',
                  style: TextStyle(
                    color: _tPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                key: const Key('agentMembersRefreshButton'),
                onPressed: _load,
                child: const Text(
                  '刷新',
                  style: TextStyle(color: _tAccent, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          const Text(
            '显示自己或下级代理开通/卖出的会员：会员名、所属代理、金额。',
            style: TextStyle(color: _tSecondary, fontSize: 11),
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(8),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (_error.isNotEmpty)
            Text(
              _error,
              style: const TextStyle(color: _tSecondary, fontSize: 11),
            )
          else if (_members.items.isEmpty)
            const Text(
              '暂无会员记录',
              style: TextStyle(color: _tSecondary, fontSize: 12),
            )
          else ...[
            for (final summary in _members.byAgent)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '${summary.agentNickname.isEmpty ? '未知代理' : summary.agentNickname}：${summary.count} 个会员 · ${formatYuanFromCents(summary.amountCents)}',
                  style: const TextStyle(
                    color: _tPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(height: 4),
            for (final m in _members.items.take(100))
              Container(
                key: Key('agentMemberRecord_${m.id}'),
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _tPageBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _tBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${m.memberName.isEmpty ? '—' : m.memberName}'
                            '${m.memberPhone.isEmpty ? '' : '（${m.memberPhone}）'}',
                            style: const TextStyle(
                              color: _tPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          formatYuanFromCents(m.amountCents),
                          style: const TextStyle(
                            color: _tAccent,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${m.planName}${m.days > 0 ? '（${m.days}天）' : ''} · 所属代理：${m.agentNickname.isEmpty ? '—' : m.agentNickname} · ${m.createdAt}',
                      style: const TextStyle(color: _tSecondary, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
