import UIKit
import UniformTypeIdentifiers

/// Teilen in dale (Schritt 10): Link oder Text aus TikTok, Instagram,
/// Google Maps & Co. geht per Link an dale, dann öffnet sich dale und
/// bietet an, daraus eine Aktivität zu machen. Kein Upload, nichts wird
/// irgendwo hin gesendet.
final class ShareViewController: UIViewController {
  private var done = false

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    guard !done else { return }
    done = true
    collect { [weak self] text in
      guard let self else { return }
      if let text, !text.isEmpty { self.openApp(with: text) }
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

  /// dale öffnen, der geteilte Inhalt steckt im Link (keine App Group nötig).
  private func openApp(with text: String) {
    var c = URLComponents()
    c.scheme = "com.masdjedi.loclspots"
    c.host = "share"
    c.queryItems = [URLQueryItem(name: "text", value: String(text.prefix(1000)))]
    guard let url = c.url else { return }
    // Erweiterungen dürfen UIApplication nicht direkt nutzen: über die
    // Responder-Kette die App finden und open(_:options:completionHandler:) aufrufen.
    let sel = NSSelectorFromString("openURL:options:completionHandler:")
    var responder: UIResponder? = self
    while let r = responder {
      if r.responds(to: sel), let imp = r.method(for: sel) {
        typealias Open = @convention(c) (AnyObject, Selector, URL, [String: Any], ((Bool) -> Void)?) -> Void
        unsafeBitCast(imp, to: Open.self)(r, sel, url, [:], nil)
        return
      }
      responder = r.next
    }
  }
}
