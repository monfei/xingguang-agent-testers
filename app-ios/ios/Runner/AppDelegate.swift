import Flutter
import UIKit
import Security
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let secureStoreService = "com.xingguangzhilian.live.secure_store"
  private let chatNotificationPresenter = ChatNotificationPresenter()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    // 必须在 super 之后设置，避免被 FlutterAppDelegate 默认 delegate 覆盖。
    UNUserNotificationCenter.current().delegate = chatNotificationPresenter
    return launched
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerAppChannels(with: engineBridge.pluginRegistry)
  }

  /// 与安卓 MainActivity 对齐的原生通道（iOS 版）：
  /// - com.liveroom.app_update：openUrl（系统浏览器打开外部链接）
  /// - com.liveroom.secure_store：Keychain 版 get/put/remove（替代安卓 Keystore 加密存储）
  /// - xingguang/chat_notify：UNUserNotificationCenter 本地通知（客服消息提醒）
  private func registerAppChannels(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "AppNativeChannels") else { return }
    let messenger = registrar.messenger()
    registerUpdateChannel(messenger)
    registerSecureStoreChannel(messenger)
    registerChatNotifyChannel(messenger)
  }

  private func registerUpdateChannel(_ messenger: FlutterBinaryMessenger) {
    let updateChannel = FlutterMethodChannel(
      name: "com.liveroom.app_update",
      binaryMessenger: messenger
    )
    updateChannel.setMethodCallHandler { call, result in
      guard call.method == "openUrl" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let args = call.arguments as? [String: Any],
        let urlString = args["url"] as? String,
        let url = URL(string: urlString),
        let scheme = url.scheme?.lowercased(),
        scheme == "https" || scheme == "http"
      else {
        result(FlutterError(code: "INVALID_URL", message: "invalid url", details: nil))
        return
      }
      DispatchQueue.main.async {
        UIApplication.shared.open(url, options: [:]) { opened in
          if opened {
            result(true)
          } else {
            result(FlutterError(code: "NO_BROWSER", message: "open failed", details: nil))
          }
        }
      }
    }
  }

  // MARK: - SecureStore (Keychain)

  private func registerSecureStoreChannel(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.liveroom.secure_store",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      guard let args = call.arguments as? [String: Any],
        let key = args["key"] as? String,
        !key.isEmpty
      else {
        result(FlutterError(code: "SECURE_STORE_ERROR", message: "missing key", details: nil))
        return
      }
      do {
        switch call.method {
        case "get":
          result(self.keychainRead(key))
        case "put":
          guard let value = args["value"] as? String else {
            result(
              FlutterError(code: "SECURE_STORE_ERROR", message: "missing value", details: nil))
            return
          }
          try self.keychainWrite(key, value)
          result(nil)
        case "remove":
          try self.keychainDelete(key)
          result(nil)
        default:
          result(FlutterMethodNotImplemented)
        }
      } catch {
        result(
          FlutterError(
            code: "SECURE_STORE_ERROR",
            message: error.localizedDescription,
            details: nil
          ))
      }
    }
  }

  private func keychainQuery(_ key: String) -> [String: Any] {
    return [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: secureStoreService,
      kSecAttrAccount as String: key,
    ]
  }

  private func keychainRead(_ key: String) -> String? {
    var query = keychainQuery(key)
    query[kSecReturnData as String] = kCFBooleanTrue as Any
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    guard status == errSecSuccess, let data = item as? Data else { return nil }
    return String(data: data, encoding: .utf8)
  }

  private func keychainWrite(_ key: String, _ value: String) throws {
    let data = Data(value.utf8)
    let query = keychainQuery(key)
    let attributes: [String: Any] = [kSecValueData as String: data]
    let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
    if updateStatus == errSecItemNotFound {
      var addQuery = query
      addQuery[kSecValueData as String] = data
      addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
      let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
      if addStatus != errSecSuccess {
        throw NSError(
          domain: NSOSStatusErrorDomain,
          code: Int(addStatus),
          userInfo: [NSLocalizedDescriptionKey: "keychain add failed (\(addStatus))"]
        )
      }
    } else if updateStatus != errSecSuccess {
      throw NSError(
        domain: NSOSStatusErrorDomain,
        code: Int(updateStatus),
        userInfo: [NSLocalizedDescriptionKey: "keychain update failed (\(updateStatus))"]
      )
    }
  }

  private func keychainDelete(_ key: String) throws {
    let status = SecItemDelete(keychainQuery(key) as CFDictionary)
    if status != errSecSuccess && status != errSecItemNotFound {
      throw NSError(
        domain: NSOSStatusErrorDomain,
        code: Int(status),
        userInfo: [NSLocalizedDescriptionKey: "keychain delete failed (\(status))"]
      )
    }
  }

  // MARK: - Chat local notifications

  private func registerChatNotifyChannel(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "xingguang/chat_notify",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "notify" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let args = call.arguments as? [String: Any]
      let title = (args?["title"] as? String) ?? "客服消息"
      let body = (args?["body"] as? String) ?? ""
      let id = (args?["id"] as? NSNumber)?.intValue ?? Int(Date().timeIntervalSince1970)
      let center = UNUserNotificationCenter.current()
      center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
        guard granted else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(
          identifier: "chat_\(id)",
          content: content,
          trigger: nil
        )
        center.add(request, withCompletionHandler: nil)
      }
      result(true)
    }
  }
}

/// 前台收到本地通知时也显示横幅 + 声音（默认前台不提示）。
final class ChatNotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if #available(iOS 14.0, *) {
      completionHandler([.banner, .sound, .badge])
    } else {
      completionHandler([.alert, .sound, .badge])
    }
  }
}
