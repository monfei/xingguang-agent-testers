#!/usr/bin/env bash
# 极光之恋 iOS 打包脚本（只能在 macOS 上运行）
# 用法:
#   bash build_ios.sh                 # 默认 ad-hoc（需在 Xcode 里先配好签名 Team）
#   bash build_ios.sh app-store       # 生成 App Store 包（上传 TestFlight / App Store）
#   bash build_ios.sh development
#   bash build_ios.sh enterprise
#   bash build_ios.sh --check         # 只验证能否编译（不签名）
#
# 与 1.1.55 对齐：release 构建带 --obfuscate --split-debug-info=symbols（Dart 符号混淆，
# 符号表保存在 symbols/ 目录，排查崩溃堆栈时用 flutter symbolize -i stack.txt -d symbols）。
set -euo pipefail
cd "$(dirname "$0")"

# 正式接口地址（App 运行时要连的服务器；不写进源码，构建时注入）
API_BASE_URL="https://xg.qunjitang.fun"
# 备用接口域名：主域名网络不通时自动切换（同一套服务端）
API_BACKUP_BASE_URLS="https://newtokenapi.cc"
MODE="${1:-ad-hoc}"

flutter pub get

if [ "$MODE" = "--check" ]; then
  flutter build ios --release --no-codesign \
    --obfuscate --split-debug-info=symbols \
    --dart-define=API_BASE_URL="${API_BASE_URL}" \
    --dart-define=API_BACKUP_BASE_URLS="${API_BACKUP_BASE_URLS}"
  echo "编译通过（未签名）。产物: build/ios/iphoneos/Runner.app"
  exit 0
fi

# 首次构建需要 CocoaPods；flutter build ipa 会自动执行 pod install
flutter build ipa --release \
  --obfuscate --split-debug-info=symbols \
  --dart-define=API_BASE_URL="${API_BASE_URL}" \
  --dart-define=API_BACKUP_BASE_URLS="${API_BACKUP_BASE_URLS}" \
  --export-method "${MODE}"

echo "打包完成，产物在: build/ios/ipa/"
ls -la build/ios/ipa/ || true
