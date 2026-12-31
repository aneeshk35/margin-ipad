import MarginCore
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import VisionKit

struct LibraryView: View {
    @Environment(Library.self) private var library
    @State private var path: [UUID] = []
    @State private var sheet: Sheet?
    @State private var pickingFile = false
    @State private var pickingPhotos = false
    @State private var photos: [PhotosPickerItem] = []

    private enum Sheet: String, Identifiable { case browser, scanner, paste; var id: String { rawValue } }

    var body: some View {
        @Bindable var library = library
        NavigationStack(path: $path) {
            List {
                ForEach(library.readings) { r in
                    NavigationLink(value: r.id) { ReadingRow(reading: r) }
                        .swipeActions { Button("Delete", role: .destructive) { library.delete(r) } }
                        .contextMenu { Button("Delete", systemImage: "trash", role: .destructive) { library.delete(r) } }
                }
            }
            .listStyle(.plain)
            .dropDestination(for: URL.self) { urls, _ in
                Task {
                    for u in urls {
                        if u.isFileURL { await library.importFile(u) } else { await library.add { try await Importer.link(u) } }
                    }
                }
                return !urls.isEmpty
            }
            .overlay {
                if library.readings.isEmpty {
                    ContentUnavailableView("Nothing to read yet", systemImage: "doc.text",
                                           description: Text("Tap + to add an article, PDF, Word file or photo of a page."))
                }
            }
            .navigationTitle("Readings")
            .navigationDestination(for: UUID.self) { id in
                if let r = library.readings.first(where: { $0.id == id }) { ReaderView(reading: r) }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    if library.importing { ProgressView() } else {
                        Menu("Add reading", systemImage: "plus") {
                            Button("Web article", systemImage: "safari") { sheet = .browser }
                                .keyboardShortcut("n")
                            Button("PDF or Word file", systemImage: "doc") { pickingFile = true }
                                .keyboardShortcut("o")
                            if VNDocumentCameraViewController.isSupported {
                                Button("Scan pages", systemImage: "doc.viewfinder") { sheet = .scanner }
                            }
                            Button("Photos of pages", systemImage: "photo") { pickingPhotos = true }
                            Button("Paste text", systemImage: "doc.on.clipboard") { sheet = .paste }
                        }
                        .help("Add reading").accessibilityLabel("Add reading")
                    }
                }
            }
        }
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.pdf, .plainText, .image, UTType("org.openxmlformats.wordprocessingml.document")!]) { result in
            if case .success(let url) = result { Task { await library.importFile(url) } }
        }
        .photosPicker(isPresented: $pickingPhotos, selection: $photos, matching: .images)
        .onChange(of: photos) { _, items in
            guard !items.isEmpty else { return }
            photos = []
            Task {
                await library.add {
                    var images: [UIImage] = []
                    for i in items { if let d = try await i.loadTransferable(type: Data.self), let u = UIImage(data: d) { images.append(u) } }
                    return try await Importer.scan(images, title: Self.scanTitle)
                }
            }
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .browser: BrowserView()
            case .paste: PasteView()
            case .scanner:
                Scanner { images in
                    sheet = nil
                    if !images.isEmpty { Task { await library.add { try await Importer.scan(images, title: Self.scanTitle) } } }
                }.ignoresSafeArea()
            }
        }
        .onChange(of: library.justAdded) { _, id in
            if let id { path = [id]; library.justAdded = nil }
        }
        .alert("Something went wrong", isPresented: Binding(get: { library.problem != nil && sheet == nil }, set: { if !$0 { library.problem = nil } })) {
            Button("OK") {}
        } message: { Text(library.problem ?? "") }
        #if DEBUG
        .task { if CommandLine.arguments.contains("-open"), let r = library.readings.first { path = [r.id] } }
        #endif
    }

    private static var scanTitle: String { "Scan, " + Date.now.formatted(date: .abbreviated, time: .shortened) }
}

private struct ReadingRow: View {
    let reading: Reading
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(reading.title).font(.system(.title3, design: .serif)).lineLimit(2)
            Text(detail).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }

    private var detail: String {
        let source = switch reading.kind {
        case .web: reading.sourceURL.flatMap(URL.init(string:))?.host()?.replacingOccurrences(of: "www.", with: "") ?? "Web"
        case .pdf: "PDF"
        case .scan: "Scan"
        case .word: "Word"
        case .text: "Text"
        }
        let n = reading.annotations.count
        let state = reading.progress >= 0.99 ? "Finished" : reading.progress > 0 ? "\(Int(reading.progress * 100))% read" : "Not started"
        return [source, state, n == 0 ? nil : n == 1 ? "1 mark" : "\(n) marks"].compactMap { $0 }.joined(separator: "  ·  ")
    }
}

private struct PasteView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var text = ""
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TextField("Title", text: $title).font(.title3).padding()
                Divider()
                TextEditor(text: $text).padding(.horizontal, 12)
            }
            .navigationTitle("Paste text")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let r = Reading(title: title.isEmpty ? String(text.prefix(50)) : title, kind: .text, paragraphs: PlainText.paragraphs(from: text))
                        Task { await library.add { r }; dismiss() }
                    }.disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
