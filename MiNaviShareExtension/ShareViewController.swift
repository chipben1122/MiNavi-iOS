import UIKit
import UniformTypeIdentifiers

/// iOS Share Extension: Xuất hiện trực tiếp trong menu "Chia sẻ" / "Chia sẻ chỉ đường" của Google Maps & Apple Maps!
/// Khi vợ bạn bấm Chia sẻ trong Google Maps -> chạm biểu tượng "MiNavi Chỉ đường",
/// Extension này tự gom link & tên điểm đến rồi đánh thức ngay ứng dụng chính MiNavi qua `minavi://share?payload=...`
/// (Không cần quyền App Groups trả phí — tương thích 100% với Apple ID miễn phí khi cài bằng Sideloadly / AltStore!).
final class ShareViewController: UIViewController {

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        handleIncomingShare()
    }

    private func handleIncomingShare() {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem], !items.isEmpty else {
            closeExtension()
            return
        }

        let group = DispatchGroup()
        let lock = NSLock()
        var collectedParts: [String] = []

        for item in items {
            if let attrText = item.attributedContentText?.string,
               !attrText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lock.lock()
                collectedParts.append(attrText)
                lock.unlock()
            }

            guard let attachments = item.attachments else { continue }
            for provider in attachments {
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    group.enter()
                    provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { data, _ in
                        defer { group.leave() }
                        var urlStr: String?
                        if let url = data as? URL {
                            urlStr = url.absoluteString
                        } else if let nsUrl = data as? NSURL {
                            urlStr = nsUrl.absoluteString
                        } else if let str = data as? String {
                            urlStr = str
                        }
                        if let s = urlStr, !s.isEmpty {
                            lock.lock()
                            collectedParts.append(s)
                            lock.unlock()
                        }
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    group.enter()
                    provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { data, _ in
                        defer { group.leave() }
                        if let text = data as? String, !text.isEmpty {
                            lock.lock()
                            collectedParts.append(text)
                            lock.unlock()
                        }
                    }
                }
            }
        }

        group.notify(queue: .main) { [weak self] in
            guard let self = self else { return }
            let combined = self.deduplicateLines(collectedParts).joined(separator: "\n")
            if !combined.isEmpty {
                self.launchHostApp(withPayload: combined)
            } else {
                self.closeExtension()
            }
        }
    }

    private func deduplicateLines(_ parts: [String]) -> [String] {
        var result: [String] = []
        for p in parts {
            let trimmed = p.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && !result.contains(trimmed) {
                result.append(trimmed)
            }
        }
        return result
    }

    private func launchHostApp(withPayload payload: String) {
        var comps = URLComponents()
        comps.scheme = "minavi"
        comps.host = "share"
        comps.queryItems = [
            URLQueryItem(name: "payload", value: payload),
            URLQueryItem(name: "autostart", value: "1")
        ]

        guard let targetURL = comps.url else {
            closeExtension()
            return
        }

        // Mở thẳng ứng dụng chính MiNavi thông qua UIApplication responder chain trên iOS 16/17/18+
        var responder: UIResponder? = self
        let openSelector = NSSelectorFromString("openURL:")
        while let current = responder {
            if let app = current as? UIApplication {
                app.open(targetURL, options: [:]) { [weak self] _ in
                    self?.closeExtension()
                }
                return
            }
            if current.responds(to: openSelector) {
                _ = current.perform(openSelector, with: targetURL)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                    self?.closeExtension()
                }
                return
            }
            responder = current.next
        }

        closeExtension()
    }

    private func closeExtension() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}
