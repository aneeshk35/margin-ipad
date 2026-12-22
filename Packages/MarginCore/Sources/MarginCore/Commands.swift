import Foundation

public enum HighlightTarget: Equatable, Sendable {
    case current
    case previous(Int)      // "the last two sentences"
    case paragraph
    case about(String)      // "the part about factory work"
}

public enum VoiceCommand: Equatable, Sendable {
    case highlight(HighlightTarget, MarkKind)
    case note(String)
    case removeLast
    case moveLastBack            // "no, the one before"
    case recolorLast(MarkKind)   // "make that evidence"
    case play, pause
    case repeatSentence
    case back(Int), forward(Int)
    case nextParagraph
    case zonedOut                // restart this paragraph
    case faster, slower
    case explain
    case define(String)
    case summarize
    /// Addressed to the app ("hey ...") but not a known phrase. Needs the language model.
    case ask(String)
}

/// Rules, not a model: instant, no memory, works on every iPad.
public enum CommandParser {
    private static let fillers: Set<String> = [
        "hey", "okay", "ok", "um", "uh", "so", "margin", "please", "can", "could", "you", "just", "wait", "oh", "yo", "and",
    ]
    private static let numbers = ["one": 1, "two": 2, "to": 2, "three": 3, "four": 4, "five": 5, "couple": 2, "few": 3]

    static func words(_ s: String) -> [String] {
        s.lowercased().replacingOccurrences(of: "’", with: "'")
            .split { !($0.isLetter || $0.isNumber || $0 == "'") }.map(String.init)
    }

    public static func parse(_ transcript: String) -> VoiceCommand? {
        let all = words(transcript)
        var start = 0
        while start < all.count, fillers.contains(all[start]) { start += 1 }
        let w = Array(all[start...])
        guard !w.isEmpty else { return nil }
        if let c = match(w) { return c }
        // Leftover room noise can precede a real command, so accept the unmistakable ones anywhere.
        for i in w.indices.dropFirst() where ["highlight", "underline"].contains(w[i]) && i + 1 < w.count
            && ["this", "that", "the"].contains(w[i + 1]) {
            return match(Array(w[i...]))
        }
        if let hey = all.firstIndex(where: { $0 == "hey" || $0 == "margin" }), all.count - hey >= 3 {
            return .ask(w.joined(separator: " "))
        }
        return nil
    }

    private static func match(_ w: [String]) -> VoiceCommand? {
        let s = w.joined(separator: " ")
        func starts(_ options: String...) -> Bool { options.contains { s == $0 || s.hasPrefix($0 + " ") } }
        func exactly(_ options: String...) -> Bool { options.contains(s) }

        if starts("undo", "remove that", "delete that", "remove highlight", "unhighlight", "never mind", "nevermind", "scratch that") { return .removeLast }
        if starts("no the one before", "not that one", "the one before", "the sentence before", "no before that", "i meant the one before") { return .moveLastBack }
        if starts("make that", "make it", "mark that as", "change that to", "change it to"), let k = kind(in: w) { return .recolorLast(k) }

        if ["highlight", "underline", "mark", "save", "highlights", "highlighted"].contains(w[0]) {
            let rest = Array(w.dropFirst())
            // "save" and "mark" are ordinary words. Only treat them as commands when they point at something.
            if ["mark", "save"].contains(w[0]), !["this", "that", "the", "it"].contains(rest.first ?? "") { return nil }
            return .highlight(target(rest), kind(in: rest) ?? .key)
        }
        if starts("this is", "that's", "that is"), w.count <= 6, let k = kind(in: w) { return .highlight(.current, k) }

        for p in ["add a note that", "add a note saying", "add a note", "add note", "make a note that", "make a note", "take a note", "note that", "note to self", "note"] where starts(p) {
            return .note(w.dropFirst(p.split(separator: " ").count).joined(separator: " "))
        }

        if exactly("pause", "stop", "stop reading", "hold on", "pause reading", "shut up", "be quiet") { return .pause }
        if exactly("play", "resume", "continue", "keep going", "go on", "start", "start reading", "keep reading", "read", "go") { return .play }
        if starts("i zoned out", "i spaced out", "i wasn't listening", "i was not listening", "i wasn't paying attention", "i lost focus", "i missed that", "i got distracted", "start the paragraph over", "restart the paragraph", "where was i", "wasn't listening", "zoned out") { return .zonedOut }
        if starts("repeat", "say that again", "read that again", "come again", "one more time", "what was that", "again") { return .repeatSentence }
        if starts("next paragraph", "skip this paragraph", "skip the paragraph", "skip paragraph") { return .nextParagraph }
        if starts("go back", "back up", "rewind", "previous sentence") { return .back(count(in: w) ?? 1) }
        if exactly("back") { return .back(1) }
        if starts("skip", "next sentence", "go forward", "skip ahead"), w.count <= 4 { return .forward(count(in: w) ?? 1) }
        if starts("faster", "speed up", "go faster", "read faster") { return .faster }
        if starts("slower", "slow down", "go slower", "read slower") { return .slower }

        if starts("summarize", "sum up", "recap", "give me a summary", "what did i miss", "catch me up", "what happened so far") { return .summarize }
        if starts("explain this", "explain that", "explain", "what does that mean", "what does this mean", "what did that mean", "i don't get it", "i don't understand", "break that down", "simplify that", "simplify this") { return .explain }
        if starts("define"), w.count > 1 { return .define(w.dropFirst().joined(separator: " ")) }
        if starts("what does", "what do"), w.last == "mean", w.count >= 4 { return .define(w[2..<(w.count - 1)].joined(separator: " ")) }
        return nil
    }

