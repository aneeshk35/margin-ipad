import AudioToolbox
import AVFoundation
import MarginCore
import MediaPlayer
import NaturalLanguage
import SwiftUI

@MainActor @Observable
final class ReaderModel {
    private(set) var reading: Reading
    let map: TextMap
    private(set) var playing = false { didSet { UIApplication.shared.isIdleTimerDisabled = playing } }
    private(set) var sentence: Int
    private(set) var word: TextSpan?
    /// Short confirmation of what just happened.
    private(set) var toast: Toast?
    var reply: Reply?
    private(set) var thinking = false
    var editing: UUID?
    var lookup: String?
    let listener = Listener()

    struct Toast: Equatable { let id = UUID(); let text: String; var undo = false }
    struct Reply: Equatable { let title: String; let text: String }

    @ObservationIgnored private let narrator = Narrator()
    @ObservationIgnored private var timeline = ReadingTimeline()
    @ObservationIgnored private let library: Library
    @ObservationIgnored private let prefs: Preferences
    @ObservationIgnored private var lastMark: UUID?
    /// Marks as they were before each change, so undo reverses exactly one step.
    @ObservationIgnored private var history: [[MarginCore.Annotation]] = []
    @ObservationIgnored private var lastMarkSentence: Int?
    @ObservationIgnored private var resumeAfterReply = false
    @ObservationIgnored private var toastTimer: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init(reading: Reading, library: Library, prefs: Preferences) {
        self.reading = reading
        self.library = library
        self.prefs = prefs
        map = TextMap(paragraphs: reading.paragraphs)
        sentence = min(max(reading.position, 0), max(map.sentences.count - 1, 0))

        narrator.onSentence = { [weak self] i in self?.began(i) }
        narrator.onWord = { [weak self] w in self?.word = w }
        narrator.onFinish = { [weak self] in self?.finished() }
        narrator.onReplyDone = { [weak self] in
            guard let self, self.resumeAfterReply else { return }
            self.resumeAfterReply = false
            self.play()
        }
        listener.recentlySpoken = { [weak self] in self?.narrator.recentlySpoken ?? "" }
        listener.onCommand = { [weak self] c, t in self?.perform(c, saidAt: t) }
        listener.onNoteStarted = { [weak self] in
            guard let self, self.playing else { return }
            self.pause()
            self.resumeAfterReply = true
        }
    }

