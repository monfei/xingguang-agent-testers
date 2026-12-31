import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/wallpaper_service.dart';
import '../room/cached_wallpaper_image.dart';

/// 壁纸选择结果：单个壁纸（设为壁纸）或 3-5 个壁纸（设为轮播壁纸）。
class WallpaperPickResult {
  const WallpaperPickResult({required this.items});

  final List<WallpaperItem> items;

  bool get isPlaylist => items.length > 1;
}

/// 服务器长条壁纸选择弹窗：单击壁纸放大预览，再单击返回列表。
Future<WallpaperPickResult?> showWallpaperPicker(BuildContext context) {
  return showDialog<WallpaperPickResult>(
    context: context,
    barrierColor: const Color(0xCC000000),
    builder: (_) => const WallpaperPickerDialog(),
  );
}

class WallpaperPickerDialog extends StatefulWidget {
  const WallpaperPickerDialog({super.key});

  @override
  State<WallpaperPickerDialog> createState() => _WallpaperPickerDialogState();
}

class _WallpaperPickerDialogState extends State<WallpaperPickerDialog> {
  List<WallpaperItem>? _items;
  Object? _error;
  bool _loading = true;
  WallpaperItem? _preview;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await context.read<WallpaperService>().fetchWallpapers();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _retry() {
    setState(() {
      _loading = true;
      _error = null;
    });
    _load();
  }

  void _apply(WallpaperItem item) {
    Navigator.of(context).pop(WallpaperPickResult(items: [item]));
  }

