import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/money_format.dart';
import '../../services/agent_service.dart';

/// 代理页内嵌业绩卡片：近 7/30 天开单数、开单金额、返点与每日趋势。
/// 原业绩报表弹窗内容直接放在代理页面“我的商铺链接”卡片下方。
class AgentStatsCard extends StatelessWidget {
  const AgentStatsCard({super.key, required this.service, required this.token});

  final AgentService service;
  final String token;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('agentStatsCard'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFECECF2)),
      ),
      child: _AgentStatsPanel(service: service, token: token),
    );
  }
}

class _AgentStatsPanel extends StatefulWidget {
  const _AgentStatsPanel({required this.service, required this.token});

  final AgentService service;
  final String token;

  @override
  State<_AgentStatsPanel> createState() => _AgentStatsPanelState();
}

class _AgentStatsPanelState extends State<_AgentStatsPanel> {
  static const Color _textPrimary = Color(0xFF16161F);
  static const Color _textSecondary = Color(0xFF8A8A99);
  static const Color _border = Color(0xFFECECF2);
  static const Color _accent = Color(0xFF6C4DF6);
  static const Color _pageBg = Color(0xFFF6F6FA);

  int _days = 30;
  AgentStats? _stats;
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({int? days}) async {
    if (days != null) _days = days;
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final stats = await widget.service.fetchStats(
        token: widget.token,
        days: _days,
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _stats = stats;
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

  Widget _summaryBox(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: _pageBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(color: _textSecondary, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chart(AgentStats stats) {
    final daily = stats.daily;
    var maxCents = 1;
    for (final d in daily) {
      if (d.salesCents > maxCents) maxCents = d.salesCents;
      if (d.rebateCents > maxCents) maxCents = d.rebateCents;
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
      decoration: BoxDecoration(
        color: _pageBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '近 $_days 天每日趋势（柱高=开单金额/返点）',
            style: const TextStyle(color: _textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 96,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < daily.length; i++)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: i == daily.length - 1 ? 0 : 2,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (daily[i].salesCents > 0 ||
                              daily[i].rebateCents > 0)
                            Container(
                              height: 4,
                              margin: const EdgeInsets.only(bottom: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0E9F6E),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          Container(
                            key: Key('agentStatsBar_$i'),
                            height: daily[i].salesCents > 0
                                ? 6 + 62 * (daily[i].salesCents / maxCents)
                                : 3,
                            decoration: BoxDecoration(
                              color: daily[i].salesCents > 0
                                  ? _accent
                                  : const Color(0xFFE3E3EC),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                daily.isEmpty ? '' : daily.first.date.substring(5),
                style: const TextStyle(color: _textSecondary, fontSize: 9),
              ),
              const Spacer(),
              Text(
                daily.isEmpty ? '' : daily.last.date.substring(5),
                style: const TextStyle(color: _textSecondary, fontSize: 9),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kv(String label, String value) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(color: _textSecondary, fontSize: 12),
        ),
        const Spacer(),
        Text(
          value,
          style: const TextStyle(
            color: _textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _buildBody(AgentStats? stats) {
    if (_loading) {
      return const SizedBox(
        height: 120,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (_error.isNotEmpty) {
      return SizedBox(
        height: 120,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error,
                style: const TextStyle(color: _textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                key: const Key('agentStatsRetryButton'),
                onPressed: () => _load(),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    }
    if (stats == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _summaryBox(
              '近$_days天开单数',
              '${stats.rangeSalesCount}',
              _textPrimary,
            ),
            const SizedBox(width: 8),
            _summaryBox(
              '近$_days天开单金额',
              formatYuanFromCents(stats.rangeSalesCents),
              _accent,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _summaryBox(
              '近$_days天返点',
              formatYuanFromCents(stats.rangeRebateCents),
              const Color(0xFFB57A00),
            ),
            const SizedBox(width: 8),
            _summaryBox(
              '绑定客户',
              '${stats.customersCount} 人',
              const Color(0xFF0E9F6E),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _chart(stats),
        const SizedBox(height: 14),
        const Text(
          '累计业绩',
          style: TextStyle(
            color: _textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _pageBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: Column(
            children: [
              _kv('累计售出单数', '${stats.allTimeSalesCount} 单'),
              const SizedBox(height: 6),
              _kv('累计开单金额', formatYuanFromCents(stats.allTimeSalesCents)),
              const SizedBox(height: 6),
              _kv('累计返点', formatYuanFromCents(stats.allTimeRebateCents)),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ChoiceChip(
              key: const Key('agentStatsRange_7'),
              label: const Text('近7天', style: TextStyle(fontSize: 12)),
              selected: _days == 7,
              onSelected: (_) => _load(days: 7),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              key: const Key('agentStatsRange_30'),
              label: const Text('近30天', style: TextStyle(fontSize: 12)),
              selected: _days == 30,
              onSelected: (_) => _load(days: 30),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Divider(height: 1, color: _border),
        const SizedBox(height: 10),
        _buildBody(_stats),
      ],
    );
  }
}
