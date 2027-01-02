import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/date_format.dart';
import '../core/money_format.dart';
import '../services/agent_extra_models.dart';
import '../services/agent_service.dart';
import '../widgets/blocked_page.dart';
import '../services/benefits_service.dart';
import '../services/chat_service.dart';
import '../services/media_service.dart';
import '../state/session_controller.dart';
import '../widgets/agent/agent_gold_cards.dart';
import '../widgets/agent/agent_gold_team.dart';
import '../widgets/agent/agent_light_theme.dart';
import '../widgets/agent/agent_qr_card.dart';
import '../widgets/agent/agent_sale_prices_card.dart';
import '../widgets/agent/agent_stats_sheet.dart';
import '../widgets/console/console_media.dart';
import 'chat_page.dart';

/// 底部栏「代理」页（白底黑字）。
/// - 非代理：申请成为代理入口（联系客服）；
/// - 已是代理：等级/余额/邀请码、我的客户（客户会话 + 未读 + 给客户开通会员）、余额明细。
class AgentPage extends StatefulWidget {
  const AgentPage({super.key, this.isActive = true});

  /// 代理 Tab 是否当前可见；不可见时暂停 15 秒轮询，减少后台请求与耗电。
  final bool isActive;

  @override
  State<AgentPage> createState() => _AgentPageState();
}

