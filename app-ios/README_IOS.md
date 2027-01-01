# 极光之恋 iOS 工程说明（给 Mac 打包的人看）

这是「极光之恋」Flutter 客户端源码（版本 1.1.233+334），本目录已包含 ios/ 工程骨架、应用图标、启动图和权限配置，拿到 Mac 上装好环境即可打包。

## 环境要求

- macOS + Xcode（最新稳定版，需支持 iOS 15+）
- Flutter 3.47.9（stable，Dart 3.13.7）——用 `flutter --version` 确认，版本太旧请升级
- CocoaPods（`sudo gem install cocoapods` 或 `brew install cocoapods`）
- 苹果开发者账号（$99/年）。只做真机调试用免费个人签名也能装（7 天有效，且 UDID 需注册）

## 打包步骤

1. 把整个 `ipa` 文件夹拷到 Mac，在终端进入该目录。
2. 安装依赖：
   ```
   flutter pub get
   cd ios && pod install && cd ..
   ```
3. 配置签名：用 Xcode 打开 `ios/Runner.xcworkspace`
   - 左侧选 Runner → Signing & Capabilities → Team 选自己的开发者 Team；
   - Bundle Identifier 默认是 `com.xingguangzhilian.live`，如与已有证书冲突或 App Store 被占用，改成自己的（改 `Runner` 三处配置即可）；
   - 其余不用改：显示名「极光之恋」、版本号自动取 `pubspec.yaml` 的 `1.1.233+334`、仅竖屏、最低 iOS 15.0。
4. 打包（二选一）：
   ```
   # A. 直接出 ipa（签名后），产物在 build/ios/ipa/
   bash build_ios.sh ad-hoc        # 或 app-store / development / enterprise

   # B. 手动命令（--obfuscate --split-debug-info=symbols 与 1.1.55 的 Dart 混淆对齐）
   flutter build ipa --release --obfuscate --split-debug-info=symbols --dart-define=API_BASE_URL=https://xg.qunjitang.fun --dart-define=API_BACKUP_BASE_URLS=https://newtokenapi.cc --export-method ad-hoc

   # 只验证能不能编译（不签名）
   bash build_ios.sh --check
   ```

> 注意：`--dart-define=API_BASE_URL=https://xg.qunjitang.fun` 必须带上！源码故意不写死服务器域名，release 包缺少该参数会在启动时报错。
> 如果你的签名 Team 是自动管理（Automatic Signing），`flutter build ipa` 才能一步出包；否则请先在 Xcode 里手动 Archive。

## 关于服务器信息

- 只需要公开地址：`https://xg.qunjitang.fun`（主接口，`--dart-define=API_BASE_URL` 注入）+ `https://newtokenapi.cc`（备用接口，`--dart-define=API_BACKUP_BASE_URLS`，主域名网络不通时 App 自动切换；`build_ios.sh` 已带）。
- **不需要**服务器登录、数据库、.env、JWT_SECRET 等任何敏感信息——打包 iOS 只要这个域名。
- 如果要真机登录测试，需要一个测试账号（由站长单独提供）。
- 服务端要求：`DEVICE_PROOF_REQUIRED` 必须保持不开启（默认 0），因为设备证明只支持安卓/网页，iOS 会跳过。

## 已为 iOS 做好的配置

- `ios/` 工程骨架（Flutter 3.47.9 生成，Xcode 工程文件、Swift AppDelegate/SceneDelegate、RunnerTests）
- Bundle ID：`com.xingguangzhilian.live`（与安卓 applicationId 一致）；显示名：极光之恋
- 应用图标：由原版图标生成全套 19 个尺寸；启动图：用原版 launch 图（1080×1920）铺满屏幕
- 权限文案：相机 / 相册 / 保存相册 / 麦克风（image_picker 选头像、选图用）
- 仅竖屏；只允许 HTTPS（与安卓 usesCleartextTraffic=false 一致）
- `ios/Runner/AppDelegate.swift` 已实现 iOS 原生通道：`com.liveroom.app_update` 的 `openUrl`（系统浏览器打开链接）、`com.liveroom.secure_store`（Keychain 加密存储 get/put/remove）、`xingguang/chat_notify`（UNUserNotificationCenter 本地通知，前台也显示横幅+声音）
- 应用内更新：iOS 只认服务端 `update_prompt_ios_url`（App Store/TestFlight 链接），未配置时不弹更新提示，不会把安卓 APK 当更新包
- 采集/直播间播放：iOS 优先选择 HLS 流（AVPlayer 不支持 FLV），Android 保持原优先顺序

## 已知差异 / 待验证（重要）

安卓的一些原生功能在 iOS 上没有原生实现，代码会自动降级（不会崩溃）：

1. `com.liveroom.display` 的 `restartApp`（“同一房间连续 10 分钟”弹窗里的重启按钮）和 IME 高度：iOS 未实现，重启按钮点了无效（异常被忽略）；IME 高度接口 iOS 目前 Dart 侧没调用，不影响。
2. 设备证明 `com.liveroom.client_security`：仅安卓/网页，iOS 直接跳过。
3. `third_party/video_player_android` 是安卓专用的本地覆盖（ExoPlayer 解码回退），iOS 会自动用官方 video_player iOS 实现（AVPlayer），不影响编译。iOS 已优先选 HLS；但若源站只给 FLV 没有 HLS，AVPlayer 仍放不出来（需真机确认抖音解析都带 HLS）。
4. 更新提示：服务端需在 app_settings 配置 `update_prompt_ios_url`（App Store/TestFlight 链接）后 iOS 才会弹更新；未配置时不提示。
5. 苹果上架/安装走 App Store / TestFlight / 签名，不走 APK 下载。
6. 应用图标 1024 原图是用 512 图标放大的，如有更清晰原图，替换 `ios/Runner/Assets.xcassets/AppIcon.appiconset/` 下对应尺寸即可。

## 真机验证清单

登录/注册 → 首页 → 进直播间（看背景播放）→ 送带特效礼物 → 换装玩法 → 背包/充值页/个人中心 → 外部链接打开（购买页等）。
