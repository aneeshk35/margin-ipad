import MarginCore
import SwiftUI
import WebKit

@MainActor
enum WebPage {
    static func extract(from web: WKWebView) async throws -> Reading {
        guard let file = Bundle.main.url(forResource: "article", withExtension: "js"),
              let js = try? String(contentsOf: file, encoding: .utf8),
              let result = try? await web.evaluateJavaScript(js) as? [String: Any],
              let blocks = result["blocks"] as? [[String: Any]] else { throw ImportFailure.noText }
        let paragraphs = blocks.compactMap { b -> Paragraph? in
            guard let t = b["text"] as? String else { return nil }
            return Paragraph(t, isHeading: b["heading"] as? Bool ?? false)
        }
        let title = result["title"] as? String ?? ""
        return Reading(title: title.isEmpty ? (web.url?.host() ?? "Web page") : title, kind: .web,
                       sourceURL: web.url?.absoluteString, paragraphs: paragraphs)
    }

    /// Loads a shared link off screen and reads it.
    static func load(_ url: URL) async throws -> Reading {
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 1024, height: 1366))
        let waiter = LoadWaiter()
        web.navigationDelegate = waiter
        try await withCheckedThrowingContinuation { c in
            waiter.continuation = c
            web.load(URLRequest(url: url, timeoutInterval: 30))
            waiter.timeout = Task { try? await Task.sleep(for: .seconds(35)); if !Task.isCancelled { waiter.finish(ImportFailure.unreachable) } }
        }
        // Many sites fill in the article just after loading.
        for attempt in 0..<4 {
            try await Task.sleep(for: .milliseconds(attempt == 0 ? 400 : 1000))
            if let r = try? await extract(from: web), r.paragraphs.count >= 3 { return r }
        }
        return try await extract(from: web)
    }

    private final class LoadWaiter: NSObject, WKNavigationDelegate {
        var continuation: CheckedContinuation<Void, Error>?
        var timeout: Task<Void, Never>?
        func finish(_ error: Error?) {
            timeout?.cancel()
            if let error { continuation?.resume(throwing: error) } else { continuation?.resume() }
            continuation = nil
        }
        func webView(_ w: WKWebView, didFinish n: WKNavigation!) { finish(nil) }
        func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { finish(ImportFailure.unreachable) }
        func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { finish(ImportFailure.unreachable) }
    }
}

/// A small browser, so pages behind a school or library sign-in can be read too.
struct BrowserView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var model = BrowserModel()
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            WebContainer(web: model.web)
                .overlay {
                    if !model.started {
                        ContentUnavailableView("Paste a link above", systemImage: "link",
                                               description: Text("Sign in here if the article needs it, then tap Read This."))
                            .background(.background)
                    }
                }
                .safeAreaInset(edge: .top) {
                    TextField("Article link", text: $address)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.webSearch)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($typing)
                        .onSubmit(go)
                        .padding(12)
                        .background(.bar)
                }
                .navigationTitle("Web article")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Read This") {
                            Task {
                                let web = model.web
                                let added = await library.add {
                                    if let u = web.url, u.pathExtension.lowercased() == "pdf" { return try await Importer.remotePDF(u) }
                                    return try await WebPage.extract(from: web)
                                }
                                if added { dismiss() }
                            }
                        }
                        .disabled(!model.started)
                    }
                }
                .onAppear { typing = true }
                .alert("Couldn't read this page", isPresented: Binding(get: { library.problem != nil }, set: { if !$0 { library.problem = nil } })) {
                    Button("OK") {}
                } message: { Text(library.problem ?? "") }
        }
    }

    private func go() {
        let t = address.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        let full = t.contains("://") ? t : "https://" + t
        guard let u = URL(string: full), let host = u.host(), host.contains(".") else { return }
        if host.hasSuffix("docs.google.com") {
            Task { if await library.add({ try await Importer.link(u) }) { dismiss() } }
        } else {
            model.started = true
            model.web.load(URLRequest(url: u))
        }
    }
}

@MainActor @Observable
private final class BrowserModel {
    let web = WKWebView()
    var started = false
}

private struct WebContainer: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web.allowsBackForwardNavigationGestures = true; return web }
    func updateUIView(_ v: WKWebView, context: Context) {}
}
