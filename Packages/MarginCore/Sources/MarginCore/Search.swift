import Foundation

public enum PassageFinder {
    static let stop: Set<String> = ["the", "a", "an", "of", "to", "in", "on", "and", "or", "is", "are", "was", "were", "it", "that", "this", "they", "their", "for", "with", "as", "by", "be", "at", "from", "about", "how", "his", "her", "its", "he", "she", "we", "you", "i", "not", "but", "has", "have", "had", "which", "who", "what", "when", "where", "these", "those", "than", "then", "there", "can", "will", "would", "also", "into", "more", "says", "say", "talks"]

    static func stem(_ w: String) -> String {
        for suffix in ["ing", "ers", "ies", "ed", "er", "es", "s"] where w.count > suffix.count + 3 && w.hasSuffix(suffix) {
            return String(w.dropLast(suffix.count))
        }
        return w
    }

    static func terms(_ s: String) -> [String] { CommandParser.words(s).filter { !stop.contains($0) }.map(stem) }

    /// Best sentence for "the part about X". Ties go to whatever was read most recently.
    public static func find(_ topic: String, in map: TextMap, near current: Int) -> Int? {
        let wanted = Set(terms(topic))
        guard !wanted.isEmpty else { return nil }
        var best: (index: Int, score: Double)?
        for s in map.sentences {
            let hits = wanted.intersection(terms(s.text)).count
            guard hits > 0 else { continue }
            let distance = Double(abs(current - s.index)) + (s.index > current ? 5 : 0)
            let score = Double(hits) / Double(wanted.count) - min(distance, 200) * 0.001
            if score > (best?.score ?? 0) { best = (s.index, score) }
        }
        guard let best, best.score >= 0.4 else { return nil }
        return best.index
    }

    /// Picks the sentences that best cover the text's own vocabulary. The fallback on iPads without Apple's model.
    public static func keySentences(in sentences: [Sentence], count: Int = 3) -> [Sentence] {
        guard sentences.count > count else { return sentences }
        var frequency: [String: Int] = [:]
        for s in sentences { for t in Set(terms(s.text)) { frequency[t, default: 0] += 1 } }
        let scored = sentences.map { s -> (Sentence, Double) in
            let t = Set(terms(s.text))
            guard t.count >= 4 else { return (s, 0) }
            let sum = t.reduce(0.0) { $0 + Double((frequency[$1] ?? 1) - 1) }
            return (s, sum / pow(Double(t.count), 0.6))
        }
        return scored.sorted { $0.1 > $1.1 }.prefix(count).map(\.0).sorted { $0.index < $1.index }
    }
}
