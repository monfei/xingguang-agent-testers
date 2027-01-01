import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/app_config.dart';
import '../core/date_format.dart';
import '../core/theme.dart';
import '../core/validators.dart';
import '../services/app_update_service.dart';
import '../services/avatar_upload_helper.dart';
import '../services/profile_edit_helper.dart';
import '../services/benefits_service.dart';
import '../services/gift_controller.dart';
import '../state/room_controller.dart';
import '../state/session_controller.dart';
import '../widgets/room/avatar_view.dart';
import 'svip_page.dart';
import 'feedback_page.dart';
import 'recharge_page.dart';

class PersonalCenterPage extends StatelessWidget {
  const PersonalCenterPage({super.key});

  String _maskPhone(String phone) {
    if (phone.length != 11) return phone;
    return phone.replaceRange(3, 7, '****');
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _logout(BuildContext context) async {
    await context.read<SessionController>().logout();
    if (context.mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  Future<void> _handleUnauthorized(BuildContext context, ApiException e) async {
    if (e.code == 'UNAUTHORIZED') {
      await context.read<SessionController>().logout();
      if (context.mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
      return;
    }
    _snack(context, e.message);
  }

  void _syncRoomProfile(
    BuildContext context, {
    String? nickname,
    String? avatar,
  }) {
    try {
      final room = context.read<RoomController>();
      room.update(
        (s) => s.copyWith(
          me: s.me.copyWith(
            nickname: nickname ?? s.me.nickname,
            avatarPath: avatar ?? s.me.avatarPath,
          ),
        ),
      );
    } catch (_) {
      // 控制台状态同步失败不影响账号资料已保存。
    }
  }

  Future<void> _editNickname(BuildContext context) async {
    final session = context.read<SessionController>();
    final current = session.user?.nickname ?? '';
    final ctrl = TextEditingController(text: current);
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('修改用户名'),
        content: TextField(
          key: const Key('nicknameField'),
          controller: ctrl,
          maxLength: 24,
          autofocus: true,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: const InputDecoration(
            hintText: '请输入用户名（1-24 个字符）',
            counterText: '',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            key: const Key('saveNicknameButton'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (submitted != true || !context.mounted) return;
    final nickname = ctrl.text.trim();
    if (nickname.isEmpty || nickname.length > 24) {
      _snack(context, '用户名长度需为 1-24 个字符');
      return;
    }
    if (nickname == current) return;
    try {
      await session.updateProfile(nickname: nickname);
      if (!context.mounted) return;
      _syncRoomProfile(context, nickname: nickname);
      if (context.mounted) _snack(context, '用户名已更新');
    } on ApiException catch (e) {
      if (context.mounted) await _handleUnauthorized(context, e);
    } catch (_) {
      if (context.mounted) _snack(context, '用户名修改失败，请稍后重试');
    }
  }

  Future<void> _editAvatar(BuildContext context) async {
    final session = context.read<SessionController>();
    final token = session.token;
    if (token == null) return;
    final bytes = await pickAndCropAvatar(context);
    if (bytes == null || !context.mounted) return;
    try {
      final url = await uploadMyAvatarBytes(context, bytes);
      if (!context.mounted) return;
      _syncRoomProfile(context, avatar: url);
      if (context.mounted) _snack(context, '头像已更新');
    } on ApiException catch (e) {
      if (context.mounted) await _handleUnauthorized(context, e);
    } catch (_) {
      if (context.mounted) _snack(context, '头像上传失败，请稍后重试');
    }
  }

  Future<void> _editDiamonds(BuildContext context) async {
    final session = context.read<SessionController>();
    if (!session.isSvipActive) {
      _snack(context, '仅 SVIP 会员可修改钻石余额');
      return;
    }
    final controller = TextEditingController(
      text: '${session.user?.diamonds ?? 0}',
    );
    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('修改钻石余额'),
        content: TextField(
          key: const Key('diamondsField'),
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(hintText: '输入钻石数量（最大99999999）'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext)
                    .pop(int.tryParse(controller.text.trim())),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    if (!context.mounted) return;
    if (value < 0 || value > 99999999) {
      _snack(context, '请输入有效的钻石数量（0-99999999）');
      return;
    }
    final token = session.token;
    if (token == null) return;
    try {
      await context.read<BenefitsService>().setDiamonds(
        token: token,
        diamonds: value,
      );
      await session.applyDiamonds(value);
      await session.refreshUser();
      if (context.mounted) _snack(context, '钻石余额已更新');
    } on ApiException catch (e) {
      if (context.mounted) await _handleUnauthorized(context, e);
    } catch (_) {
      if (context.mounted) _snack(context, '修改失败，请稍后重试');
    }
  }

  Future<void> _redeemSvip(BuildContext context) async {
    final session = context.read<SessionController>();
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('兑换 SVIP 卡密'),
        content: TextField(
          key: const Key('svipCardField'),
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: '请输入 SVIP 卡密'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('兑换'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (code == null || code.isEmpty || !context.mounted) return;
    final token = session.token;
    if (token == null) return;
    try {
      final data = await context.read<BenefitsService>().verifySvipCard(
        token: token,
        code: code,
      );
      await session.refreshUser();
      if (context.mounted) {
        final days = data['days'];
        _snack(context, '兑换成功，SVIP 已延长 $days 天');
      }
    } on ApiException catch (e) {
      if (context.mounted) await _handleUnauthorized(context, e);
    } catch (_) {
      if (context.mounted) _snack(context, '兑换失败，请稍后重试');
    }
  }

  Future<void> _showInviteCode(BuildContext context) async {
    final token = context.read<SessionController>().token;
    if (token == null) return;
    // 请求期间显示加载指示，避免按钮看起来「点了没反应」。
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final data = await context.read<BenefitsService>().fetchInviteCode(token);
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: const Color(0xFF1E1D33),
          title: const Text('我的邀请码'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableText(
                '${data['inviteCode'] ?? ''}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 4,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '已邀请 ${data['invitedCount'] ?? 0} 人',
                style: const TextStyle(color: Color(0xFF9A9AB5), fontSize: 12),
              ),
              if (data['isAgent'] == false) ...[
                const SizedBox(height: 4),
                const Text(
                  '升级代理后邀请好友可获得返点',
                  style: TextStyle(color: Color(0xFF9A9AB5), fontSize: 10),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('关闭'),
            ),
          ],
        ),
      );
    } on ApiException catch (e) {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        await _handleUnauthorized(context, e);
      }
    } catch (_) {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        _snack(context, '获取邀请码失败，请稍后重试');
      }
    }
  }

  Future<void> _refreshAccount(BuildContext context) async {
    final session = context.read<SessionController>();
    try {
      await session.refreshUser();
      if (context.mounted) _snack(context, '账号信息已刷新');
    } on ApiException catch (e) {
      if (context.mounted) {
        if (e.code == 'UNAUTHORIZED') {
          await _handleUnauthorized(context, e);
        } else {
          _snack(context, '请稍后在个人中心刷新查看');
        }
      }
    } catch (_) {
      if (context.mounted) _snack(context, '账号信息暂未刷新');
    }
  }

  /// 相对路径（如 /api/chat/uploads/x.jpg）补全为服务器地址。
  static String _resolveLinkUrl(String url) =>
      url.startsWith('http') ? url : '${AppConfig.apiBaseUrl}$url';

  /// 链接是否指向图片（忽略 ?query 与大小写）。
  static bool _isImageLink(String url) {
    final path = (Uri.tryParse(url)?.path ?? url).toLowerCase();
    return path.endsWith('.png') ||
        path.endsWith('.jpg') ||
        path.endsWith('.jpeg') ||
        path.endsWith('.webp');
  }

  Future<void> _copyLink(BuildContext context, String title, String url) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isImageLink(url))
              Image.network(
                _resolveLinkUrl(url),
                key: const Key('copyLinkImage'),
                height: 160,
                fit: BoxFit.contain,
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : const SizedBox(
                        height: 160,
                        width: 160,
                        child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                errorBuilder: (_, _, _) => const SizedBox(
                  height: 120,
                  child: Center(
                    child: Text(
                      '二维码加载失败，请稍后重试或复制下方地址',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ),
            SelectableText(url, style: const TextStyle(fontSize: 12)),
          ],
        ),
        actions: [
          TextButton(
            key: const Key('openPurchaseLinkButton'),
            onPressed: () async {
              final opened =
                  await const AppUpdateService().openDownloadPage(url);
              if (!dialogContext.mounted) return;
              if (opened) {
                Navigator.of(dialogContext).pop();
                if (context.mounted) _snack(context, '已打开购买页面');
              } else if (context.mounted) {
                _snack(context, '浏览器未能打开，请复制链接到浏览器访问');
              }
            },
            child: const Text('打开链接'),
          ),
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: url));
              if (dialogContext.mounted) Navigator.of(dialogContext).pop();
              if (context.mounted) _snack(context, '链接已复制');
            },
            child: const Text('复制'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _purchaseCard(BuildContext context) async {
    final token = context.read<SessionController>().token;
    if (token == null) return;
    try {
      final url = await context.read<BenefitsService>().purchaseRedirectUrl(
        token,
      );
      if (!context.mounted) return;
      if (url.isEmpty) {
        _snack(context, '未配置购买链接，请联系管理员');
        return;
      }
      final opened = await const AppUpdateService().openDownloadPage(url);
      if (!context.mounted) return;
      if (opened) {
        _snack(context, '已打开购买页面');
        return;
      }
      await _copyLink(context, '点击购买卡密', url);
    } on ApiException catch (e) {
      if (context.mounted) await _handleUnauthorized(context, e);
    } catch (_) {
      if (context.mounted) _snack(context, '获取购买链接失败');
    }
  }

  Future<void> _contactPartner(BuildContext context) async {
    final token = context.read<SessionController>().token;
    if (token == null) return;
    try {
      final url = await context.read<BenefitsService>().partnerContactQr(token);
      if (!context.mounted) return;
      if (url.isEmpty) {
        _snack(context, '未获取到上级二维码');
        return;
      }
      await _copyLink(context, '扫码添加微信', url);
    } on ApiException catch (e) {
      if (context.mounted) await _handleUnauthorized(context, e);
    } catch (_) {
      if (context.mounted) _snack(context, '二维码加载失败');
    }
  }

  Future<void> _clearGiftCache(BuildContext context) async {
    await context.read<GiftController>().clearEffectCache();
    if (context.mounted) _snack(context, '礼物特效缓存已清理');
  }

  Future<String> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return 'v${info.version} (${info.buildNumber})';
    } catch (_) {
      return 'v1.1.55 (156)';
    }
  }

  Future<void> _changePassword(BuildContext context) async {
    final oldController = TextEditingController();
    final newController = TextEditingController();
    final confirmController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('修改密码'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('oldPasswordField'),
              controller: oldController,
              obscureText: true,
              decoration: const InputDecoration(hintText: '原密码'),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('newPasswordField'),
              controller: newController,
              obscureText: true,
              decoration: const InputDecoration(hintText: '新密码（6-64位）'),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('confirmPasswordField'),
              controller: confirmController,
              obscureText: true,
              decoration: const InputDecoration(hintText: '确认新密码'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    final oldPassword = oldController.text;
    final newPassword = newController.text;
    final confirm = confirmController.text;
    oldController.dispose();
    newController.dispose();
    confirmController.dispose();
    if (confirmed != true || !context.mounted) return;
    final error =
        (oldPassword.isEmpty ? '请输入原密码' : null) ??
        validatePassword(newPassword) ??
        (confirm != newPassword ? '两次输入的新密码不一致' : null);
    if (error != null) {
      _snack(context, error);
      return;
    }
    try {
      await context.read<SessionController>().changePassword(
        oldPassword: oldPassword,
        newPassword: newPassword,
      );
      if (context.mounted) _snack(context, '密码修改成功');
    } on ApiException catch (e) {
      if (context.mounted) await _handleUnauthorized(context, e);
    } catch (_) {
      if (context.mounted) _snack(context, '修改失败，请稍后重试');
    }
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final passwordController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('注销账号'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('注销后账号数据无法恢复，请输入密码确认。'),
            const SizedBox(height: 12),
            TextField(
              key: const Key('deleteAccountPasswordField'),
              controller: passwordController,
              obscureText: true,
              decoration: const InputDecoration(hintText: '登录密码'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              '确认注销',
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
    final password = passwordController.text;
    passwordController.dispose();
    if (confirmed != true || !context.mounted) return;
    if (password.isEmpty) {
      _snack(context, '请输入密码');
      return;
    }
    try {
      await context.read<SessionController>().deleteAccount(password);
      if (context.mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } on ApiException catch (e) {
      if (context.mounted) await _handleUnauthorized(context, e);
    } catch (_) {
      if (context.mounted) _snack(context, '注销失败，请稍后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final user = session.user;
    final isSvip = session.isSvipActive;
    final svipExpiry = user?.svipExpiresAt;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF14142B),
        title: const Text('个人中心'),
        centerTitle: true,
        actions: [
          IconButton(
            key: const Key('refreshAccountButton'),
            tooltip: '刷新账号',
            onPressed: () => _refreshAccount(context),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Container(
        decoration: authBackgroundDecoration(),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            20 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            const SizedBox(height: 10),
            Center(
              child: GestureDetector(
                key: const Key('personalCenterAvatarButton'),
                behavior: HitTestBehavior.opaque,
                onTap: () => _editAvatar(context),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AvatarView(
                      path: (user?.avatar ?? '').isEmpty ? null : user!.avatar,
                      fallbackAsset: 'assets/room/mysterious_person.png',
                      size: 92,
                      border: Border.fromBorderSide(
                        BorderSide(color: AppColors.primary, width: 2),
                      ),
                    ),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFF14142B),
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Icons.camera_alt_outlined,
                          color: Colors.white,
                          size: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      user?.nickname ?? '极光之恋',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    key: const Key('editNicknameButton'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => _editNickname(context),
                    child: const Text(
                      '修改',
                      style: TextStyle(color: AppColors.primary, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: Text(
                _maskPhone(user?.phone ?? ''),
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ),
            if ((user?.createdAt ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Center(
                child: Text(
                  '注册时间：${formatLocalDate(user!.createdAt)}',
                  key: const Key('personalCenterCreatedAt'),
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.fieldFill,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Icon(Icons.diamond, color: Color(0xFF7FD3FF)),
                  const SizedBox(width: 8),
                  Text(
                    '钻石 ${user?.diamonds ?? 0}',
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                  const SizedBox(width: 4),
                  TextButton(
                    key: const Key('editDiamondsButton'),
                    onPressed: () => _editDiamonds(context),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          '修改',
                          style: TextStyle(color: AppColors.primary),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x33F5D06A),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'SVIP专属',
                            style: TextStyle(
                              color: Color(0xFFF5D06A),
                              fontSize: 8,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    key: const Key('rechargeButton'),
                    onPressed: () => showRechargeSheet(context),
                    child: const Text(
                      '充值',
                      style: TextStyle(color: Color(0xFFF5D06A)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.fieldFill,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(
                    isSvip ? Icons.workspace_premium : Icons.card_membership,
                    color: isSvip
                        ? const Color(0xFFFFC44D)
                        : AppColors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSvip ? '您已是尊贵的SVIP' : '未开通 SVIP',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                          ),
                        ),
                        if (isSvip && svipExpiry != null)
                          Text(
                            'SVIP到期时间：${svipExpiry.split('T').first}',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        Text(
                          isSvip
                              ? '续费或升级会员（在当前到期时间基础上延长）'
                              : '开通会员享受专属功能',
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        key: const Key('personalPurchaseSvipButton'),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const SvipPage()),
                        ),
                        child: const Text(
                          '立即开通',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton(
                        key: const Key('redeemSvipButton'),
                        onPressed: () => _redeemSvip(context),
                        child: const Text(
                          '兑换卡密',
                          style: TextStyle(color: AppColors.primary),
                        ),
                      ),
                      TextButton(
                        key: const Key('purchaseSvipButton'),
                        onPressed: () => _purchaseCard(context),
                        child: const Text(
                          '点击购买卡密',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.fieldFill,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0x55F5D06A)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.handshake_outlined, color: Color(0xFFF5D06A)),
                      SizedBox(width: 8),
                      Text(
                        '代理',
                        style: TextStyle(
                          color: Color(0xFFF5D06A),
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '代理 / 金牌代理 · 仅代理价与返点不同',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    '平台直签 · 金牌代理可招代理 · 按自己直属用户消费结算',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      key: const Key('partnerButton'),
                      onPressed: () => _contactPartner(context),
                      // 大字号（1.3x）下按钮文字会换行顶到圆角边框，这里缩放兜底保持单行。
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('申请成为代理 · 点击联系管理员'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            OutlinedButton(
              key: const Key('inviteCodeButton'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                side: const BorderSide(color: AppColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => _showInviteCode(context),
              child: const Text(
                '我的邀请码',
                style: TextStyle(color: AppColors.primary, fontSize: 16),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('feedbackButton'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                side: const BorderSide(color: AppColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const FeedbackPage())),
              child: const Text(
                '建议反馈',
                style: TextStyle(color: AppColors.primary, fontSize: 16),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('clearGiftEffectCacheButton'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                side: const BorderSide(color: AppColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => _clearGiftCache(context),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '修复礼物特效显示异常',
                    style: TextStyle(color: AppColors.primary, fontSize: 15),
                  ),
                  Text(
                    '清理礼物特效缓存，不影响账号、余额和礼物记录',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('changePasswordButton'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                side: const BorderSide(color: AppColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => _changePassword(context),
              child: const Text(
                '修改密码',
                style: TextStyle(color: AppColors.primary, fontSize: 16),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('logoutButton'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                side: const BorderSide(color: AppColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => _logout(context),
              child: const Text(
                '退出登录',
                style: TextStyle(color: AppColors.primary, fontSize: 16),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('deleteAccountButton'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                side: const BorderSide(color: AppColors.danger),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => _deleteAccount(context),
              child: const Text(
                '注销账号',
                style: TextStyle(color: AppColors.danger, fontSize: 16),
              ),
            ),
            const SizedBox(height: 18),
            FutureBuilder<String>(
              future: _loadVersion(),
              builder: (context, snapshot) => Center(
                child: Text(
                  '当前版本 ${snapshot.data ?? 'v1.1.55 (156)'}',
                  key: const Key('appVersionLabel'),
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
