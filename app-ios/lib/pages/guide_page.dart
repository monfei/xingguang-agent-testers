import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class GuidePage extends StatefulWidget {
  const GuidePage({super.key});

  @override
  State<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends State<GuidePage> {
  late final Future<String> _future = rootBundle.loadString('assets/guide.md');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E0E14),
      appBar: AppBar(
        backgroundColor: const Color(0xFF14142B),
        title: const Text('使用指南'),
        centerTitle: true,
      ),
      body: FutureBuilder<String>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Center(
              child: Text('说明文档加载失败', style: TextStyle(color: Colors.white70)),
            );
          }
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              16 + MediaQuery.paddingOf(context).bottom,
            ),
            child: _GuideMarkdown(source: snapshot.data ?? ''),
          );
        },
      ),
    );
  }
}

/// 极简 Markdown 渲染：标题 / 引用 / 分割线 / 列表 / 加粗，
/// 避免直接显示 `#`、`>`、`---` 等原始标记。
class _GuideMarkdown extends StatelessWidget {
  const _GuideMarkdown({required this.source});

  final String source;

  static const Color _body = Color(0xFFE3E5F2);
  static const Color _dim = Color(0xFF9A9AB5);
  static const double _lineHeight = 1.7;

  List<InlineSpan> _inlineSpans(String text, TextStyle base) {
    final spans = <InlineSpan>[];
    final parts = text.split('**');
    for (var i = 0; i < parts.length; i++) {
      if (parts[i].isEmpty) continue;
      final bold = i.isOdd;
      spans.add(TextSpan(
        text: parts[i],
        style: bold
            ? const TextStyle(fontWeight: FontWeight.w700, color: Colors.white)
            : null,
      ));
    }
    if (spans.isEmpty) spans.add(const TextSpan(text: ''));
    return spans;
  }

  Widget _richText(String text, {double fontSize = 14, Color color = _body}) {
    return Text.rich(
      TextSpan(
        style: TextStyle(color: color, fontSize: fontSize, height: _lineHeight),
        children: _inlineSpans(text, const TextStyle()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lines = source.replaceAll('\r\n', '\n').split('\n');
    final children = <Widget>[];
    final quote = <String>[];

    void flushQuote() {
      if (quote.isEmpty) return;
      children.add(Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: const BoxDecoration(
          color: Color(0xFF1B1B2A),
          border: Border(left: BorderSide(color: Color(0xFF6C4DF6), width: 3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final q in quote) _richText(q, fontSize: 13, color: _dim),
          ],
        ),
      ));
      quote.clear();
    }

    final hrRe = RegExp(r'^([-*_]\s*){3,}$');
    final listRe = RegExp(r'^([-*+]|\d+\.)\s+(.*)$');

    for (final raw in lines) {
      final t = raw.trim();
      if (t.startsWith('>')) {
        quote.add(t.replaceFirst(RegExp(r'^>\s?'), ''));
        continue;
      }
      flushQuote();
      if (t.isEmpty) {
        children.add(const SizedBox(height: 6));
        continue;
      }
      if (hrRe.hasMatch(t)) {
        children.add(const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Divider(color: Color(0xFF2A2A40), height: 1),
        ));
        continue;
      }
      if (t.startsWith('### ')) {
        children.add(Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Text(
            t.substring(4),
            style: const TextStyle(
              color: _body,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ));
        continue;
      }
      if (t.startsWith('## ')) {
        children.add(Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(
            t.substring(3),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ));
        continue;
      }
      if (t.startsWith('# ')) {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            t.substring(2),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
        ));
        continue;
      }
      final listMatch = listRe.firstMatch(t);
      if (listMatch != null) {
        final marker = listMatch.group(1)!;
        final content = listMatch.group(2)!;
        children.add(Padding(
          padding: const EdgeInsets.only(left: 4, top: 2, bottom: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                child: Text(
                  marker == '-' || marker == '*' || marker == '+'
                      ? '•'
                      : marker,
                  style: const TextStyle(
                    color: _dim,
                    fontSize: 14,
                    height: _lineHeight,
                  ),
                ),
              ),
              Expanded(child: _richText(content)),
            ],
          ),
        ));
        continue;
      }
      children.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: _richText(t),
      ));
    }
    flushQuote();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}
