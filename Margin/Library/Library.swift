import MarginCore
import SwiftUI

/// Each reading is one JSON file. Text is small, so this stays tiny on disk and needs no database.
@MainActor @Observable
final class Library {
    private(set) var readings: [Reading] = []
    var importing = false
    var problem: String?
    /// Set after an import so the new reading opens straight away.
    var justAdded: UUID?

    private let folder: URL = {
        let u = URL.applicationSupportDirectory.appending(path: "Readings", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    init() {
        #if DEBUG
        if CommandLine.arguments.contains("-demo") {
            readings = [Sample.reading(annotated: CommandLine.arguments.contains("-annotated"))]
            return
        }
        #endif
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        readings = files.filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(Reading.self, from: Data(contentsOf: $0)) }
            .sorted { $0.addedAt > $1.addedAt }
        if readings.isEmpty, !UserDefaults.standard.bool(forKey: "seeded") {
            UserDefaults.standard.set(true, forKey: "seeded")
            save(Sample.reading(annotated: false))
        }
    }

    func save(_ r: Reading) {
        if let i = readings.firstIndex(where: { $0.id == r.id }) { readings[i] = r } else { readings.insert(r, at: 0) }
        do {
            try JSONEncoder().encode(r).write(to: file(r.id), options: .atomic)
        } catch {
            problem = "Couldn't save “\(r.title)”. \(error.localizedDescription)"
        }
    }

    func delete(_ r: Reading) {
        readings.removeAll { $0.id == r.id }
        try? FileManager.default.removeItem(at: file(r.id))
    }

    private func file(_ id: UUID) -> URL { folder.appending(path: "\(id.uuidString).json") }

    // MARK: Adding

    @discardableResult
    func add(_ work: @escaping () async throws -> Reading) async -> Bool {
        importing = true
        defer { importing = false }
        do {
            let r = try await work()
            guard r.paragraphs.contains(where: { $0.text.count > 1 }) else { throw ImportFailure.noText }
            save(r)
            justAdded = r.id
            return true
        } catch is CancellationError {
        } catch {
            problem = error.localizedDescription
        }
        return false
    }

    func importFile(_ url: URL) async {
        await add {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            return try await Importer.file(url)
        }
    }

    /// Picks up whatever the share sheet left for us.
    func collectShared() async {
        guard !importing, let inbox = SharedInbox.folder,
              let items = try? FileManager.default.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil) else { return }
        for item in items.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            if item.pathExtension == "link" {
                let text = (try? String(contentsOf: item, encoding: .utf8)) ?? ""
                // Saved while offline? Keep it for next time.
                if let u = URL(string: text), await !add({ try await Importer.link(u) }), problem == ImportFailure.unreachable.localizedDescription { continue }
            } else {
                await importFile(item)
            }
            try? FileManager.default.removeItem(at: item)
        }
    }
}

enum ImportFailure: LocalizedError {
    case noText, unsupported, googleSignIn, locked, unreachable
    var errorDescription: String? {
        switch self {
        case .noText: "No readable text was found. If this is a photo or scan, try again with the page flat and well lit."
        case .unsupported: "Margin can open PDFs, Word files (.docx), text files and images."
        case .googleSignIn: "This Google Doc is private. In the Google Docs app, tap ⋯ > Share & export > Send a copy > Word, then choose Margin."
        case .locked: "This PDF is password protected. Unlock it in Files first."
        case .unreachable: "That page couldn't be loaded. Check the link and your connection."
        }
    }
}
