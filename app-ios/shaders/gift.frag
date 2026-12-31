#include <flutter/runtime_effect.glsl>

// 对齐原版 v1.1.71 `shaders/gift.frag`：
// 礼物特效视频为左右拼接帧——左半是透明遮罩（取绿色通道），右半是颜色。
// 1.1.71 改为在采样时夹紧 0.5px 内缩（避免两半接缝/边缘串色）并用
// min(color, alpha) 输出（原版右半已是预乘感颜色，只做上限钳制），
// 替代 1.1.60 的 rgb * alpha 二次预乘。

uniform vec2 u_size;
uniform sampler2D u_frame;

out vec4 fragColor;

void main() {
  // 使用 Flutter 引擎统一的纹理坐标方向；不要再按渲染后端额外翻转 Y。
  // 之前 IMPELLER_TARGET_OPENGLES 下翻转一次，导致华为等 OpenGLES 设备
  // 礼物特效上下颠倒（礼物从底部跑到上方）。
  vec2 uv = FlutterFragCoord().xy / u_size;
  vec2 inset = vec2(0.5) / u_size;
  vec2 maskUv = clamp(uv * vec2(0.5, 1.0), inset, vec2(0.5, 1.0) - inset);
  float alpha = texture(u_frame, maskUv).y;
  vec3 rgb = texture(u_frame, maskUv + vec2(0.5, 0.0)).xyz;
  fragColor = vec4(min(rgb, vec3(alpha)), alpha);
}
