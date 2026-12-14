import CoreLocation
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
    HereMonitor.shared.start()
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
      case "status":
        UNUserNotificationCenter.current().getNotificationSettings { settings in
          let s: String
          switch settings.authorizationStatus {
          case .notDetermined: s = "notDetermined"
          case .denied: s = "denied"
          default: s = "authorized"
          }
          DispatchQueue.main.async { result(s) }
        }
      case "openSettings":
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        result(nil)
      case "pendingOpen":
        result(self?.pendingOpen.map { Self.payload($0) })
        self?.pendingOpen = nil
      case "setBadge":
        UIApplication.shared.applicationIconBadgeNumber = (call.arguments as? Int) ?? 0
        result(nil)
      case "clearBadge":
        UIApplication.shared.applicationIconBadgeNumber = 0
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    pushChannel = channel
    HereMonitor.shared.attach(registrar.messenger())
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

// MARK: - "Bist du gerade hier?" (Geofencing)

/// "Bist du gerade hier?" als Mitteilung: iOS-Regionsüberwachung (Geofencing)
/// für wenige ausgewählte Spots. Kein Dauer-Tracking: iOS weckt die App nur,
/// wenn man eine Region betritt oder verlässt. Wer 5 Minuten bleibt, bekommt
/// eine lokale Mitteilung (kein Server, keine Standortdaten verlassen das Gerät).
final class HereMonitor: NSObject, CLLocationManagerDelegate {
  static let shared = HereMonitor()

  private let manager = CLLocationManager()
  private let defaults = UserDefaults.standard
  private var channel: FlutterMethodChannel?
  private var pendingAlways: FlutterResult?

  /// Höchstens so viele Hinweise pro Tag und einen pro Spot alle 24 Stunden.
  private let maxPerDay = 3
  private let dwellSeconds: TimeInterval = 300
  private let radius: CLLocationDistance = 90

  override init() {
    super.init()
    manager.delegate = self
  }

  /// Beim App-Start aufrufen, damit iOS die App bei einem Regions-Ereignis wecken kann.
  func start() { _ = manager }

  func attach(_ messenger: FlutterBinaryMessenger) {
    let ch = FlutterMethodChannel(name: "dale/here", binaryMessenger: messenger)
    ch.setMethodCallHandler { [weak self] call, result in
      guard let self else { return }
      switch call.method {
      case "status":
        result(self.statusString())
      case "requestAlways":
        if self.manager.authorizationStatus == .authorizedAlways { result("always"); return }
        self.pendingAlways = result
        self.manager.requestAlwaysAuthorization()
      case "setRegions":
        self.setRegions(call.arguments as? [[String: Any]] ?? [])
        result(nil)
      case "stop":
        self.setRegions([])
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    channel = ch
  }

  private func statusString() -> String {
    switch manager.authorizationStatus {
    case .authorizedAlways: return "always"
    case .authorizedWhenInUse: return "whenInUse"
    case .denied, .restricted: return "denied"
    default: return "notDetermined"
    }
  }

  private func setRegions(_ spots: [[String: Any]]) {
    for r in manager.monitoredRegions where r.identifier.hasPrefix("spot:") {
      manager.stopMonitoring(for: r)
    }
    guard manager.authorizationStatus == .authorizedAlways,
          CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else { return }
    var names = [String: String]()
    // iOS erlaubt maximal 20 Regionen pro App.
    for s in spots.prefix(18) {
      guard let id = s["id"] as? String, let lat = s["lat"] as? Double, let lng = s["lng"] as? Double else { continue }
      let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: lat, longitude: lng),
                                    radius: radius, identifier: "spot:\(id)")
      region.notifyOnEntry = true
      region.notifyOnExit = true
      manager.startMonitoring(for: region)
      names[id] = s["name"] as? String ?? ""
    }
    defaults.set(names, forKey: "here.names")
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    if let r = pendingAlways, manager.authorizationStatus != .notDetermined {
      pendingAlways = nil
      r(statusString())
    }
  }

  func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
    guard region.identifier.hasPrefix("spot:") else { return }
    let id = String(region.identifier.dropFirst(5))
    guard allowed(id) else { return }
    let name = (defaults.dictionary(forKey: "here.names") as? [String: String])?[id] ?? ""
    let content = UNMutableNotificationContent()
    content.title = name.isEmpty ? "Bist du gerade hier?" : "Bist du gerade bei \(name)?"
    content.body = "Tipp, um einzuchecken. Deine Freunde sehen dann, dass du da bist."
    content.sound = .default
    content.userInfo = ["type": "spot", "id": id, "here": "1"]
    // Erst nach ein paar Minuten vor Ort, damit Vorbeigehen keinen Hinweis auslöst.
    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: dwellSeconds, repeats: false)
    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "here-\(id)", content: content, trigger: trigger))
    record(id)
  }

  func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
    guard region.identifier.hasPrefix("spot:") else { return }
    let id = String(region.identifier.dropFirst(5))
    let center = UNUserNotificationCenter.current()
    center.getPendingNotificationRequests { reqs in
      if reqs.contains(where: { $0.identifier == "here-\(id)" }) {
        center.removePendingNotificationRequests(withIdentifiers: ["here-\(id)"])
        self.unrecord(id)
      }
    }
  }

  // MARK: - Begrenzung

  private func hereLog() -> [String: Double] { defaults.dictionary(forKey: "here.log") as? [String: Double] ?? [:] }

  private func allowed(_ id: String) -> Bool {
    let now = Date().timeIntervalSince1970
    let entries = hereLog().filter { now - $0.value < 86_400 }
    if entries[id] != nil { return false }
    return entries.count < maxPerDay
  }

  private func record(_ id: String) {
    let now = Date().timeIntervalSince1970
    var l = hereLog().filter { now - $0.value < 86_400 }
    l[id] = now
    defaults.set(l, forKey: "here.log")
  }

  private func unrecord(_ id: String) {
    var l = hereLog()
    l.removeValue(forKey: id)
    defaults.set(l, forKey: "here.log")
  }
}
