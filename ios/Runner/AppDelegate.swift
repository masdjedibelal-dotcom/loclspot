import Flutter
import UIKit
import UserNotifications
import GoogleMaps

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// Kanal für Push-Mitteilungen ("dale/push"): register, token, open.
  private var pushChannel: FlutterMethodChannel?
  /// Mitteilung, auf die beim Start getippt wurde, bis Flutter bereit ist.
  private var pendingOpen: [AnyHashable: Any]?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Key kommt aus ios/Flutter/Secrets.xcconfig (nicht im Git) über Info.plist.
    if let key = Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String,
       !key.isEmpty {
      GMSServices.provideAPIKey(key)
    }
    UNUserNotificationCenter.current().delegate = self
    if let info = launchOptions?[.remoteNotification] as? [AnyHashable: Any] {
      pendingOpen = info
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DalePush") else { return }
    let channel = FlutterMethodChannel(name: "dale/push", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "register":
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
          DispatchQueue.main.async {
            if granted { UIApplication.shared.registerForRemoteNotifications() }
            result(granted)
          }
        }
      case "pendingOpen":
        result(self?.pendingOpen.map { Self.payload($0) })
        self?.pendingOpen = nil
      case "clearBadge":
        UIApplication.shared.applicationIconBadgeNumber = 0
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    pushChannel = channel
  }

  private static func payload(_ info: [AnyHashable: Any]) -> [String: String] {
    var out: [String: String] = [:]
    for (k, v) in info where k as? String != "aps" {
      if let key = k as? String { out[key] = "\(v)" }
    }
    return out
  }

  override func application(_ application: UIApplication,
                            didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    let token = deviceToken.map { String(format: "%02x", $0) }.joined()
    pushChannel?.invokeMethod("token", arguments: token)
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }

  // Auch im Vordergrund als Banner zeigen.
  override func userNotificationCenter(_ center: UNUserNotificationCenter,
                                       willPresent notification: UNNotification,
                                       withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    completionHandler([.banner, .sound, .list])
  }

  // Tipp auf eine Mitteilung: Flutter öffnet das Ziel (Chat, Spot, Gesuch).
  override func userNotificationCenter(_ center: UNUserNotificationCenter,
                                       didReceive response: UNNotificationResponse,
                                       withCompletionHandler completionHandler: @escaping () -> Void) {
    let info = response.notification.request.content.userInfo
    if let channel = pushChannel {
      channel.invokeMethod("open", arguments: Self.payload(info))
    } else {
      pendingOpen = info
    }
    completionHandler()
  }
}
