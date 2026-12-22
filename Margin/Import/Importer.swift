import MarginCore
import PDFKit
import UIKit
import Vision

enum Importer {
    static func file(_ url: URL) async throws -> Reading {
        let title = url.deletingPathExtension().lastPathComponent
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        switch url.pathExtension.lowercased() {
        case "pdf": return try await pdf(data, title: title)
        case "docx": return try word(data, title: title)
        case "txt", "md", "text":
            return Reading(title: title, kind: .text, paragraphs: PlainText.paragraphs(from: String(decoding: data, as: UTF8.self)))
        default:
            guard let image = UIImage(data: data) else { throw ImportFailure.unsupported }
            return try await scan([image], title: title)
        }
    }

    static func word(_ data: Data, title: String) throws -> Reading {
        Reading(title: title, kind: .word, paragraphs: try WordReader.paragraphs(from: data))
    }

    static func pdf(_ data: Data, title: String, source: String? = nil) async throws -> Reading {
        try await Task.detached(priority: .userInitiated) {
            guard let doc = PDFDocument(data: data) else { throw ImportFailure.unsupported }
            guard !doc.isLocked else { throw ImportFailure.locked }
            var pages: [String] = [], scanned = 0
            for i in 0..<doc.pageCount {
                try Task.checkCancellation()
                guard let page = doc.page(at: i) else { pages.append(""); continue }
                let text = page.string ?? ""
                if text.filter(\.isLetter).count >= 40 { pages.append(text); continue }
                // No text layer: this page is a picture of text. One at a time keeps memory low.
                let recognised = try autoreleasepool { () -> String in
                    let box = page.bounds(for: .cropBox)
                    let scale = 2200 / max(box.width, box.height, 1)
                    let image = page.thumbnail(of: CGSize(width: box.width * scale, height: box.height * scale), for: .cropBox)
                    return try recognise(image)
                }
                if !recognised.isEmpty { scanned += 1 }
                pages.append(recognised.isEmpty ? text : recognised)
            }
            let meta = (doc.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
            let useful = meta.count > 8 && !meta.lowercased().contains("microsoft word") && !meta.contains(".")
            return Reading(title: useful ? meta : title, kind: scanned > pages.count / 2 ? .scan : .pdf,
                           sourceURL: source, paragraphs: PageCleaner.paragraphs(fromPages: pages))
        }.value
    }

    static func scan(_ images: [UIImage], title: String) async throws -> Reading {
        try await Task.detached(priority: .userInitiated) {
            let pages = try images.map { image in try autoreleasepool { try recognise(image) } }
            return Reading(title: title, kind: .scan, paragraphs: PageCleaner.paragraphs(fromPages: pages))
        }.value
    }

    private static func recognise(_ image: UIImage) throws -> String {
        guard let cg = image.cgImage else { return "" }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(cgImage: cg, orientation: .init(image.imageOrientation)).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    // MARK: Links

    static func link(_ url: URL) async throws -> Reading {
        if url.host()?.hasSuffix("docs.google.com") == true { return try await googleDoc(url) }
        if url.pathExtension.lowercased() == "pdf" { return try await remotePDF(url) }
        return try await WebPage.load(url)
    }

    static func remotePDF(_ url: URL) async throws -> Reading {
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { throw ImportFailure.unreachable }
        return try await pdf(data, title: url.deletingPathExtension().lastPathComponent, source: url.absoluteString)
    }

    /// Works for docs shared as "anyone with the link". Private ones redirect to a sign-in page.
    private static func googleDoc(_ url: URL) async throws -> Reading {
        let parts = url.pathComponents
        guard let d = parts.firstIndex(of: "d"), d + 1 < parts.count, parts.contains("document"),
              let export = URL(string: "https://docs.google.com/document/d/\(parts[d + 1])/export?format=docx") else { throw ImportFailure.unsupported }
        guard let (data, response) = try? await URLSession.shared.data(from: export) else { throw ImportFailure.unreachable }
        guard data.starts(with: [0x50, 0x4B]) else { throw ImportFailure.googleSignIn }
        var r = try word(data, title: response.suggestedFilename.map { ($0 as NSString).deletingPathExtension } ?? "Google Doc")
        r.sourceURL = url.absoluteString
        return r
    }
}

private extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        self = switch o {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        case .upMirrored: .upMirrored
        case .downMirrored: .downMirrored
        case .leftMirrored: .leftMirrored
        case .rightMirrored: .rightMirrored
        @unknown default: .up
        }
    }
}
