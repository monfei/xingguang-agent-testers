import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../services/agent_service.dart';
import '../../core/money_format.dart';

/// 代理申请提现 + 我的提现记录。
Future<void> showAgentWithdrawSheet(
  BuildContext context, {
  required AgentService service,
  required String token,
  required VoidCallback onChanged,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _AgentWithdrawSheet(
      service: service,
      token: token,
      onChanged: onChanged,
    ),
  );
}

class _AgentWithdrawSheet extends StatefulWidget {
  const _AgentWithdrawSheet({
    required this.service,
    required this.token,
    required this.onChanged,
  });

  final AgentService service;
  final String token;
  final VoidCallback onChanged;

  @override
  State<_AgentWithdrawSheet> createState() => _AgentWithdrawSheetState();
}

class _AgentWithdrawSheetState extends State<_AgentWithdrawSheet> {
  static const Color _textPrimary = Color(0xFF16161F);
  static const Color _textSecondary = Color(0xFF8A8A99);
  static const Color _border = Color(0xFFECECF2);
  static const Color _accent = Color(0xFF6C4DF6);
  static const Color _pageBg = Color(0xFFF6F6FA);

  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _accountCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();
  String _accountType = 'wechat';
  int _balanceCents = 0;
  bool _loading = true;
  bool _submitting = false;
  String _error = '';
  List<WithdrawalRecord> _records = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _accountCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final me = await widget.service.fetchMe(token: widget.token);
      final result = await widget.service.fetchWithdrawals(token: widget.token);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _balanceCents = me.balanceCents;
        _records = result;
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
        _error = '加载失败，请稍后重试';
      });
    }
  }

  int? _parseYuanToCents(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    final value = double.tryParse(text);
    if (value == null || value <= 0) return null;
    return (value * 100).round();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final amountCents = _parseYuanToCents(_amountCtrl.text);
    if (amountCents == null || amountCents < 100) {
      _snack('请输入正确的提现金额（最低 ¥1）');
      return;
    }
    if (amountCents > _balanceCents) {
      _snack('提现金额不能超过可用余额');
      return;
    }
    final accountNo = _accountCtrl.text.trim();
    if (accountNo.length < 2) {
      _snack('请填写收款账号/微信号');
      return;
    }
    setState(() => _submitting = true);
    try {
      final result = await widget.service.requestWithdrawal(
        token: widget.token,
        amountCents: amountCents,
        accountType: _accountType,
        accountNo: accountNo,
        accountName: _nameCtrl.text.trim(),
        requestId: 'wd-${DateTime.now().microsecondsSinceEpoch}',
      );
      if (!mounted) return;
      _amountCtrl.clear();
      setState(() {
        _submitting = false;
        _balanceCents = result.balanceCents;
      });
      _snack('提现申请已提交，等待后台审核');
      widget.onChanged();
      await _reloadRecords();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _snack(e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _snack('提现申请失败，请稍后重试');
    }
  }

  Future<void> _reloadRecords() async {
    try {
      final items = await widget.service.fetchWithdrawals(token: widget.token);
      if (mounted) setState(() => _records = items);
    } catch (_) {
      // 忽略刷新失败。
    }
  }

  Color _statusColor(String status) => switch (status) {
        'approved' => const Color(0xFF0E9F6E),
        'rejected' => const Color(0xFFD92D20),
        _ => const Color(0xFFB57A00),
      };

  Widget _typeChip(String key, String label) {
    final selected = _accountType == key;
    return ChoiceChip(
      key: Key('agentWithdrawType_$key'),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      onSelected: (_) => setState(() => _accountType = key),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.8,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
                child: Row(
                  children: [
                    const Text(
                      '申请提现',
                      style: TextStyle(
                        color: _textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      key: const Key('agentWithdrawCloseButton'),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, color: _textSecondary),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: _border),
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : _error.isNotEmpty
                        ? Center(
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
                                  onPressed: _load,
                                  child: const Text('重试'),
                                ),
                              ],
                            ),
                          )
                        : ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              Text(
                                '可用余额：${formatYuanFromCents(_balanceCents)}',
                                key: const Key('agentWithdrawBalance'),
                                style: const TextStyle(
                                  color: Color(0xFFB57A00),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                key: const Key('agentWithdrawAmountField'),
                                controller: _amountCtrl,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: const InputDecoration(
                                  labelText: '提现金额（元）',
                                  hintText: '最低 ¥1',
                                  isDense: true,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  const Text(
                                    '收款方式',
                                    style: TextStyle(
                                      color: _textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _typeChip('wechat', '微信'),
                                  const SizedBox(width: 6),
                                  _typeChip('alipay', '支付宝'),
                                  const SizedBox(width: 6),
                                  _typeChip('bank', '银行卡'),
                                ],
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                key: const Key('agentWithdrawAccountField'),
                                controller: _accountCtrl,
                                decoration: const InputDecoration(
                                  labelText: '收款账号 / 微信号',
                                  isDense: true,
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                key: const Key('agentWithdrawNameField'),
                                controller: _nameCtrl,
                                decoration: const InputDecoration(
                                  labelText: '收款人姓名（选填）',
                                  isDense: true,
                                ),
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  key: const Key('agentWithdrawSubmitButton'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _accent,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size.fromHeight(44),
                                  ),
                                  onPressed: _submitting ? null : _submit,
                                  child: const Text('提交提现申请'),
                                ),
                              ),
                              const SizedBox(height: 18),
                              const Text(
                                '我的提现记录',
                                style: TextStyle(
                                  color: _textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              if (_records.isEmpty)
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: _pageBg,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: _border),
                                  ),
                                  child: const Center(
                                    child: Text(
                                      '暂无提现记录',
                                      style: TextStyle(
                                        color: _textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                for (final r in _records)
                                  Container(
                                    key: Key('agentWithdrawalRow_${r.id}'),
                                    margin: const EdgeInsets.only(bottom: 8),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: _pageBg,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: _border),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              formatYuanFromCents(r.amountCents),
                                              style: const TextStyle(
                                                color: _textPrimary,
                                                fontSize: 15,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              r.statusLabel,
                                              style: TextStyle(
                                                color: _statusColor(r.status),
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const Spacer(),
                                            Text(
                                              r.createdAt,
                                              style: const TextStyle(
                                                color: _textSecondary,
                                                fontSize: 10,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${r.accountTypeLabel}：${r.accountNo}${r.accountName.isEmpty ? '' : '（${r.accountName}）'}',
                                          style: const TextStyle(
                                            color: _textSecondary,
                                            fontSize: 11,
                                          ),
                                        ),
                                        if (r.adminNote.isNotEmpty) ...[
                                          const SizedBox(height: 3),
                                          Text(
                                            '后台备注：${r.adminNote}',
                                            style: const TextStyle(
                                              color: _textPrimary,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                            ],
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
