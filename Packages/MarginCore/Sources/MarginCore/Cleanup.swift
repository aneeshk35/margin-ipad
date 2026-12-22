import Foundation

/// Turns raw lines from PDFs and OCR into paragraphs worth listening to.
public enum PageCleaner {
    public static func paragraphs(fromPages pages: [String]) -> [Paragraph] {
        let lines = pages.map { $0.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) } }
        let repeated = repeatedEdges(lines)
        var out: [Paragraph] = []
        for (p, pageLines) in lines.enumerated() {
            let body = strip(pageLines, repeated: repeated)
            let widths = body.map(\.count).filter { $0 > 0 }.sorted()
            let typical = widths.isEmpty ? 0 : widths[widths.count * 3 / 4]
            var current = ""
            func flush() {
                let t = current.trimmingCharacters(in: .whitespaces)
                if !t.isEmpty { append(Paragraph(t, isHeading: isHeading(t), page: p + 1), to: &out) }
                current = ""
            }
            for line in body {
                if line.isEmpty { flush(); continue }
                if current.isEmpty { current = line }
                else if current.hasSuffix("-"), let f = line.first, f.isLowercase { current.removeLast(); current += line }
                else { current += " " + line }
                // A short line that ends a sentence is the end of a paragraph.
                if line.count < typical * 7 / 10, let l = line.last, ".!?\"”:".contains(l) { flush() }
                else if current == line, isHeading(line), line.count < typical * 7 / 10 { flush() }
            }
            flush()
        }
        return out
    }

    /// Joins a paragraph that was cut in half by a page break.
    private static func append(_ p: Paragraph, to out: inout [Paragraph]) {
        if let last = out.last, last.page != p.page, !last.isHeading,
           let end = last.text.last, !".!?\"”:)".contains(end), let first = p.text.first, first.isLowercase {
            let hyphen = end == "-"
            out[out.count - 1].text = (hyphen ? String(last.text.dropLast()) : last.text + " ") + p.text
        } else { out.append(p) }
    }

    private static func key(_ s: String) -> String { s.lowercased().filter { $0.isLetter } }

    /// Running headers and footers: the same words near the edge of several pages.
    private static func repeatedEdges(_ pages: [[String]]) -> Set<String> {
        guard pages.count >= 3 else { return [] }
        var seen: [String: Int] = [:]
        for lines in pages {
            let full = lines.filter { !$0.isEmpty }
            for k in Set((full.prefix(2) + full.suffix(2)).map(key)) where k.count >= 3 { seen[k, default: 0] += 1 }
        }
        return Set(seen.filter { $0.value >= max(2, pages.count * 2 / 5) }.keys)
    }

    private static func strip(_ lines: [String], repeated: Set<String>) -> [String] {
        let filled = lines.indices.filter { !lines[$0].isEmpty }
        let edges = Set(filled.prefix(2) + filled.suffix(2))
        return lines.enumerated().filter { i, l in
            guard edges.contains(i), !l.isEmpty else { return true }
            if repeated.contains(key(l)) { return false }
            return l.range(of: #"^(?:page\s*)?[-–]?\s*\d{1,4}\s*[-–]?(?:\s*(?:of|/)\s*\d{1,4})?$"#, options: [.regularExpression, .caseInsensitive]) == nil
        }.map(\.1)
    }

    static func isHeading(_ s: String) -> Bool {
        guard s.count <= 80, s.split(separator: " ").count <= 12, let l = s.last, !".,;:!?".contains(l),
              let f = s.first, f.isUppercase || f.isNumber else { return false }
        return true
    }
}

public enum PlainText {
    public static func paragraphs(from s: String) -> [Paragraph] {
        let normal = s.replacingOccurrences(of: "\r\n", with: "\n")
        let blocks = normal.contains("\n\n") ? normal.components(separatedBy: "\n\n") : normal.components(separatedBy: "\n")
        return blocks.map { $0.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.map { Paragraph($0, isHeading: PageCleaner.isHeading($0)) }
    }
}
