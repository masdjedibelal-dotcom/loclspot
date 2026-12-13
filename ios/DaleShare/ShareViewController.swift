import UIKit
import UniformTypeIdentifiers

/// Teilen in dale (Schritt 10): Link oder Text aus TikTok, Instagram,
/// Google Maps & Co. landet in der App Group, dann öffnet sich dale und
/// bietet an, daraus eine Aktivität zu machen. Kein Upload, nichts wird
/// irgendwo hin gesendet.
final class ShareViewController: UIViewController {
  private let appGroup = "group.com.masdjedi.locl"
  private let key = "dale_shared"
  private var done = false

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    guard !done else { return }
    done = true
    collect { [weak self] text in
      guard let self else { return }
      if let text, !text.isEmpty {
        let defaults = UserDefaults(suiteName: self.appGroup)
        defaults?.set(text, forKey: self.key)
        defaults?.set(Date().timeIntervalSince1970, forKey: self.key + "_at")
        self.openApp()
      }
      self.extensionContext?.completeRequest(returningItems: nil)
    }
  }

  /// Erster Link, sonst erster Text aus dem geteilten Inhalt.
  private func collect(_ completion: @escaping (String?) -> Void) {
    let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
    let url = UTType.url.identifier
    let text = UTType.plainText.identifier
    if let p = providers.first(where: { $0.hasItemConformingToTypeIdentifier(url) }) {
      p.loadItem(forTypeIdentifier: url) { item, _ in
        DispatchQueue.main.async { completion((item as? URL)?.absoluteString ?? (item as? String)) }
      }
    } else if let p = providers.first(where: { $0.hasItemConformingToTypeIdentifier(text) }) {
      p.loadItem(forTypeIdentifier: text) { item, _ in
        DispatchQueue.main.async { completion(item as? String) }
      }
    } else {
      completion(nil)
    }
  }

  /// dale öffnen (eigenes URL-Schema der App).
  private func openApp() {
    guard let url = URL(string: "com.masdjedi.loclspots://share") else { return }
    var responder: UIResponder? = self
    while let r = responder {
      if let app = r as? UIApplication {
        app.open(url, options: [:], completionHandler: nil)
        return
      }
      responder = r.next
    }
  }
}
