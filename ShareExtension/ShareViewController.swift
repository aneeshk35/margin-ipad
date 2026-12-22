import UIKit
import UniformTypeIdentifiers

/// Saves a link or file for Margin and closes. The app imports it next time it opens.
final class ShareViewController: UIViewController {
    private let label = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        label.font = .preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.textAlignment = .center
        label.text = "Saving…"
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
        ])
        Task {
            let saved = await save()
            label.text = saved ? "Saved. Open Margin to start reading." : "Margin can't read this kind of item."
            UIAccessibility.post(notification: .announcement, argument: label.text)
            try? await Task.sleep(for: .seconds(saved ? 1.1 : 2.2))
            extensionContext?.completeRequest(returningItems: nil)
        }
    }

    private func save() async -> Bool {
        guard let inbox = SharedInbox.folder else { return false }
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        let word = "org.openxmlformats.wordprocessingml.document"
        var saved = false
        for p in providers {
            if let type = [UTType.pdf.identifier, word, UTType.image.identifier, UTType.plainText.identifier].first(where: { t in
                p.hasItemConformingToTypeIdentifier(t) && !(t == UTType.plainText.identifier && p.hasItemConformingToTypeIdentifier(UTType.url.identifier))
            }) {
                if await copy(p, type, to: inbox) { saved = true }
            } else if p.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                      let url = try? await p.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL, url.scheme?.hasPrefix("http") == true {
                let file = inbox.appending(path: "\(Date().timeIntervalSince1970).link")
                if (try? url.absoluteString.write(to: file, atomically: true, encoding: .utf8)) != nil { saved = true }
            }
        }
        return saved
    }

    private func copy(_ p: NSItemProvider, _ type: String, to inbox: URL) async -> Bool {
        await withCheckedContinuation { c in
            p.loadFileRepresentation(forTypeIdentifier: type) { url, _ in
                guard let url else { return c.resume(returning: false) }
                var target = inbox.appending(path: url.lastPathComponent), n = 2
                while FileManager.default.fileExists(atPath: target.path) {
                    target = inbox.appending(path: "\(url.deletingPathExtension().lastPathComponent) \(n).\(url.pathExtension)")
                    n += 1
                }
                c.resume(returning: (try? FileManager.default.copyItem(at: url, to: target)) != nil)
            }
        }
    }
}
