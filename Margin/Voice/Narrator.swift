import AVFoundation
import MarginCore

/// Reads one sentence at a time and reports the exact word being spoken.
@MainActor
final class Narrator: NSObject, AVSpeechSynthesizerDelegate {
    var onSentence: (Int) -> Void = { _ in }
    var onWord: (TextSpan) -> Void = { _ in }
    var onFinish: () -> Void = {}
    var onReplyDone: () -> Void = {}

    private let synth = AVSpeechSynthesizer()
    /// Holds the utterance so its identity can't be reused while the job is live.
    private struct Job { let utterance: AVSpeechUtterance; let sentence: Sentence; let spoken: SpokenText }
    private var jobs: [ObjectIdentifier: Job] = [:]
    private var queue: [Sentence] = []
    private var reply: AVSpeechUtterance?
    private var log: [(at: Date, text: String)] = []
    private var speed = 1.0, voiceID: String?, skipCitations = true

    override init() {
        super.init()
        synth.delegate = self
        synth.usesApplicationAudioSession = true
    }

    /// What the microphone may have overheard in the last few seconds.
    var recentlySpoken: String {
        // The newest entry always counts: a long sentence can outlast the window.
        (log.dropLast().filter { $0.at.timeIntervalSinceNow > -14 } + log.suffix(1)).map(\.text).joined(separator: " ")
    }

    func read(_ sentences: ArraySlice<Sentence>, speed: Double, voiceID: String?, skipCitations: Bool) {
        halt()
        self.speed = speed; self.voiceID = voiceID; self.skipCitations = skipCitations
        queue = Array(sentences)
        // One ahead keeps it gapless without committing to a whole document.
        enqueue(); enqueue()
        if jobs.isEmpty { onFinish() }
    }

    func say(_ text: String, speed: Double, voiceID: String?) {
        halt()
        let u = utterance(text, speed, voiceID)
        reply = u
        log.append((Date(), text))
        synth.speak(u)
    }

    func halt() {
        // Forget the jobs first so their late callbacks are ignored.
        jobs = [:]; queue = []; reply = nil
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
    }

    private func enqueue() {
        while !queue.isEmpty {
            let s = queue.removeFirst()
            let spoken = SpokenText(s.text, skipCitations: skipCitations)
            guard spoken.isSpeakable else { continue }
            let u = utterance(spoken.text, speed, voiceID)
            if let next = queue.first, next.paragraph != s.paragraph { u.postUtteranceDelay = 0.35 }
            jobs[ObjectIdentifier(u)] = Job(utterance: u, sentence: s, spoken: spoken)
            synth.speak(u)
            return
        }
    }

    private func utterance(_ text: String, _ speed: Double, _ voiceID: String?) -> AVSpeechUtterance {
        let u = AVSpeechUtterance(string: text)
        u.voice = voiceID.flatMap(AVSpeechSynthesisVoice.init(identifier:)) ?? Self.bestVoice
        // The rate scale isn't linear: 0.5 is normal and small steps above it are large.
        u.rate = Float(speed <= 1 ? 0.5 * speed : 0.5 + (speed - 1) * 0.12)
        return u
    }

    static var voices: [AVSpeechSynthesisVoice] {
        let english = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice) }
        return english.sorted { ($0.quality.rawValue, $1.name) > ($1.quality.rawValue, $0.name) }
    }

    static let bestVoice: AVSpeechSynthesisVoice? = {
        let region = Locale.current.region?.identifier ?? "US"
        let good = voices.filter { $0.quality != .default }
        return good.first { $0.language.hasSuffix(region) } ?? good.first ?? AVSpeechSynthesisVoice(language: "en-\(region)") ?? AVSpeechSynthesisVoice(language: "en-US")
    }()

    // MARK: Delegate

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) {
        let id = ObjectIdentifier(u)
        Task { @MainActor in
            guard let job = self.jobs[id] else { return }
            self.log.append((Date(), job.spoken.text))
            if self.log.count > 12 { self.log.removeFirst() }
            self.onSentence(job.sentence.index)
        }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, willSpeakRangeOfSpeechString r: NSRange, utterance u: AVSpeechUtterance) {
        let id = ObjectIdentifier(u)
        Task { @MainActor in
            guard let job = self.jobs[id], let src = job.spoken.sourceRange(for: r) else { return }
            self.onWord(TextSpan(location: job.sentence.span.location + src.location, length: src.length))
        }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        let id = ObjectIdentifier(u)
        Task { @MainActor in
            if let r = self.reply, ObjectIdentifier(r) == id { self.reply = nil; self.onReplyDone(); return }
            guard self.jobs.removeValue(forKey: id) != nil else { return }
            self.enqueue()
            if self.jobs.isEmpty { self.onFinish() }
        }
    }
}
