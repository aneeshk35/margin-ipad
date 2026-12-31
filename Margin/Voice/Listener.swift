import AVFoundation
import MarginCore
import Speech

/// Always-on command listening. Recognition is on-device only; audio is never stored or sent.
@MainActor @Observable
final class Listener {
    enum State: Equatable { case off, listening, blocked(String) }
    private(set) var state: State = .off
    /// Live words, shown so people can see they were heard.
    private(set) var hearing = ""

    @ObservationIgnored var recentlySpoken: () -> String = { "" }
    /// The command and the moment the person started saying it.
    @ObservationIgnored var onCommand: (VoiceCommand, Date) -> Void = { _, _ in }
    /// A note is being dictated: stop reading so there's quiet to think in.
    @ObservationIgnored var onNoteStarted: () -> Void = {}

    @ObservationIgnored private var engine = AVAudioEngine()
    @ObservationIgnored private var recognizer: SFSpeechRecognizer?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var settle: Task<Void, Never>?
    @ObservationIgnored private var recycle: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var onset: Date?
    @ObservationIgnored private var noteAnnounced = false
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private let feed = AudioFeed()

    func start() async {
        guard state != .listening else { return }
        guard await Self.permitted() else {
            state = .blocked("Turn on Microphone and Speech Recognition for Margin in \(Device.microphoneSettings) to use your voice.")
            return
        }
        let here = Locale.current
        let locale = here.language.languageCode?.identifier == "en" ? here : Locale(identifier: "en-US")
        let r = SFSpeechRecognizer(locale: locale) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        guard let r, r.supportsOnDeviceRecognition else {
            state = .blocked("This \(Device.name) can't recognise speech privately on the device yet. Turning on Dictation in \(Device.dictationSettings) may add it.")
            return
        }
        recognizer = r
        do {
            try AudioSession.forListening()
            try startEngine()
            failures = 0
            state = .listening
            beginTask()
        } catch {
            stop()
            state = .blocked("The microphone couldn't start. \(error.localizedDescription)")
        }
    }

    func stop() {
        generation += 1
        settle?.cancel(); recycle?.cancel()
        task?.cancel(); task = nil
        request?.endAudio(); request = nil
        feed.request = nil
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        engine = AVAudioEngine()
        hearing = ""; onset = nil
        state = .off
    }

    private nonisolated static func permitted() async -> Bool {
        let speech = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) } }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    private func startEngine() throws {
        let input = engine.inputNode
        if !AudioSession.onHeadphones {
            try? input.setVoiceProcessingEnabled(true)
            // Without this, voice processing turns the reading right down.
            input.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min)
        }
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw NSError(domain: "Margin", code: 1, userInfo: [NSLocalizedDescriptionKey: "No microphone is available."]) }
        feed.install(on: input, format: format)
        engine.prepare()
        try engine.start()
    }

    /// Each phrase gets a fresh task: that clears the transcript and stays clear of Apple's one-minute limit.
    private func beginTask() {
        generation += 1
        let mine = generation
        settle?.cancel(); recycle?.cancel()
        task?.cancel()
        request?.endAudio()
        hearing = ""; onset = nil; noteAnnounced = false

        let req = SFSpeechAudioBufferRecognitionRequest()
        req.requiresOnDeviceRecognition = true
        req.shouldReportPartialResults = true
        req.taskHint = .dictation
        req.contextualStrings = ["highlight this", "highlight that", "highlight this paragraph", "note that", "zoned out", "margin"]
        request = req
        feed.request = req
        task = recognizer?.recognitionTask(with: req) { @Sendable [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let final = result?.isFinal ?? false, failed = error != nil
            Task { @MainActor in
                guard let self, self.generation == mine, self.state == .listening else { return }
                if let text { self.failures = 0; self.heard(text) }
                if failed || final { self.taskEnded(failed: failed) }
            }
        }
        recycle = Task { [weak self] in
            try? await Task.sleep(for: .seconds(50))
            guard let self, !Task.isCancelled, self.onset == nil else { return }
            self.beginTask()
        }
    }

    private func taskEnded(failed: Bool) {
        if onset != nil { act(); return }
        failures += failed ? 1 : 0
        let wait = min(Double(failures) * 0.4, 5)
        settle?.cancel()
        settle = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            if !Task.isCancelled { self?.beginTask() }
        }
    }

    private func heard(_ transcript: String) {
        let mine = EchoGuard.strip(transcript, recentlySpoken: recentlySpoken())
        guard mine != hearing else { return }
        hearing = mine
        guard !mine.isEmpty else { return }
        // Recognition trails speech by a few hundred milliseconds.
        if onset == nil { onset = Date().addingTimeInterval(-0.5) }
        if case .note = CommandParser.parse(mine), !noteAnnounced { noteAnnounced = true; onNoteStarted() }
        settle?.cancel()
        let delay = CommandParser.settleDelay(for: mine)
        settle = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            if !Task.isCancelled { self?.act() }
        }
    }

    private func act() {
        var command = CommandParser.parse(hearing)
        let began = onset ?? Date()
        // "Note" that turned out to be another word: an empty note lets reading carry on.
        if command == nil, noteAnnounced { command = .note("") }
        beginTask()
        if let command { onCommand(command, began) }
    }
}

/// Hands microphone buffers from the audio thread to whichever request is current.
private final class AudioFeed: @unchecked Sendable {
    private let lock = NSLock()
    private var _request: SFSpeechAudioBufferRecognitionRequest?
    var request: SFSpeechAudioBufferRecognitionRequest? {
        get { lock.withLock { _request } }
        set { lock.withLock { _request = newValue } }
    }
    func install(on node: AVAudioInputNode, format: AVAudioFormat) {
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { [self] buffer, _ in request?.append(buffer) }
    }
}
