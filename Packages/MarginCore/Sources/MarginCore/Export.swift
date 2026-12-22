import Foundation

public enum NotesExport {
    /// Markdown grouped by purpose, ready to paste into an essay outline.
    public static func markdown(for r: Reading, map: TextMap) -> String {
        var out = "# \(r.title)\n"
        if let u = r.sourceURL { out += "\(u)\n" }
        for kind in MarkKind.allCases {
            let marks = r.annotations.filter { $0.kind == kind }.sorted { $0.span.location < $1.span.location }
            guard !marks.isEmpty else { continue }
            out += "\n## \(kind.label)\n"
            for m in marks {
                let page = map.page(at: m.span.location).map { " (p. \($0))" } ?? ""
                let quote = map.string(in: m.span).replacingOccurrences(of: "\n\n", with: " ")
                out += "\n> \(quote)\(page)\n"
                if let n = m.note, !n.isEmpty { out += "\nMy note: \(n)\n" }
            }
        }
        return out
    }
}