    func appear() {
        guard observers.isEmpty else { return }
        connectRemote()
        let c = NotificationCenter.default
        observers.append(c.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            let ended = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue
            MainActor.assumeIsolated { self?.interrupted(ended: ended) }
        })
        observers.append(c.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] n in
            let raw = n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0
            let reason = AVAudioSession.RouteChangeReason(rawValue: raw)
            guard reason == .newDeviceAvailable || reason == .oldDeviceUnavailable else { return }
            MainActor.assumeIsolated { self?.headphonesChanged(removed: reason == .oldDeviceUnavailable) }
        })
        if prefs.handsFree { Task { await listener.start() } }
        #if DEBUG
        runScript()
        #endif
    }

    func disappear() {
        pause()
        listener.stop()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        let r = MPRemoteCommandCenter.shared()
        for c in [r.playCommand, r.pauseCommand, r.togglePlayPauseCommand, r.nextTrackCommand, r.previousTrackCommand] { c.removeTarget(nil) }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: Reading

    var progress: Double { map.sentences.isEmpty ? 0 : Double(sentence) / Double(map.sentences.count) }

    func toggle() { resumeAfterReply = false; playing ? pause() : play() }

    func play(from start: Int? = nil) {
        guard !map.sentences.isEmpty else { return }
        reply = nil
        if let start { sentence = min(max(start, 0), map.sentences.count - 1) }
        if start != nil || !playing { timeline.reset() }
        if listener.state != .listening { try? AudioSession.forReading() }
        playing = true
        word = nil
        narrator.read(map.sentences[sentence...], speed: prefs.speed, voiceID: prefs.voiceID, skipCitations: prefs.skipCitations)
        updateNowPlaying()
    }

    func pause() {
        guard playing else { return }
        playing = false
        word = nil
        narrator.halt()
        store()
        updateNowPlaying()
    }

    /// Moves without changing whether it's playing.
    func jump(to i: Int) {
        let i = min(max(i, 0), max(map.sentences.count - 1, 0))
        if playing { play(from: i) } else { sentence = i; timeline.reset(); store() }
    }

    func zonedOut() {
        guard let s = current else { return }
        let first = map.sentences(inParagraph: s.paragraph).first?.index ?? 0
        // Already at the start: they lost the one before too.
        let start = sentence - first <= 1 && s.paragraph > 0 ? map.sentences(inParagraph: s.paragraph - 1).first?.index ?? first : first
        play(from: start)
        show("Starting this part again")
    }

    func changeSpeed(_ delta: Double) {
        prefs.speed = min(max((prefs.speed + delta) * 20, 10), 60).rounded() / 20
        if playing { play(from: sentence) }
        show("Speed \(prefs.speed.formatted())×")
    }

    func voiceSettingsChanged() { if playing { play(from: sentence) } }

    private var current: Sentence? { map.sentences.indices.contains(sentence) ? map.sentences[sentence] : nil }

    private func began(_ i: Int) {
        let newParagraph = current?.paragraph != map.sentences[i].paragraph
        sentence = i
        timeline.began(sentence: i, at: Date().timeIntervalSinceReferenceDate)
        if newParagraph { store() }
    }

    private func finished() {
        playing = false
        word = nil
        reading.position = 0
        reading.progress = 1
        library.save(reading)
        updateNowPlaying()
        show("Finished. \(reading.annotations.count == 1 ? "1 mark" : "\(reading.annotations.count) marks") saved.")
    }

    private func store() {
        reading.position = sentence
        reading.progress = max(progress, sentence == 0 ? reading.progress : 0)
        library.save(reading)
    }

    /// A call or Siri. Reading waits for the person to press play; listening comes back by itself.
    private func interrupted(ended: Bool) {
        resumeAfterReply = false
        pause()
        if ended, prefs.handsFree { listener.stop(); Task { await listener.start() } }
    }

    /// Never keep the microphone open in the background unless it's reading.
    func sceneChanged(active: Bool) {
        if !active, !playing { listener.stop() }
        if active, prefs.handsFree, listener.state == .off { Task { await listener.start() } }
    }

    private func headphonesChanged(removed: Bool) {
        let was = playing
        if removed { pause() }
        guard listener.state == .listening else { return }
        // Echo handling differs between speaker and headphones, so rebuild the audio path.
        pause()
        listener.stop()
        Task { await listener.start(); if was, !removed { play() } }
    }

    // MARK: Marks

    func mark(_ span: TextSpan, kind: MarkKind = .key, note: String? = nil) {
        remember()
        // Marking the same words again changes the mark instead of stacking a second one.
        if let i = reading.annotations.firstIndex(where: { $0.span == span }) {
            reading.annotations[i].kind = kind
            if let note { reading.annotations[i].note = [reading.annotations[i].note, note].compactMap { $0 }.joined(separator: "\n") }
            lastMark = reading.annotations[i].id
        } else {
            let a = Annotation(span: span, kind: kind, note: note)
            reading.annotations.append(a)
            lastMark = a.id
        }
        lastMarkSentence = map.sentenceIndex(at: span.location)
        library.save(reading)
        AudioServicesPlaySystemSound(1306)
        show(note == nil ? "\(kind.label) highlighted" : "Note saved", undo: true)
    }

    func update(_ a: Annotation) {
        guard let i = reading.annotations.firstIndex(where: { $0.id == a.id }) else { return }
        remember()
        reading.annotations[i] = a
        library.save(reading)
    }

    private func remember() {
        history.append(reading.annotations)
        if history.count > 30 { history.removeFirst() }
    }

    func remove(_ id: UUID) {
        remember()
        reading.annotations.removeAll { $0.id == id }
        if lastMark == id { lastMark = nil }
        library.save(reading)
    }

    func undo() {
        if let before = history.popLast() {
            let removed = before.count < reading.annotations.count
            reading.annotations = before
            library.save(reading)
            show(removed ? "Mark removed" : "Change undone")
        } else if let id = reading.annotations.max(by: { $0.createdAt < $1.createdAt })?.id {
            // Nothing changed since opening: "remove that" still means the newest mark.
            remove(id)
            show("Mark removed", undo: true)
        } else {
            show("Nothing to undo")
        }
    }

    /// The on-screen button does what "highlight this" does.
    func markCurrent(_ kind: MarkKind = .key) { perform(.highlight(.current, kind), saidAt: Date()) }

    func toggleListening() {
        if listener.state == .listening {
            listener.stop()
            prefs.handsFree = false
            if playing { play() }
            return
        }
        let was = playing
        pause()
        Task {
            await listener.start()
            if case .blocked(let why) = listener.state { show(why) } else { prefs.handsFree = true; show("Listening. Say “highlight this”.") }
            if was { play() }
        }
    }

    // MARK: Commands

    func perform(_ command: VoiceCommand, saidAt: Date) {
        let heard = playing || resumeAfterReply ? timeline.target(at: saidAt.timeIntervalSinceReferenceDate) ?? sentence : sentence
        switch command {
        case .highlight(let target, let kind):
            guard let span = resolve(target, from: heard) else { return show("Couldn't find that part") }
            mark(span, kind: kind)
        case .note(let text):
            if !text.isEmpty, let span = map.span(fromSentence: heard, through: heard) {
                let polished = text.prefix(1).uppercased() + text.dropFirst()
                let existing = reading.annotations.first { $0.span.intersects(span) }
                mark(existing?.span ?? span, kind: existing?.kind ?? .key, note: polished)
            }
            if resumeAfterReply { resumeAfterReply = false; play() }
        case .removeLast: undo()
        case .moveLastBack:
            guard let id = lastMark, let i = reading.annotations.firstIndex(where: { $0.id == id }), let s = lastMarkSentence, s > 0 else { return show("Nothing to move") }
            remember()
            reading.annotations[i].span = map.sentences[s - 1].span
            lastMarkSentence = s - 1
            library.save(reading)
            show("Moved to the sentence before", undo: true)
        case .recolorLast(let kind):
            guard let id = lastMark, let i = reading.annotations.firstIndex(where: { $0.id == id }) else { return show("Nothing to change") }
            remember()
            reading.annotations[i].kind = kind
            library.save(reading)
            show("Changed to \(kind.label.lowercased())", undo: true)
        case .play: if !playing { play() }
        case .pause: resumeAfterReply = false; pause()
        case .repeatSentence: play(from: heard)
        case .back(let n): jump(to: sentence - n)
        case .forward(let n): jump(to: sentence + n)
        case .nextParagraph:
            if let p = current?.paragraph, let next = map.sentences.first(where: { $0.paragraph > p }) { jump(to: next.index) }
        case .zonedOut: zonedOut()
        case .faster: changeSpeed(0.15)
        case .slower: changeSpeed(-0.15)
        case .explain: explain(heard)
        case .define(let term): pause(); lookup = term
        case .summarize: summarize()
        case .ask(let q): question(q, at: heard)
        }
    }

    private func resolve(_ target: HighlightTarget, from s: Int) -> TextSpan? {
        switch target {
        case .current: return map.span(fromSentence: s, through: s)
        case .previous(let n): return map.span(fromSentence: s - n + 1, through: s)
        case .paragraph: return map.sentences.indices.contains(s) ? map.paragraphSpans[map.sentences[s].paragraph] : nil
        case .about(let topic):
            guard let i = PassageFinder.find(topic, in: map, near: s) ?? byMeaning(topic, before: s) else { return nil }
            return map.sentences[i].span
        }
    }

    /// When no words match, compares meaning with the sentence model built into iPadOS.
    private func byMeaning(_ topic: String, before s: Int) -> Int? {
        guard let model = NLEmbedding.sentenceEmbedding(for: .english) else { return nil }
        let nearby = map.sentences[max(0, s - 40)...min(map.sentences.count - 1, s + 2)]
        let best = nearby.map { ($0.index, model.distance(between: topic.lowercased(), and: $0.text.lowercased())) }.min { $0.1 < $1.1 }
        guard let best, best.1 < 1.05 else { return nil }
        return best.0
    }

    // MARK: Help from the built-in model

    private func text(before s: Int) -> String { map.string(in: map.span(fromSentence: 0, through: s) ?? TextSpan(location: 0, length: 0)) }

    private func explain(_ s: Int) {
        guard map.sentences.indices.contains(s) else { return }
        let passage = map.sentences[s].text
        respond("In plain words") { [self] in
            await Assistant.explain(passage, context: text(before: s))
        } otherwise: { "This \(Device.name) doesn't have Apple's language model, so here it is once more, slowly. \(passage)" }
    }

    private func summarize() {
        let read = Array(map.sentences.prefix(sentence + 1))
        respond("So far") { [self] in
            await Assistant.summarize(text(before: sentence))
        } otherwise: { PassageFinder.keySentences(in: read.filter { !self.map.paragraphs[$0.paragraph].isHeading }).map(\.text).joined(separator: " ") }
    }

    private func question(_ q: String, at s: Int) {
        guard Assistant.available else {
            return show("Didn't catch a command. Try “highlight this”.")
        }
        respond("Answer") { [self] in await Assistant.answer(q, context: text(before: s)) }
        otherwise: { "I couldn't answer that one." }
    }

    private func respond(_ title: String, _ work: @escaping () async -> String?, otherwise: @escaping () -> String) {
        let was = playing || resumeAfterReply
        pause()
        thinking = true
        Task {
            let text = await work() ?? otherwise()
            thinking = false
            guard !playing else { return }
            reply = Reply(title: title, text: text)
            resumeAfterReply = was
            if listener.state != .listening { try? AudioSession.forReading() }
            narrator.say(text, speed: min(prefs.speed, 1), voiceID: prefs.voiceID)
        }
    }

    func closeReply() {
        reply = nil
        narrator.halt()
        if resumeAfterReply { resumeAfterReply = false; play() }
    }

    private func show(_ text: String, undo: Bool = false) {
        toast = Toast(text: text, undo: undo)
        UIAccessibility.post(notification: .announcement, argument: text)
        toastTimer?.cancel()
        toastTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(undo ? 6 : 3))
            if !Task.isCancelled { self?.toast = nil }
        }
    }

    // MARK: Headphone buttons and Lock Screen

    private func connectRemote() {
        let r = MPRemoteCommandCenter.shared()
        func on(_ c: MPRemoteCommand, _ act: @escaping @MainActor () -> Void) {
            c.isEnabled = true
            c.addTarget { _ in Task { @MainActor in act() }; return .success }
        }
        on(r.playCommand) { [weak self] in self?.play() }
        on(r.pauseCommand) { [weak self] in self?.pause() }
        on(r.togglePlayPauseCommand) { [weak self] in self?.toggle() }
        on(r.nextTrackCommand) { [weak self] in self?.zonedOut() }       // double press
        on(r.previousTrackCommand) { [weak self] in self?.markCurrent() } // triple press
    }

    private func updateNowPlaying() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: reading.title,
            MPMediaItemPropertyArtist: "Margin",
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
        ]
    }

    #if DEBUG
    /// Feeds phrases through the same path as speech, for UI tests: -say "highlight this|note that ..."
    private func runScript() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "-say"), i + 1 < args.count else { return }
        play()
        Task {
            for phrase in args[i + 1].split(separator: "|") {
                try? await Task.sleep(for: .seconds(4))
                if let c = CommandParser.parse(String(phrase)) { perform(c, saidAt: Date()) }
            }
        }
    }
    #endif
}