  Future<void> _pickPlaylist(WallpaperItem current) async {
    final items = _items ?? const <WallpaperItem>[];
    final selected = await showDialog<List<WallpaperItem>>(
      context: context,
      barrierColor: const Color(0xCC000000),
      builder: (_) => _PlaylistPickerDialog(
        items: items,
        initialSelected: [current],
      ),
    );
    if (selected == null || !mounted) return;
    if (selected.length < _PlaylistPickerDialog.minCount ||
        selected.length > _PlaylistPickerDialog.maxCount) {
      return;
    }
    Navigator.of(context).pop(WallpaperPickResult(items: selected));
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.84;
    return Dialog(
      key: const Key('wallpaperPickerDialog'),
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560, maxHeight: maxHeight),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF12131F),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0x33FFFFFF)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x99000000),
                blurRadius: 24,
                offset: Offset(0, 10),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _buildHeader(context),
              Expanded(
                child: _preview == null
                    ? _buildList(context)
                    : _buildPreview(context, _preview!),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final previewing = _preview != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [Color(0xFF6C4DF6), Color(0xFFE473B8)],
              ),
            ),
            child: const Icon(Icons.auto_awesome, color: Colors.white, size: 19),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '选择长条壁纸',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  previewing
                      ? '单击壁纸返回壁纸选择页'
                      : '单击壁纸放大预览 · 点击「设为壁纸」应用',
                  key: const Key('wallpaperPickerHint'),
                  style: const TextStyle(
                    color: Color(0xFF9AA0C0),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('wallpaperPickerClose'),
            tooltip: '关闭',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, color: Colors.white70, size: 22),
          ),
        ],
      ),
    );
  }

  Widget _buildList(BuildContext context) {
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: Color(0xFFB9A2FF),
              ),
            ),
            SizedBox(height: 10),
            Text(
              '正在加载服务器壁纸…',
              style: TextStyle(color: Colors.white60, fontSize: 12),
            ),
          ],
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, color: Colors.white38, size: 42),
            const SizedBox(height: 10),
            const Text(
              '壁纸加载失败，请检查网络后重试',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              key: const Key('wallpaperRetryButton'),
              onPressed: _retry,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6C4DF6),
                foregroundColor: Colors.white,
              ),
              child: const Text('重新加载'),
            ),
          ],
        ),
      );
    }
    final items = _items ?? const <WallpaperItem>[];
    if (items.isEmpty) {
      return const Center(
        child: Text(
          '服务器暂未上架壁纸',
          key: Key('wallpaperEmpty'),
          style: TextStyle(color: Colors.white60, fontSize: 13),
        ),
      );
    }
    return GridView.builder(
      key: const Key('wallpaperGrid'),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 10,
        childAspectRatio: 0.46,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) => _WallpaperCard(
        item: items[index],
        onTap: () => setState(() => _preview = items[index]),
      ),
    );
  }

  Widget _buildPreview(BuildContext context, WallpaperItem item) {
    return GestureDetector(
      key: const Key('wallpaperPreview'),
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _preview = null),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: _WallpaperVisual(item: item, fit: BoxFit.cover),
          ),
          // 顶部返回提示
          Positioned(
            top: 10,
            left: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0x99000000),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.touch_app, color: Colors.white70, size: 14),
                  SizedBox(width: 4),
                  Text(
                    '单击返回列表',
                    style: TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
          // 底部信息 + 设为背景
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 26, 14, 14),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00000000), Color(0xE6000000)],
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${item.name}  ${item.users}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (item.tag.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        _TagChip(label: item.tag, isVideo: item.isVideo),
                      ],
                    ],
                  ),
                  if (item.desc.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      item.desc,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          key: const Key('wallpaperApplyButton'),
                          onPressed: () => _apply(item),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFFE2C55),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                          child: const Text(
                            '设为壁纸',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('wallpaperPlaylistButton'),
                          onPressed: () => _pickPlaylist(item),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Color(0x99FFFFFF)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                          child: const Text(
                            '设为轮播壁纸',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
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
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.label, required this.isVideo});

  final String label;
  final bool isVideo;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isVideo
            ? const Color(0xCC6C4DF6)
            : const Color(0x66000000),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isVideo) ...[
            const Icon(Icons.play_arrow, color: Colors.white, size: 11),
            const SizedBox(width: 1),
          ],
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _WallpaperCard extends StatelessWidget {
  const _WallpaperCard({
    required this.item,
    required this.onTap,
  });

  final WallpaperItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: Key('wallpaperCard_${item.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _WallpaperVisual(item: item, fit: BoxFit.cover),
            Positioned(
              top: 6,
              right: 6,
              child: _TagChip(label: item.tag, isVideo: item.isVideo),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 20, 8, 7),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xDD000000)],
                  ),
                ),
                child: Text(
                  '${item.name}  ${item.users}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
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

class _WallpaperVisual extends StatelessWidget {
  const _WallpaperVisual({required this.item, required this.fit});

  final WallpaperItem item;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    // 网格与预览统一用封面图（动态壁纸显示视频封面，设为背景后在直播间循环播放）。
    // 图片/封面走本地磁盘缓存：首次下载后再次打开直接读本地文件。
    final url = item.isVideo ? item.thumbUrl : item.url;
    return CachedWallpaperImage(
      path: url,
      fit: fit,
      placeholder: const ColoredBox(
        color: Color(0xFF1B1D2D),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white54,
            ),
          ),
        ),
      ),
      errorFallback: const ColoredBox(
        color: Color(0xFF1B1D2D),
        child: Center(
          child: Icon(Icons.image_not_supported_outlined,
              color: Colors.white30, size: 26),
        ),
      ),
    );
  }
}

class _PlaylistPickerDialog extends StatefulWidget {
  const _PlaylistPickerDialog({
    required this.items,
    this.initialSelected = const [],
  });

  static const int minCount = 3;
  static const int maxCount = 5;

  final List<WallpaperItem> items;
  final List<WallpaperItem> initialSelected;

  @override
  State<_PlaylistPickerDialog> createState() => _PlaylistPickerDialogState();
}

class _PlaylistPickerDialogState extends State<_PlaylistPickerDialog> {
  final List<String> _selectedIds = [];
  String? _tip;

  Map<String, WallpaperItem> get _byId => {
    for (final item in widget.items) item.id: item,
  };

