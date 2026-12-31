import 'package:flutter/material.dart';

/// Default live-room background, reproducing the original hint image
/// ("极光之恋提醒 … app仅供本地娱乐 不产生任何真实数据").
class HintBackground extends StatelessWidget {
  const HintBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFEDE7FB), Color(0xFFF4F0FE), Color(0xFFE4DCF7)],
        ),
      ),
      child: FittedBox(
        fit: BoxFit.contain,
        // 装饰性的提示图按 360x780 固定画布缩放，不跟随系统字号放大，
        // 否则大字号手机上文字会溢出、盖住顶栏和按钮。
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.noScaling,
          ),
          child: SizedBox(
            width: 360,
            height: 780,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 150,
                child: Column(
                  children: [
                    const Text(
                      '极光之恋 提醒',
                      style: TextStyle(
                        fontSize: 42,
                        fontWeight: FontWeight.w900,
                        fontStyle: FontStyle.italic,
                        color: Color(0xFF6B4BD8),
                        letterSpacing: 1,
                        shadows: [
                          Shadow(color: Colors.white, blurRadius: 8),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Expanded(child: _FadeLine(reversed: true)),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Icon(Icons.auto_awesome,
                              size: 14, color: Color(0xFF6B4BD8)),
                        ),
                        Text(
                          '所有功能点击屏幕',
                          style: TextStyle(
                            fontSize: 18,
                            color: Color(0xFF48406E),
                            letterSpacing: 2,
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Icon(Icons.auto_awesome,
                              size: 14, color: Color(0xFF6B4BD8)),
                        ),
                        Expanded(child: _FadeLine()),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '右下角箭头，',
                      style: TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF4B3B9E),
                        height: 1.25,
                      ),
                    ),
                    RichText(
                      text: const TextSpan(
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF4B3B9E),
                          height: 1.25,
                        ),
                        children: [
                          TextSpan(text: '调出'),
                          TextSpan(
                            text: '控制台',
                            style: TextStyle(fontSize: 42, color: Color(0xFF2B6CE0)),
                          ),
                          TextSpan(text: '。'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    const Text(
                      'app仅供本地娱乐\n不产生任何真实数据',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFE01717),
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

class _FadeLine extends StatelessWidget {
  const _FadeLine({this.reversed = false});

  final bool reversed;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: reversed
              ? [const Color(0xFF6B4BD8), Colors.transparent]
              : [Colors.transparent, const Color(0xFF6B4BD8)],
        ),
      ),
    );
  }
}
