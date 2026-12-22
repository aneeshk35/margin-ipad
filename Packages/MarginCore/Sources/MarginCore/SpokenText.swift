import Foundation

/// What gets said aloud for a sentence, and how it maps back to the text on screen.
/// Citations and links are painful to hear, so they stay visible but aren't spoken.
public struct SpokenText: Sendable, Equatable {
    public let text: String
    private struct Piece: Sendable, Equatable { let spoken: Int; let source: Int; let length: Int }
    private let pieces: [Piece]

    private static let skips: [NSRegularExpression] = [
        #"\s*\[\s*\d+(?:\s*[,–-]\s*\d+)*\s*\]"#,                                   // [3], [3, 4], [3–5]
        #"\s*\((?:see |e\.g\.,? |cf\. )?[^()]{0,120}?\b(?:1[89]|20)\d{2}[a-z]?(?:,\s*pp?\.\s*[\d–-]+)?(?:;[^()]{0,160})?\)"#, // (Smith, 2019, p. 4)
        #"\s*\(\s*pp?\.\s*\d+(?:\s*[–-]\s*\d+)?\s*\)"#,                            // (p. 12)
        #"\s*\(?https?://[^\s)]+\)?"#,
    ].map { try! NSRegularExpression(pattern: $0) }

    public init(_ source: String, skipCitations: Bool = true) {
        let ns = source as NSString
        var cut = IndexSet()
        if skipCitations {
            for re in Self.skips {
                for m in re.matches(in: source, range: NSRange(location: 0, length: ns.length)) {
                    // "(1914)" or "(in 1968)" carries meaning; a citation names someone.
                    let hit = ns.substring(with: m.range)
                    if hit.contains("("), !hit.contains("http"), !Self.looksLikeCitation(hit) { continue }
                    cut.insert(integersIn: m.range.location..<(m.range.location + m.range.length))
                }
            }
        }
        var out = "", pieces: [Piece] = [], at = 0
        let keep = IndexSet(integersIn: 0..<max(ns.length, 0)).subtracting(cut)
        for r in keep.rangeView {
            let part = ns.substring(with: NSRange(location: r.lowerBound, length: r.count))
            pieces.append(Piece(spoken: at, source: r.lowerBound, length: r.count))
            out += part
            at += r.count
        }
        text = out
        self.pieces = pieces
    }

    private static func looksLikeCitation(_ s: String) -> Bool {
        if s.range(of: #"\(\s*pp?\."#, options: .regularExpression) != nil { return true }
        return s.range(of: #"\p{Lu}[\p{L}'’-]+[^()]*,\s*(?:1[89]|20)\d{2}"#, options: .regularExpression) != nil
            || s.contains("et al.")
    }

    /// Converts a range of spoken text to the matching range in the source sentence.
    public func sourceRange(for spoken: NSRange) -> NSRange? {
        guard let piece = pieces.last(where: { $0.spoken <= spoken.location }),
              spoken.location < piece.spoken + piece.length else { return nil }
        let start = piece.source + spoken.location - piece.spoken
        let length = min(spoken.length, piece.spoken + piece.length - spoken.location)
        return NSRange(location: start, length: length)
    }

    public var isSpeakable: Bool { text.contains { $0.isLetter || $0.isNumber } }
}