class _AgentPageState extends State<AgentPage> {
  static const Color _pageBg = Color(0xFFF6F6FA);
  static const Color _textPrimary = Color(0xFF16161F);
  static const Color _textSecondary = Color(0xFF8A8A99);
  static const Color _border = Color(0xFFECECF2);
  static const Color _accent = Color(0xFF6C4DF6);

  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  AgentMe? _me;
  List<AgentCustomer> _customers = const [];
  List<AgentShopLink> _shopLinks = const [];
  final Map<String, String> _pendingRechargeRequests = {};
  String _inviteCode = '';
  int _inviteCount = 0;
  String _partnerQrUrl = '';
  bool _loading = true;
  String _error = '';
  Timer? _pollTimer;
  bool _polling = false;
  bool _uploadingQr = false;
  bool _completionPromptShown = false;
  bool _checkingShop = false;
  int _poolRefreshTick = 0;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.isActive) _startPolling();
  }

  void _startPolling() {
    _pollTimer ??= Timer.periodic(const Duration(seconds: 15), (_) {
      _pollSilently();
    });
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  @override
  void didUpdateWidget(covariant AgentPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive == widget.isActive) return;
    if (widget.isActive) {
      _load(silent: true);
      _startPolling();
    } else {
      _stopPolling();
    }
  }

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }

  Future<void> _pollSilently() async {
    if (!mounted || _polling || _loading || _me?.isAgent != true) return;
    final token = _session.token;
    if (token == null) return;
    _polling = true;
    try {
      final me = await _service.fetchMe(token: token);
      if (!mounted) return;
      if (!me.isAgent) {
        setState(() {
          _me = me;
          _customers = const [];
          _shopLinks = const [];
        });
        return;
      }
      final chats = await _service.fetchChats(token: token);
      if (!mounted) return;
      setState(() {
        _me = me;
        _customers = chats.items;
      });
    } catch (_) {
      // 轮询失败忽略，下次再试。
    } finally {
      _polling = false;
    }
  }

  AgentService get _service => context.read<AgentService>();
  SessionController get _session => context.read<SessionController>();

  Future<void> _load({bool silent = false}) async {
    final token = _session.token;
    if (token == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _me = null;
        });
      }
      return;
    }
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = '';
      });
    }
    try {
      final benefits = context.read<BenefitsService>();
      final me = await _service.fetchMe(token: token);
      List<AgentCustomer> customers = const [];
      List<AgentShopLink> shopLinks = _shopLinks;
      if (me.isAgent) {
        final chats = await _service.fetchChats(token: token);
        customers = chats.items;
        try {
          shopLinks = await _service.fetchShopProducts(token: token);
        } catch (_) {
          // 静默刷新失败时保留已展示的数据，避免页面闪成空状态。
        }
      }
      String inviteCode = _inviteCode;
      int inviteCount = _inviteCount;
      String partnerQr = _partnerQrUrl;
      if (!me.isAgent) {
        try {
          final data = await benefits.fetchInviteCode(token);
          inviteCode = '${data['inviteCode'] ?? ''}';
          inviteCount = (data['invitedCount'] as num?)?.toInt() ?? 0;
        } catch (_) {
          // 邀请码加载失败不阻塞代理页展示。
        }
        try {
          partnerQr = await benefits.partnerContactQr(token);
        } catch (_) {
          // 代理微信二维码加载失败保留原值。
        }
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '';
        _me = me;
        _customers = customers;
        _shopLinks = shopLinks;
        _inviteCode = inviteCode;
        _inviteCount = inviteCount;
        _partnerQrUrl = partnerQr;
      });
      _maybePromptProfileComplete();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'UNAUTHORIZED') {
        await _session.logout();
        return;
      }
      if (!silent) {
        setState(() {
          _loading = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _loading = false;
          _error = '加载失败，请稍后重试';
        });
      }
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    final messenger =
        _scaffoldMessengerKey.currentState ?? ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleError(Object error) async {
    if (!mounted) return;
    if (error is ApiException) {
      if (error.code == 'UNAUTHORIZED') {
        await _session.logout();
        return;
      }
      _snack(error.message);
      return;
    }
    _snack('请求失败，请稍后重试');
  }

  /// 申请成为代理：直接进入用户↔平台客服聊天窗口（后台 APP 客服可回复）。
  void _openContactChat() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const ChatPage(initialText: '我想申请成为代理'),
      ),
    );
  }

  static const String _downloadUrl = 'https://qunjitang.fun/down.html';

  String _shareTextForCode(String code) =>
      '【极光之恋】注册请填写邀请码：$code，下载：$_downloadUrl';

  Future<void> _copyShareTextForCode(String code) async {
    await Clipboard.setData(ClipboardData(text: _shareTextForCode(code)));
    if (!mounted) return;
    _snack('文案已复制');
  }

  void _maybePromptProfileComplete() {
    final me = _me;
    if (_completionPromptShown || me == null || !me.isAgent) return;
    if (me.profileComplete) return;
    _completionPromptShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final missing = me.missingItems;
      final lines = <String>[];
      if (missing.contains('dockCode') || (me.isGold && me.dockCode.isEmpty)) {
        lines.add('• 设置星链小铺总代对接码');
      }
      if (missing.contains('shopUrl') || me.shopUrl.isEmpty) {
        lines.add('• 填写星链小铺店铺链接');
      }
      if (missing.contains('productLinks') ||
          missing.contains('shopUrl') ||
          me.shopUrl.isEmpty) {
        lines.add('• 填写每个在售套餐的商品链接');
      }
      if (lines.isEmpty) {
        lines.add('• 完善店铺链接、商品链接${me.isGold ? '和总代对接码' : ''}');
      }
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          key: const Key('agentCompleteProfileDialog'),
          backgroundColor: Colors.white,
          title: const Text(
            '完善店铺信息',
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
              const Text(
                '您还未完全开通，请先完善以下信息：',
                style: TextStyle(color: _textPrimary, fontSize: 13),
              ),
              const SizedBox(height: 8),
              for (final line in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    line,
                    style: const TextStyle(color: _textSecondary, fontSize: 13),
                  ),
                ),
              const SizedBox(height: 8),
              const Text(
                '未完善前只做提示，不影响使用；用户购买时会自动回退上级金牌代理或平台链接。',
                style: TextStyle(color: _textSecondary, fontSize: 11),
              ),
            ],
          ),
          actions: [
            TextButton(
              key: const Key('agentCompleteProfileLaterButton'),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
    });
  }

  Future<void> _uploadWechatQr() async {
    if (_uploadingQr) return;
    final token = _session.token;
    if (token == null) return;
    final media = context.read<MediaService>();
    final chat = context.read<ChatService>();
    final path = await pickConsoleImage(context);
    if (path == null || !mounted) return;
    setState(() => _uploadingQr = true);
    try {
      final bytes = await media.readBytes(path);
      if (bytes.isEmpty) {
        _snack('图片为空');
        return;
      }
      if (bytes.length > 1500 * 1024) {
        _snack('微信码图片不能超过 1.5MB');
        return;
      }
      final url = await chat.uploadImage(
        token: token,
        base64Data: base64Encode(bytes),
      );
      final saved = await _service.updateContactQr(token: token, qrUrl: url);
      if (!mounted) return;
      setState(() {
        _me = _me?.copyWith(contactQrUrl: saved);
      });
      _snack('微信码已上传');
    } on ApiException catch (e) {
      await _handleError(e);
    } on MediaException catch (e) {
      if (mounted) _snack(e.message);
    } catch (_) {
      if (mounted) _snack('微信码上传失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _uploadingQr = false);
    }
  }

  void _onBalanceChanged(int balanceCents) {
    setState(() {
      _me = _me?.copyWith(balanceCents: balanceCents);
      _poolRefreshTick += 1;
    });
  }

  void _onDockCodeSaved(String code) {
    if (!mounted) return;
    setState(() {
      _me = _me?.copyWith(dockCode: code);
    });
    _load(silent: true);
  }

  Future<void> _checkShop() async {
    final token = _session.token;
    if (token == null || _checkingShop) return;
    setState(() => _checkingShop = true);
    try {
      final result = await _service.fetchShopCheck(token: token);
      if (!mounted) return;
      setState(() {
        _checkingShop = false;
      });
      if (!mounted) return;
      await _showShopCheckDialog(result);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _checkingShop = false);
      await _handleError(e);
    } catch (_) {
      if (!mounted) return;
      setState(() => _checkingShop = false);
      _snack('检查店铺商品失败，请稍后重试');
    }
  }

  Future<void> _showShopCheckDialog(AgentShopCheck check) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('agentShopCheckDialog'),
        backgroundColor: Colors.white,
        title: Text(
          check.hasOurProducts ? '店铺商品检查：已找到我们的商品' : '店铺商品检查',
          style: const TextStyle(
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
                if (!check.ok)
                  Text(
                    check.error == 'SHOP_URL_EMPTY'
                        ? '请先设置星链小铺店铺链接'
                        : check.error == 'SHOP_NOT_FOUND'
                        ? '未找到该星链小铺店铺'
                        : '检查失败，请稍后重试',
                    style: const TextStyle(
                      color: Color(0xFFD92D20),
                      fontSize: 12,
                    ),
                  )
                else ...[
                  Text(
                    '店铺 ${check.url}（${check.token}）共 ${check.productCount} 个商品；'
                    '${check.hasOurProducts ? '找到 ${check.ourProducts.length} 个我们的商品' : '未找到我们的商品，请先在星链小铺上架我们的商品'}',
                    key: const Key('agentShopCheckSummary'),
                    style: const TextStyle(color: _textPrimary, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  for (final p in check.products) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: p.isOurProduct
                            ? const Color(0xFFF3F0FF)
                            : _pageBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: p.isOurProduct ? _accent : _border,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  p.name,
                                  style: const TextStyle(
                                    color: _textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (p.isOurProduct)
                                const Text(
                                  '我们的商品',
                                  style: TextStyle(
                                    color: _accent,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '类型：${p.goodsType.isEmpty ? '—' : p.goodsType} · 价格：${formatYuanFromCents(p.priceCents)} · 库存：${p.stock} 张',
                            style: const TextStyle(
                              color: _textSecondary,
                              fontSize: 11,
                            ),
                          ),
                          Text(
                            '商品Key：${p.goodsKey} · 分类：${p.categoryName.isEmpty ? '—' : p.categoryName}',
                            style: const TextStyle(
                              color: _textSecondary,
                              fontSize: 10.5,
                            ),
                          ),
                          if (p.description.isNotEmpty)
                            Text(
                              '描述：${p.description}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _textSecondary,
                                fontSize: 10.5,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            key: const Key('agentShopCheckCloseButton'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Widget _buildShareCard({required String inviteCode}) {
    return Container(
      key: const Key('agentShareCard'),
      padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
      decoration: BoxDecoration(
        color: _pageBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '下载链接:$_downloadUrl',
                  key: Key('agentDownloadUrlText'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _textPrimary,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    const Text(
                      '我的邀请码:',
                      style: TextStyle(color: _textPrimary, fontSize: 12),
                    ),
                    SelectableText(
                      inviteCode,
                      key: const Key('agentInviteCodeText'),
                      style: const TextStyle(
                        color: _textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          OutlinedButton(
            key: const Key('agentCopyShareTextButton'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _accent,
              side: const BorderSide(color: _accent),
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 9),
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => _copyShareTextForCode(inviteCode),
            child: const Text('复制文案', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  ({String text, Color color}) _shopLinkStatus(AgentShopLink item) {
    // 代理自己没填商品链接时一律显示「未设置链接」：不能拿平台默认链接的
    // 库存/价格检查结果当成已设置，否则代理会误以为链接已经填好。
    if (item.url.isEmpty || !item.isCustom) {
      return (text: '未设置链接', color: _textSecondary);
    }
    final check = item.check;
    if (check == null) {
      return (text: '待检查库存和价格', color: _textSecondary);
    }
    if (check.stale) {
      return (text: '检查结果已过期，待重新检查', color: const Color(0xFFB57A00));
    }
    if (!check.available || check.stock <= 0) {
      final errorText = switch (check.error) {
        'CHECK_FAILED' => '检查失败，请稍后重试',
        'PRODUCT_NOT_FOUND' => '商品不存在',
        'PRODUCT_OFFLINE' => '商品已下架',
        'NOT_IN_SHOP_LIST' => '未在商铺上架',
        _ => '缺货',
      };
      return (text: errorText, color: const Color(0xFFD92D20));
    }
    if (!check.priceMatches) {
      return (
        text:
            '价格不一致（商品页 ${formatYuanFromCents(check.priceCents)}，本套餐售价 ${formatYuanFromCents(item.priceCents)}）',
        color: const Color(0xFFB57A00),
      );
    }
    return (
      text: '有库存 ${check.stock} 张 · 价格一致',
      color: const Color(0xFF0E9F6E),
    );
  }

  Future<void> _editShopProducts() async {
    final token = _session.token;
    if (token == null) return;
    if (_shopLinks.isEmpty) {
      _snack('暂无可设置的商品套餐');
      return;
    }
    final ctrls = <int, TextEditingController>{
      for (final item in _shopLinks)
        item.planId: TextEditingController(text: item.url),
    };
    String? error;
    final urlPattern = RegExp(
      r'^https://(www\.)?xingcenkj\.com/item/[A-Za-z0-9_-]+/?$',
      caseSensitive: false,
    );
    final saved = await showDialog<bool>(
      context: context,
      // 代理页在页面内部套了白底主题，showDialog 从 State.context 继承到的是
      // 全局深色主题：输入框会变成深色底 + 页面传入的深色字（黑底黑字看不见）。
      // 弹窗里再套一层代理页白底主题，输入框/文字/按钮统一浅色。
      builder: (dialogContext) => Theme(
        data: buildAgentLightTheme(),
        child: StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            backgroundColor: Colors.white,
            title: const Text(
              '设置商品链接',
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
                      '天卡/周卡/月卡/季卡/年卡对应星链小铺商品链接；服务器会定时检查库存和价格',
                      style: TextStyle(color: _textSecondary, fontSize: 11),
                    ),
                    const SizedBox(height: 8),
                    for (final item in _shopLinks) ...[
                      Text(
                        '${item.name}（${item.days}天 · 售价 ${formatYuanFromCents(item.priceCents)}）',
                        style: const TextStyle(
                          color: _textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      TextField(
                        key: Key('agentShopProductField_${item.planId}'),
                        controller: ctrls[item.planId],
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        style: const TextStyle(
                          color: _textPrimary,
                          fontSize: 12,
                        ),
                        decoration: const InputDecoration(
                          // 不显示平台默认链接：未填写时输入框应为空，避免代理误以为已填。
                          hintText: 'https://xingcenkj.com/item/...',
                          isDense: true,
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
                key: const Key('agentShopProductsSaveButton'),
                onPressed: () {
                  for (final item in _shopLinks) {
                    final value = (ctrls[item.planId]?.text ?? '').trim();
                    if (value.isNotEmpty && !urlPattern.hasMatch(value)) {
                      setDialogState(
                        () => error =
                            '${item.name}链接需为 https://xingcenkj.com/item/... 格式',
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
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      for (final ctrl in ctrls.values) {
        ctrl.dispose();
      }
    });
    if (saved != true || !mounted) return;
    final links = <int, String>{
      for (final item in _shopLinks)
        item.planId: (ctrls[item.planId]?.text ?? '').trim(),
    };
    try {
      final updated = await _service.updateShopProducts(
        token: token,
        links: links,
      );
      if (!mounted) return;
      setState(() => _shopLinks = updated);
      _snack('商品链接已保存，服务器将定时检查库存和价格');
      await _load(silent: true);
    } catch (e) {
      await _handleError(e);
    }
  }

  Future<void> _editShopUrl(AgentMe me) async {
    final token = _session.token;
    if (token == null) return;
    final ctrl = TextEditingController(text: me.shopUrl);
    String? error;
    final urlPattern = RegExp(
      r'^https://(www\.)?xingcenkj\.com/shop/[A-Za-z0-9_-]+/?$',
      caseSensitive: false,
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Theme(
        data: buildAgentLightTheme(),
        child: StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            backgroundColor: Colors.white,
            title: const Text(
              '设置商铺链接',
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
                const Text(
                  '在星链小铺开店并输入总代对接码对接后，填写您的店铺链接；您邀请的用户点击购买卡密时将跳转到该店铺',
                  style: TextStyle(color: _textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('agentShopUrlField'),
                  controller: ctrl,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  style: const TextStyle(color: _textPrimary, fontSize: 13),
                  decoration: const InputDecoration(
                    hintText: 'https://xingcenkj.com/shop/...',
                  ),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      error!,
                      style: const TextStyle(
                        color: Color(0xFFD92D20),
                        fontSize: 11,
                      ),
                    ),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('取消'),
              ),
              TextButton(
                key: const Key('agentShopUrlSaveButton'),
                onPressed: () {
                  final value = ctrl.text.trim();
                  if (value.length > 500 ||
                      (value.isNotEmpty && !urlPattern.hasMatch(value))) {
                    setDialogState(
                      () => error = '商铺链接需为 xingcenkj.com 店铺链接（https://xingcenkj.com/shop/...）',
                    );
                    return;
                  }
                  Navigator.of(dialogContext).pop(true);
                },
                child: const Text('保存'),
              ),
            ],
          ),
        ),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), ctrl.dispose);
    if (saved != true || !mounted) return;
    final value = ctrl.text.trim();
    try {
      await _service.updateShopUrl(token: token, shopUrl: value);
      if (!mounted) return;
      _snack('商铺链接已保存');
      await _load(silent: true);
    } catch (e) {
      await _handleError(e);
    }
  }

  Future<void> _openCustomerChat(AgentCustomer customer) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatPage(
          userId: customer.userId,
          agentMode: true,
          title: customer.nickname,
        ),
      ),
    );
    if (mounted) _load(silent: true);
  }

  Future<void> _showWallet() async {
    final token = _session.token;
    if (token == null) return;
    List<WalletTransaction> items = const [];
    String? error;
    try {
      final result = await _service.fetchWallet(token: token);
      items = result.items;
    } catch (e) {
      if (e is ApiException && e.code == 'UNAUTHORIZED') {
        await _session.logout();
        return;
      }
      error = e is ApiException ? e.message : '加载失败';
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.6,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
                child: Row(
                  children: [
                    const Text(
                      '余额明细',
                      style: TextStyle(
                        color: _textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      key: const Key('agentWalletCloseButton'),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, color: _textSecondary),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: _border),
              Expanded(
                child: error != null
                    ? Center(
                        child: Text(
                          error,
                          style: const TextStyle(
                            color: _textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      )
                    : items.isEmpty
                    ? const Center(
                        child: Text(
                          '暂无余额明细',
                          style: TextStyle(color: _textSecondary, fontSize: 13),
                        ),
                      )
                    : ListView.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, color: _border),
                        itemBuilder: (_, index) {
                          final tx = items[index];
                          final positive = tx.deltaCents >= 0;
                          return ListTile(
                            dense: true,
                            title: Text(
                              tx.note.isEmpty ? tx.kind : tx.note,
                              style: const TextStyle(
                                color: _textPrimary,
                                fontSize: 13,
                              ),
                            ),
                            subtitle: Text(
                              '${tx.createdAt} · 余额 ${formatYuanFromCents(tx.balanceAfterCents)}',
                              style: const TextStyle(
                                color: _textSecondary,
                                fontSize: 10,
                              ),
                            ),
                            trailing: Text(
                              positive
                                  ? '+${formatYuanFromCents(tx.deltaCents)}'
                                  : formatYuanFromCents(tx.deltaCents),
                              style: TextStyle(
                                color: positive
                                    ? const Color(0xFF0E9F6E)
                                    : const Color(0xFFD92D20),
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showRechargeSheet(AgentCustomer customer) async {
    final token = _session.token;
    if (token == null) return;
    List<AgentPlan> plans = const [];
    int balanceCents = _me?.balanceCents ?? 0;
    String? error;
    try {
      plans = await _service.fetchPlans(token: token);
    } catch (e) {
      if (e is ApiException && e.code == 'UNAUTHORIZED') {
        await _session.logout();
        return;
      }
      error = e is ApiException ? e.message : '加载套餐失败';
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '给 ${customer.nickname} 开通会员',
                            style: const TextStyle(
                              color: _textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const Key('agentRechargeCloseButton'),
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          icon: const Icon(Icons.close, color: _textSecondary),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Text(
                          '当前余额：${formatYuanFromCents(balanceCents)}',
                          key: const Key('agentRechargeBalance'),
                          style: const TextStyle(
                            color: Color(0xFFB57A00),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        error,
                        style: const TextStyle(
                          color: _textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    )
                  else if (plans.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        '暂无可开通的套餐',
                        style: TextStyle(color: _textSecondary, fontSize: 13),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: Column(
                        children: [
                          for (final plan in plans)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: _pageBg,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: _border),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${plan.name}（${plan.days}天）',
                                            style: const TextStyle(
                                              color: _textPrimary,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '代理价 ${formatYuanFromCents(plan.agentPriceCents)}',
                                            style: const TextStyle(
                                              color: Color(0xFFB57A00),
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    ElevatedButton(
                                      key: Key('agentRechargePlan_${plan.id}'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: _accent,
                                        foregroundColor: Colors.white,
                                        minimumSize: const Size(76, 36),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                      ),
                                      onPressed:
                                          balanceCents < plan.agentPriceCents
                                          ? null
                                          : () async {
                                              final confirmed = await showDialog<bool>(
                                                context: sheetContext,
                                                builder: (dialogContext) =>
                                                    AlertDialog(
                                                      backgroundColor:
                                                          Colors.white,
                                                      title: const Text(
                                                        '确认开通',
                                                        style: TextStyle(
                                                          color: _textPrimary,
                                                        ),
                                                      ),
                                                      content: Text(
                                                        '确认给 ${customer.nickname} 开通 ${plan.name}（${plan.days}天）？\n将扣除代理余额 ${formatYuanFromCents(plan.agentPriceCents)}',
                                                        style: const TextStyle(
                                                          color: _textPrimary,
                                                          fontSize: 13,
                                                        ),
                                                      ),
                                                      actions: [
                                                        TextButton(
                                                          onPressed: () =>
                                                              Navigator.of(
                                                                dialogContext,
                                                              ).pop(false),
                                                          child: const Text(
                                                            '取消',
                                                          ),
                                                        ),
                                                        TextButton(
                                                          key: const Key(
                                                            'agentRechargeConfirmButton',
                                                          ),
                                                          onPressed: () =>
                                                              Navigator.of(
                                                                dialogContext,
                                                              ).pop(true),
                                                          child: const Text(
                                                            '确认开通',
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                              );
                                              if (confirmed != true ||
                                                  !mounted) {
                                                return;
                                              }
                                              final requestKey =
                                                  '${customer.userId}:${plan.id}';
                                              try {
                                                final requestId =
                                                    _pendingRechargeRequests
                                                        .putIfAbsent(
                                                          requestKey,
                                                          () =>
                                                              'agent-${customer.userId}-${plan.id}-${DateTime.now().microsecondsSinceEpoch}',
                                                        );
                                                final result = await _service
                                                    .recharge(
                                                      token: token,
                                                      userId: customer.userId,
                                                      planId: plan.id,
                                                      requestId: requestId,
                                                    );
                                                _pendingRechargeRequests.remove(
                                                  requestKey,
                                                );
                                                if (!mounted) return;
                                                if (!sheetContext.mounted) {
                                                  return;
                                                }
                                                setSheetState(() {
                                                  balanceCents =
                                                      result.balanceCents;
                                                });
                                                _snack(
                                                  '已开通 ${result.planName}，客户到期时间：${result.expiresAt?.split('T').first ?? '—'}',
                                                );
                                                Navigator.of(sheetContext)
                                                    .pop();
                                                _load(silent: true);
                                              } catch (e) {
                                                if (e is ApiException &&
                                                    e.statusCode != null &&
                                                    e.statusCode! >= 400 &&
                                                    e.statusCode! < 500) {
                                                  _pendingRechargeRequests
                                                      .remove(requestKey);
                                                }
                                                await _handleError(e);
                                              }
                                            },
                                      child: const Text('开通'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildNotAgent() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFF0DCB0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.handshake_outlined, color: Color(0xFFB57A00)),
                  SizedBox(width: 8),
                  Text(
                    '代理',
                    style: TextStyle(
                      color: Color(0xFFB57A00),
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                '代理 / 金牌代理 · 仅代理价与返点不同',
                style: TextStyle(color: _textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 2),
              const Text(
                '平台直签 · 金牌代理可招代理 · 按自己直属用户消费结算',
                style: TextStyle(color: _textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  key: const Key('agentPartnerButton'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _accent,
                    side: const BorderSide(color: _accent),
                  ),
                  onPressed: _openContactChat,
                  child: const Text('申请成为代理 · 点击联系客服'),
                ),
              ),
            ],
          ),
        ),
        if (_inviteCode.isNotEmpty) ...[
          const SizedBox(height: 14),
          _buildShareCard(inviteCode: _inviteCode),
        ],
        const SizedBox(height: 14),
        _buildPartnerQrCard(),
      ],
    );
  }

  /// 非代理页展示上级代理/平台留下的微信二维码。
  Widget _buildPartnerQrCard() {
    final hasQr = _partnerQrUrl.isNotEmpty;
    return Container(
      key: const Key('partnerWechatQrCard'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.qr_code_2, color: _accent, size: 18),
              SizedBox(width: 6),
              Text(
                '代理微信二维码',
                style: TextStyle(
                  color: _textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            '微信扫码添加代理咨询',
            style: TextStyle(color: _textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 10),
          if (!hasQr)
            Container(
              key: const Key('partnerWechatQrPlaceholder'),
              height: 100,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _pageBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _border),
              ),
              child: const Text(
                '暂未设置代理微信二维码',
                style: TextStyle(color: _textSecondary, fontSize: 12),
              ),
            )
          else
            Center(
              child: GestureDetector(
                key: const Key('partnerWechatQrImage'),
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    backgroundColor: Colors.white,
                    title: const Text(
                      '代理微信二维码',
                      style: TextStyle(
                        color: _textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    content: SizedBox(
                      width: 260,
                      child: Image.network(
                        AgentQrCard.resolveQrUrl(_partnerQrUrl),
                        width: 250,
                        height: 250,
                        fit: BoxFit.contain,
                        loadingBuilder: (_, child, progress) =>
                            progress == null
                            ? child
                            : Container(
                                width: 250,
                                height: 250,
                                color: _pageBg,
                                alignment: Alignment.center,
                                child: const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: _accent,
                                  ),
                                ),
                              ),
                        errorBuilder: (_, _, _) => Container(
                          width: 250,
                          height: 250,
                          color: _pageBg,
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.broken_image_outlined,
                            color: _textSecondary,
                          ),
                        ),
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('关闭'),
                      ),
                    ],
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    AgentQrCard.resolveQrUrl(_partnerQrUrl),
                    width: 180,
                    height: 180,
                    fit: BoxFit.contain,
                    loadingBuilder: (_, child, progress) =>
                        progress == null
                        ? child
                        : Container(
                            width: 180,
                            height: 180,
                            color: _pageBg,
                            alignment: Alignment.center,
                            child: const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _accent,
                              ),
                            ),
                          ),
                    errorBuilder: (_, _, _) => Container(
                      width: 180,
                      height: 180,
                      color: _pageBg,
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.broken_image_outlined,
                        color: _textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAgent(AgentMe me) {
    final token = _session.token ?? '';
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _AgentLevelBadge(
                        level: me.level,
                        label: me.levelName.isEmpty ? '代理' : me.levelName,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '绑定客户 ${me.boundUsersCount} 人',
                        key: const Key('agentBoundUsersText'),
                        style: const TextStyle(
                          color: _textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Text(
                      '代理余额',
                      style: TextStyle(color: _textSecondary, fontSize: 13),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        formatYuanFromCents(me.balanceCents),
                        key: const Key('agentBalanceText'),
                        style: const TextStyle(
                          color: _textPrimary,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const Key('agentWalletButton'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 30),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: _showWallet,
                      child: const Text(
                        '余额明细',
                        style: TextStyle(color: _accent, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildShareCard(inviteCode: me.inviteCode),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AgentQrCard(
            qrUrl: me.contactQrUrl,
            uploading: _uploadingQr,
            onUpload: _uploadWechatQr,
          ),
          const SizedBox(height: 14),
          if (me.isGold) ...[
            AgentOpenCardPanel(
              service: _service,
              token: token,
              balanceCents: me.balanceCents,
              onBalanceChanged: _onBalanceChanged,
            ),
            const SizedBox(height: 14),
            AgentCardPoolPanel(
              key: ValueKey('agentCardPool_$_poolRefreshTick'),
              service: _service,
              token: token,
            ),
            const SizedBox(height: 14),
            AgentDockCodeCard(
              service: _service,
              token: token,
              dockCode: me.dockCode,
              onSaved: _onDockCodeSaved,
            ),
            const SizedBox(height: 14),
          ] else if (me.parentAgentId != null) ...[
            AgentParentDockCodeCard(
              parentNickname: me.parentNickname,
              dockCode: me.parentDockCode,
            ),
            const SizedBox(height: 14),
          ],
          AgentSalePricesCard(service: _service, token: token),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.storefront_outlined,
                      color: _accent,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        '我的商铺链接',
                        style: TextStyle(
                          color: _textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const Key('agentShopUrlButton'),
                      onPressed: () => _editShopUrl(me),
                      child: Text(
                        me.shopUrl.isEmpty ? '设置' : '修改',
                        style: const TextStyle(color: _accent, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  me.shopUrl.isEmpty ? '未设置' : me.shopUrl,
                  key: const Key('agentShopUrlText'),
                  style: TextStyle(
                    color: me.shopUrl.isEmpty ? _textSecondary : _textPrimary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  me.isGold
                      ? '在星链小铺开设自己的店铺并上架商品，将卡池导出的卡密填入店铺商品；填写您的店铺链接，您邀请的用户点击购买卡密时将跳转到该店铺'
                      : (me.parentAgentId != null
                            ? '在星链小铺开店并输入上级金牌代理的总代对接码对接后，填写您的店铺链接；您邀请的用户点击购买卡密时将跳转到该店铺'
                            : '在星链小铺开店并输入总代对接码对接后，填写您的店铺链接；您邀请的用户点击购买卡密时将跳转到该店铺'),
                  style: const TextStyle(color: _textSecondary, fontSize: 11),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        me.shopComplete
                            ? '店铺信息已完善'
                            : '店铺信息未完善（请填写店铺链接和全部套餐商品链接）',
                        key: const Key('agentShopCompleteStatus'),
                        style: TextStyle(
                          color: me.shopComplete
                              ? const Color(0xFF0E9F6E)
                              : const Color(0xFFB57A00),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const Key('agentShopCheckButton'),
                      onPressed: _checkingShop || me.shopUrl.isEmpty
                          ? null
                          : _checkShop,
                      child: Text(
                        _checkingShop ? '检查中…' : '检查店铺商品',
                        style: const TextStyle(color: _accent, fontSize: 11),
                      ),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Divider(height: 1, color: _border),
                ),
                Row(
                  children: [
                    const Icon(Icons.link_outlined, color: _accent, size: 18),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        '商品链接',
                        style: TextStyle(
                          color: _textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const Key('agentShopProductsButton'),
                      onPressed: _editShopProducts,
                      child: const Text(
                        '设置/修改',
                        style: TextStyle(color: _accent, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                if (_shopLinks.isEmpty)
                  const Text(
                    '暂无商品链接信息',
                    style: TextStyle(color: _textSecondary, fontSize: 11),
                  )
                else
                  for (final item in _shopLinks)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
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
                                _shopLinkStatus(item).text,
                                key: Key(
                                  'agentShopProductStatus_${item.planId}',
                                ),
                                style: TextStyle(
                                  color: _shopLinkStatus(item).color,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            // 只显示代理自己填写的商品链接；未填写就是「未设置」。
                            item.isCustom && item.url.isNotEmpty
                                ? item.url
                                : '未设置',
                            key: Key('agentShopProductUrl_${item.planId}'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (me.isGold) ...[
            AgentSubAgentsPanel(service: _service, token: token),
            const SizedBox(height: 14),
          ],
          AgentMembersPanel(
            key: ValueKey('agentMembers_$_poolRefreshTick'),
            service: _service,
            token: token,
          ),
          const SizedBox(height: 14),
          AgentStatsCard(service: _service, token: token),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: Row(
              children: [
                const Icon(Icons.campaign_outlined, color: _accent, size: 18),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    '客户消息（用户 + 代理 + 平台客服三方群聊）',
                    style: TextStyle(color: _textSecondary, fontSize: 12),
                  ),
                ),
                TextButton(
                  key: const Key('agentRefreshButton'),
                  onPressed: () => _load(silent: true),
                  child: const Text(
                    '刷新',
                    style: TextStyle(color: _accent, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 6),
            child: Text(
              '我的客户',
              style: TextStyle(
                color: _textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (_customers.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _border),
              ),
              child: const Center(
                child: Text(
                  '暂无绑定客户',
                  style: TextStyle(color: _textSecondary, fontSize: 12),
                ),
              ),
            )
          else
            for (final c in _customers)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  key: Key('agentCustomer_${c.userId}'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _border),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _openCustomerChat(c),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          c.nickname,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: _textPrimary,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        c.phone,
                                        style: const TextStyle(
                                          color: _textSecondary,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    c.svipExpiresAt != null
                                        ? 'SVIP到期：${c.svipExpiresAt!.split('T').first}'
                                        : '未开通 SVIP',
                                    style: TextStyle(
                                      color: c.svipExpiresAt != null
                                          ? const Color(0xFFB57A00)
                                          : _textSecondary,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (c.createdAt.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      '注册时间：${formatLocalDate(c.createdAt)}',
                                      key: Key(
                                        'agentCustomerCreatedAt_${c.userId}',
                                      ),
                                      style: const TextStyle(
                                        color: _textSecondary,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 3),
                                  Text(
                                    c.lastMessage.isEmpty
                                        ? '暂无消息'
                                        : c.lastMessage,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: _textSecondary,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Column(
                            children: [
                              if (_me?.isGold == true)
                                OutlinedButton(
                                  key: Key('agentCustomerRecharge_${c.userId}'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: _accent,
                                    side: const BorderSide(color: _accent),
                                    minimumSize: const Size(0, 34),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: () => _showRechargeSheet(c),
                                  child: const Text(
                                    '开通会员',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                              if (_me?.isGold == true)
                                const SizedBox(height: 6),
                              GestureDetector(
                                key: Key('agentCustomerChat_${c.userId}'),
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _openCustomerChat(c),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.chat_bubble_outline,
                                      size: 14,
                                      color: _accent,
                                    ),
                                    const SizedBox(width: 3),
                                    const Text(
                                      '聊天',
                                      style: TextStyle(
                                        color: _accent,
                                        fontSize: 12,
                                      ),
                                    ),
                                    if (c.unreadAgent > 0) ...[
                                      const SizedBox(width: 4),
                                      Container(
                                        key: Key(
                                          'agentCustomerUnread_${c.userId}',
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFD92D20),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Text(
                                          '${c.unreadAgent}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 9,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                    if (c.escalated) ...[
                                      const SizedBox(width: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFE8E8),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: const Text(
                                          '已转后台',
                                          style: TextStyle(
                                            color: Color(0xFFD92D20),
                                            fontSize: 9,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // iOS 白名单账号（服务端 hideTabs 含 agent）：整个代理页面不可访问。
    if (isTabBlocked(context, 'agent')) return const BlockedTabPage();
    // 代理页统一白底黑字（覆盖 App 全局深色主题对输入框/胶囊/弹窗的影响）。
    return Theme(
      data: buildAgentLightTheme(),
      child: ScaffoldMessenger(
        key: _scaffoldMessengerKey,
        child: Scaffold(
          backgroundColor: _pageBg,
          appBar: AppBar(
            backgroundColor: Colors.white,
            foregroundColor: _textPrimary,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: const Text(
              '代理',
              style: TextStyle(
                color: _textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            centerTitle: true,
          ),
          body: _loading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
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
                      const SizedBox(height: 10),
                      OutlinedButton(
                        key: const Key('agentRetryButton'),
                        onPressed: () => _load(),
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                )
              : (_me?.isAgent == true ? _buildAgent(_me!) : _buildNotAgent()),
        ),
      ),
    );
  }
}

class _AgentLevelBadge extends StatefulWidget {
  const _AgentLevelBadge({required this.level, required this.label});

  final int level;
  final String label;

  @override
  State<_AgentLevelBadge> createState() => _AgentLevelBadgeState();
}

class _AgentLevelBadgeState extends State<_AgentLevelBadge>
    with SingleTickerProviderStateMixin {
  AnimationController? _shine;

  bool get _isGold => widget.level >= 3 || widget.label.contains('金');
  bool get _isSilver =>
      !_isGold && (widget.level == 2 || widget.label.contains('银'));

  @override
  void initState() {
    super.initState();
    if (_isGold) {
      _shine = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1800),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _shine?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isGold = _isGold;
    final isSilver = _isSilver;
    final styleKey = isGold
        ? const Key('agentLevelBadge_gold')
        : isSilver
        ? const Key('agentLevelBadge_silver')
        : const Key('agentLevelBadge_bronze');
    final colors = isGold
        ? const [Color(0xFFFFE58A), Color(0xFFFFC107), Color(0xFFE09A00)]
        : isSilver
        ? const [Color(0xFFF7FAFF), Color(0xFFCBD6E5), Color(0xFF98A7BA)]
        : const [Color(0xFFECB888), Color(0xFFC77A3A), Color(0xFF8E5426)];
    final borderColor = isGold
        ? const Color(0xFFFFE9A6)
        : isSilver
        ? const Color(0xFFE8EEF6)
        : const Color(0xFFF1C39A);
    final glowColor = isGold
        ? const Color(0x66FFC107)
        : isSilver
        ? const Color(0x55B8C7DA)
        : const Color(0x44C77A3A);
    final textColor = isGold
        ? const Color(0xFF4A2E00)
        : isSilver
        ? const Color(0xFF2B3645)
        : Colors.white;
    final iconColor = isGold
        ? const Color(0xFF8A5A00)
        : isSilver
        ? const Color(0xFF5C6B7F)
        : const Color(0xFFFFE2C2);
    final icon = isGold
        ? Icons.emoji_events_rounded
        : isSilver
        ? Icons.workspace_premium_rounded
        : Icons.military_tech_rounded;

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: iconColor),
          const SizedBox(width: 4),
          Text(
            widget.label,
            key: const Key('agentLevelLabel'),
            style: TextStyle(
              color: textColor,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
              height: 1.15,
            ),
          ),
        ],
      ),
    );

    Widget body = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: isGold && _shine != null
          ? AnimatedBuilder(
              animation: _shine!,
              builder: (context, child) {
                return Stack(
                  children: [
                    child!,
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: LayoutBuilder(
                            builder: (_, constraints) {
                              final width = constraints.maxWidth;
                              final left = -32 + (width + 64) * _shine!.value;
                              return Stack(
                                children: [
                                  Positioned(
                                    left: left,
                                    top: -4,
                                    bottom: -4,
                                    width: 24,
                                    child: const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Colors.transparent,
                                            Color(0x99FFFFFF),
                                            Colors.transparent,
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
              child: content,
            )
          : content,
    );

    return Container(
      key: styleKey,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1.3),
        boxShadow: [
          BoxShadow(
            color: glowColor,
            blurRadius: isGold ? 10 : 6,
            spreadRadius: isGold ? 1 : 0,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(9), child: body),
    );
  }
}
