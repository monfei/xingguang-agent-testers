import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/theme.dart';
import '../services/feedback_service.dart';
import '../state/session_controller.dart';

/// 建议反馈 board: publish suggestions, reply to threads and like posts.
class FeedbackPage extends StatefulWidget {
  const FeedbackPage({super.key});

  @override
  State<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends State<FeedbackPage> {
  final TextEditingController _composer = TextEditingController();
  List<FeedbackPost> _posts = const [];
  bool _loading = true;
  bool _posting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _composer.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _handleError(Object error) async {
    if (error is ApiException && error.code == 'UNAUTHORIZED') {
      await context.read<SessionController>().logout();
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
      return true;
    }
    _snack(error is ApiException ? error.message : '操作失败，请稍后重试');
    return true;
  }

  Future<void> _load() async {
    final token = context.read<SessionController>().token;
    if (token == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '请先登录';
        });
      }
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final posts = await context.read<FeedbackService>().fetchFeed(token);
      if (mounted) setState(() => _posts = posts);
    } catch (e) {
      if (e is ApiException && e.code == 'UNAUTHORIZED') {
        await _handleError(e);
      } else if (mounted) {
        setState(() => _error = '加载失败，请稍后重试');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    final content = _composer.text.trim();
    if (content.isEmpty) {
      _snack('说说你的想法，我们会认真看。');
      return;
    }
    final token = context.read<SessionController>().token;
    if (token == null || _posting) return;
    setState(() => _posting = true);
    try {
      final post =
          await context.read<FeedbackService>().createPost(token, content);
      if (mounted) {
        setState(() => _posts = [post, ..._posts]);
        _composer.clear();
        _snack('发布成功');
      }
    } catch (e) {
      await _handleError(e);
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  Future<void> _toggleLike(FeedbackPost post) async {
    final token = context.read<SessionController>().token;
    if (token == null) return;
    try {
      final result =
          await context.read<FeedbackService>().toggleLike(token, post.id);
      if (!mounted) return;
      setState(() {
        _posts = [
          for (final p in _posts)
            if (p.id == post.id)
              FeedbackPost(
                id: p.id,
                alias: p.alias,
                content: p.content,
                createdAt: p.createdAt,
                likeCount: result.likeCount,
                likedByMe: result.liked,
                isAuthor: p.isAuthor,
                replies: p.replies,
              )
            else
              p,
        ];
      });
    } catch (e) {
      await _handleError(e);
    }
  }

  Future<void> _reply(FeedbackPost post) async {
    final content = await showDialog<String>(
      context: context,
      builder: (dialogContext) => const _ReplyDialog(),
    );
    if (content == null || content.isEmpty || !mounted) return;
    final token = context.read<SessionController>().token;
    if (token == null) return;
    try {
      final updated =
          await context.read<FeedbackService>().reply(token, post.id, content);
      if (!mounted) return;
      setState(() {
        _posts = [
          for (final p in _posts)
            if (p.id == post.id) updated else p,
        ];
      });
      _snack('回复成功');
    } catch (e) {
      await _handleError(e);
    }
  }

  Future<void> _toggleResolved(FeedbackPost post) async {
    final token = context.read<SessionController>().token;
    if (token == null) return;
    try {
      final updated =
          await context.read<FeedbackService>().resolvePost(token, post.id);
      if (!mounted) return;
      setState(() {
        _posts = [
          for (final p in _posts)
            if (p.id == post.id) updated else p,
        ];
      });
      _snack(updated.isResolved ? '已标记为已解决' : '已取消解决标记');
    } catch (e) {
      await _handleError(e);
    }
  }

  Future<void> _delete(FeedbackPost post) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1D33),
        title: const Text('删除建议'),
        content: const Text('确定删除这条建议及其讨论吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final token = context.read<SessionController>().token;
    if (token == null) return;
    try {
      await context.read<FeedbackService>().deletePost(token, post.id);
      if (mounted) {
        setState(() => _posts = _posts.where((p) => p.id != post.id).toList());
        _snack('已删除');
      }
    } catch (e) {
      await _handleError(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E0B1E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF14142B),
        title: const Text('建议反馈'),
        centerTitle: true,
        actions: [
          IconButton(
            key: const Key('feedbackRefresh'),
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!,
                                style: const TextStyle(color: Colors.white70)),
                            TextButton(
                              key: const Key('feedbackRetry'),
                              onPressed: _load,
                              child: const Text('点击重试'),
                            ),
                          ],
                        ),
                      )
                    : _posts.isEmpty
                        ? const Center(
                            child: Text('还没有建议，来发布第一条吧',
                                style: TextStyle(
                                    color: Colors.white54, fontSize: 13)),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.builder(
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
                              itemCount: _posts.length,
                              itemBuilder: (_, index) =>
                                  _buildPost(_posts[index]),
                            ),
                          ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: const BoxDecoration(
                color: Color(0xFF15132A),
                border: Border(top: BorderSide(color: Color(0xFF2A2748))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('feedbackComposer'),
                      controller: _composer,
                      maxLength: 500,
                      maxLines: 2,
                      minLines: 1,
                      decoration: const InputDecoration(
                        hintText: '说说你的想法，我们会认真看。',
                        counterText: '',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    key: const Key('feedbackSubmitButton'),
                    onPressed: _posting ? null : _submit,
                    child: Text(_posting ? '发布中' : '发布新建议'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPost(FeedbackPost post) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF17142A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF2A2748)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  post.isAuthor ? '我 · ${post.alias}' : post.alias,
                  style: const TextStyle(
                      color: Color(0xFFF5D06A),
                      fontSize: 12,
                      fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                post.createdAt.replaceFirst('T', ' '),
                style: const TextStyle(color: Colors.white38, fontSize: 10),
              ),
              if (post.isAuthor)
                IconButton(
                  key: Key('feedbackDelete_${post.id}'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _delete(post),
                  icon: const Icon(Icons.delete_outline,
                      color: Colors.white54, size: 18),
                ),
            ],
          ),
          const SizedBox(height: 4),
          if (post.isPinned || post.isResolved)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Wrap(
                spacing: 6,
                children: [
                  if (post.isPinned)
                    const _FeedTag(text: '置顶', color: Color(0xFFF5D06A)),
                  if (post.isResolved)
                    const _FeedTag(text: '已解决', color: Color(0xFF6FE39A)),
                ],
              ),
            ),
          Text(post.content,
              style: const TextStyle(color: Colors.white, fontSize: 14)),
          const SizedBox(height: 8),
          Wrap(
            children: [
              TextButton.icon(
                key: Key('feedbackLike_${post.id}'),
                onPressed: () => _toggleLike(post),
                icon: Icon(
                  post.likedByMe
                      ? Icons.thumb_up_alt
                      : Icons.thumb_up_alt_outlined,
                  size: 16,
                  color: post.likedByMe
                      ? AppColors.danger
                      : AppColors.textSecondary,
                ),
                label: Text(
                  '点赞 ${post.likeCount}',
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: 12),
                ),
              ),
              if (post.isAuthor)
                TextButton.icon(
                  key: Key('feedbackResolve_${post.id}'),
                  onPressed: () => _toggleResolved(post),
                  icon: Icon(
                    post.isResolved
                        ? Icons.check_circle
                        : Icons.check_circle_outline,
                    size: 16,
                    color: post.isResolved
                        ? const Color(0xFF6FE39A)
                        : AppColors.textSecondary,
                  ),
                  label: Text(
                    post.isResolved ? '取消已解决' : '标记已解决',
                    style: const TextStyle(
                        color: AppColors.textSecondary, fontSize: 12),
                  ),
                ),
              TextButton.icon(
                key: Key('feedbackReply_${post.id}'),
                onPressed: () => _reply(post),
                icon: const Icon(Icons.comment_outlined,
                    size: 16, color: AppColors.textSecondary),
                label: Text(
                  '回复 ${post.replies.length}',
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: 12),
                ),
              ),
            ],
          ),
          if (post.replies.isNotEmpty) ...[
            const Divider(color: Colors.white12, height: 1),
            const SizedBox(height: 6),
            for (final reply in post.replies)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: RichText(
                  text: TextSpan(
                    style: const TextStyle(
                        color: Colors.white70, fontSize: 12),
                    children: [
                      TextSpan(
                        text: '${reply.isAuthor ? '我' : reply.alias}：',
                        style: const TextStyle(
                            color: Color(0xFF9BC7FF),
                            fontWeight: FontWeight.w600),
                      ),
                      TextSpan(text: reply.content),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}


class _ReplyDialog extends StatefulWidget {
  const _ReplyDialog();

  @override
  State<_ReplyDialog> createState() => _ReplyDialogState();
}

class _ReplyDialogState extends State<_ReplyDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1E1D33),
      title: const Text('回复评论'),
      content: TextField(
        key: const Key('feedbackReplyField'),
        controller: _controller,
        autofocus: true,
        maxLines: 3,
        decoration: const InputDecoration(
          hintText: '留下你的回复内容，尽量描述清楚你遇到的问题。',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          key: const Key('feedbackReplySubmit'),
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('发布'),
        ),
      ],
    );
  }
}


class _FeedTag extends StatelessWidget {
  const _FeedTag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: TextStyle(color: color, fontSize: 10)),
    );
  }
}