    private static func target(_ w: [String]) -> HighlightTarget {
        let s = w.joined(separator: " ")
        for p in ["the part about ", "the part where ", "the bit about ", "the section about ", "the sentence about ", "the part on ", "where it says ", "where they say ", "the part that says "] {
            if let r = s.range(of: p) {
                let topic = String(s[r.upperBound...])
                if !topic.isEmpty { return .about(topic) }
            }
        }
        if w.contains("paragraph") { return .paragraph }
        if w.contains("last") || w.contains("previous") || w.contains("sentences") { return .previous(count(in: w) ?? 1) }
        return .current
    }

    private static func count(in w: [String]) -> Int? {
        for x in w { if let n = Int(x) ?? numbers[x], n > 0, n < 20 { return n } }
        return nil
    }

    static func kind(in w: [String]) -> MarkKind? {
        for x in w {
            switch x {
            case "evidence", "proof", "quote", "green", "support": return .evidence
            case "question", "confusing", "confused", "blue", "unclear": return .question
            case "disagree", "wrong", "pink", "red", "counterargument": return .disagree
            case "important", "main", "key", "yellow", "thesis", "claim": return .key
            default: continue
            }
        }
        return nil
    }

    /// How long to wait after the last word before acting. Notes need room to breathe.
    public static func settleDelay(for transcript: String) -> TimeInterval {
        switch parse(transcript) {
        case .note: 1.8
        case .ask: 1.3
        case .define: 1.0
        case nil: 1.6
        case .highlight(.about, _): 1.1
        default: 0.55
        }
    }
}

/// The microphone hears the app reading. Since the app knows exactly what it said,
/// it can subtract those words before looking for a command.
public enum EchoGuard {
    public static func strip(_ transcript: String, recentlySpoken: String, minimumRun: Int = 3) -> String {
        let heard = CommandParser.words(transcript), said = CommandParser.words(recentlySpoken)
        guard heard.count > 0, said.count >= minimumRun else { return heard.joined(separator: " ") }
        var kept: [String] = [], i = 0
        while i < heard.count {
            var best = 0
            for j in said.indices where said[j] == heard[i] {
                var n = 0
                while i + n < heard.count, j + n < said.count, heard[i + n] == said[j + n] { n += 1 }
                best = max(best, n)
            }
            // Everything heard being an echo counts even when it's short.
            if best >= minimumRun || (best == heard.count && best >= 2) { i += best } else { kept.append(heard[i]); i += 1 }
        }
        return kept.joined(separator: " ")
    }
}
