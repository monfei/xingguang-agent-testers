// 原版 v1.1.71 `services/pair_crop.dart` 的本地实现：
// 双人PK模式画面自动裁剪。原版会采样视频帧检测顶部空白带，取不到像素
// （或非实时画面）时的兜底规则是：画面宽高比接近 9:16（0.5625±0.006）
// 时裁掉顶部 aspect/3 的高度，其它比例（宽屏/横屏）不裁剪。

const double _kPairAspect = 9 / 16;
const double _kPairAspectTolerance = 0.006;

/// 返回双人PK模式下顶部需要裁剪的高度比例（0 表示不裁剪）。
double pairCropTopFraction(double width, double height) {
  if (width <= 0 || height <= 0) return 0;
  final aspect = width / height;
  if ((aspect - _kPairAspect).abs() < _kPairAspectTolerance) {
    return aspect / 3;
  }
  return 0;
}
