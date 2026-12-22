import Foundation
#if canImport(NaturalLanguage)
import NaturalLanguage
#endif

/// The full text of a reading plus where every paragraph and sentence sits in it.
public struct TextMap: Sendable {
    public static let separator = "\n\n"
    public let text: String
    public let paragraphs: [Paragraph]
    public let paragraphSpans: [TextSpan]
    public let sentences: [Sentence]

    public init(paragraphs: [Paragraph]) {
        self.paragraphs = paragraphs
        var spans: [TextSpan] = [], sentences: [Sentence] = []
        var offset = 0
        for (p, para) in paragraphs.enumerated() {
            let ns = para.text as NSString
            spans.append(TextSpan(location: offset, length: ns.length))
            for r in Self.sentenceRanges(in: para.text) {
                sentences.append(Sentence(index: sentences.count,
                                          span: TextSpan(location: offset + r.location, length: r.length),
                                          paragraph: p, text: ns.substring(with: r)))
            }
            offset += ns.length + (Self.separator as NSString).length
        }
        text = paragraphs.map(\.text).joined(separator: Self.separator)
        paragraphSpans = spans
        self.sentences = sentences
    }

    public func string(in span: TextSpan) -> String {
        let ns = text as NSString
        guard span.location >= 0, span.end <= ns.length else { return "" }
        return ns.substring(with: span.nsRange)
    }

    public func sentenceIndex(at offset: Int) -> Int? {
        guard !sentences.isEmpty else { return nil }
        var lo = 0, hi = sentences.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if sentences[mid].span.location <= offset { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    public func sentences(inParagraph p: Int) -> [Sentence] { sentences.filter { $0.paragraph == p } }

    public func span(fromSentence a: Int, through b: Int) -> TextSpan? {
        guard !sentences.isEmpty else { return nil }
        let lo = max(0, min(a, b)), hi = min(sentences.count - 1, max(a, b))
        guard lo <= hi else { return nil }
        return sentences[lo].span.union(sentences[hi].span)
    }

    public func page(at offset: Int) -> Int? {
        paragraphSpans.lastIndex { $0.location <= offset }.flatMap { paragraphs[$0].page }
    }

    // MARK: Sentence splitting

    /// Endings that look like a full stop but aren't. Academic text is full of these.
    private static let abbreviations: Set<String> = [
        "al.", "dr.", "mr.", "mrs.", "ms.", "prof.", "p.", "pp.", "vol.", "no.", "fig.", "figs.", "eq.",
        "vs.", "e.g.", "i.e.", "cf.", "ca.", "ed.", "eds.", "st.", "ch.", "sec.", "approx.",
    ]

    static func sentenceRanges(in text: String) -> [NSRange] {
        let ns = text as NSString
        var out: [NSRange] = []
        for range in rawSentences(in: text) {
            var r = range
            while r.length > 0, let u = UnicodeScalar(ns.character(at: r.location + r.length - 1)),
                  CharacterSet.whitespacesAndNewlines.contains(u) { r.length -= 1 }
            guard r.length > 0 else { continue }
            if let last = out.last, endsMidSentence(ns.substring(with: last)) {
                out[out.count - 1] = NSUnionRange(last, r)
            } else {
                out.append(r)
            }
        }
        return out
    }

    private static func rawSentences(in text: String) -> [NSRange] {
        #if canImport(NaturalLanguage)
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        return tokenizer.tokens(for: text.startIndex..<text.endIndex).map { NSRange($0, in: text) }
        #else
        // Only so the logic can be tested away from Apple platforms.
        let re = try! NSRegularExpression(pattern: #"[^.!?]*[.!?]+["”)]*\s*|[^.!?]+$"#)
        return re.matches(in: text, range: NSRange(text.startIndex..., in: text)).map(\.range)
        #endif
    }

    private static func endsMidSentence(_ s: String) -> Bool {
        guard let word = s.split(whereSeparator: \.isWhitespace).last?.lowercased() else { return false }
        let bare = word.trimmingCharacters(in: CharacterSet(charactersIn: "([\"“"))
        return abbreviations.contains(bare)
    }
}