  @override
  void initState() {
    super.initState();
    final byId = _byId;
    for (final item in widget.initialSelected) {
      if (byId.containsKey(item.id) &&
          !_selectedIds.contains(item.id) &&
          _selectedIds.length < _PlaylistPickerDialog.maxCount) {
        _selectedIds.add(item.id);
      }
    }
  }

  void _toggle(WallpaperItem item) {
    setState(() {
      if (_selectedIds.contains(item.id)) {
        _selectedIds.remove(item.id);
        _tip = null;
      } else if (_selectedIds.length >= _PlaylistPickerDialog.maxCount) {
        _tip = '最多选择 ${_PlaylistPickerDialog.maxCount} 个壁纸';
      } else {
        _selectedIds.add(item.id);
        _tip = null;
      }
    });
  }

  void _confirm() {
    final count = _selectedIds.length;
    if (count < _PlaylistPickerDialog.minCount ||
        count > _PlaylistPickerDialog.maxCount) {
      return;
    }
    final byId = _byId;
    final selected = <WallpaperItem>[];
    for (final id in _selectedIds) {
      final item = byId[id];
      if (item != null) selected.add(item);
    }
    Navigator.of(context).pop(selected);
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.84;
    final count = _selectedIds.length;
    final canConfirm = count >= _PlaylistPickerDialog.minCount &&
        count <= _PlaylistPickerDialog.maxCount;
    return Dialog(
      key: const Key('playlistPickerDialog'),
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560, maxHeight: maxHeight),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF12131F),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0x33FFFFFF)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '选择轮播壁纸',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            '选择 3-5 个壁纸依次轮播（图片每张 5 秒，视频播完切换）',
                            style: TextStyle(
                              color: Color(0xFF9AA0C0),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('playlistPickerClose'),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close,
                          color: Colors.white70, size: 22),
                    ),
                  ],
                ),
              ),
              if (widget.items.length < _PlaylistPickerDialog.minCount)
                const Expanded(
                  child: Center(
                    child: Text(
                      '壁纸数量不足 3 个，暂不能设置轮播壁纸',
                      style: TextStyle(color: Colors.white60, fontSize: 13),
                    ),
                  ),
                )
              else
                Expanded(
                  child: GridView.builder(
                    key: const Key('playlistPickerGrid'),
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 10,
                      childAspectRatio: 0.46,
                    ),
                    itemCount: widget.items.length,
                    itemBuilder: (context, index) {
                      final item = widget.items[index];
                      final order = _selectedIds.indexOf(item.id);
                      final selected = order >= 0;
                      return GestureDetector(
                        key: Key('playlistItem_${item.id}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _toggle(item),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _WallpaperVisual(item: item, fit: BoxFit.cover),
                              Positioned(
                                top: 6,
                                left: 6,
                                child: Container(
                                  width: 22,
                                  height: 22,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: selected
                                        ? const Color(0xFFFE2C55)
                                        : const Color(0x99000000),
                                    border: Border.all(
                                      color: Colors.white70,
                                      width: 1.2,
                                    ),
                                  ),
                                  child: selected
                                      ? Text(
                                          '${order + 1}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        )
                                      : null,
                                ),
                              ),
                              Positioned(
                                top: 6,
                                right: 6,
                                child: _TagChip(
                                  label: item.tag,
                                  isVideo: item.isVideo,
                                ),
                              ),
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  padding:
                                      const EdgeInsets.fromLTRB(8, 18, 8, 7),
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Color(0x00000000),
                                        Color(0xDD000000),
                                      ],
                                    ),
                                  ),
                                  child: Text(
                                    '${item.name}  ${item.users}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_tip != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          _tip!,
                          style: const TextStyle(
                            color: Color(0xFFFFB300),
                            fontSize: 11,
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '已选 $count/${_PlaylistPickerDialog.maxCount}（需选 3-5 个）',
                            key: const Key('playlistSelectedCount'),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        ElevatedButton(
                          key: const Key('playlistConfirmButton'),
                          onPressed: canConfirm ? _confirm : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFFE2C55),
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: const Color(0xFF4A4A58),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                          child: const Text('设为轮播壁纸'),
                        ),
                      ],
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
