import AVFoundation

enum AudioSession {
    static var onHeadphones: Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains {
            [.headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .usbAudio].contains($0.portType)
        }
    }

    static func forReading() throws {
        let s = AVAudioSession.sharedInstance()
        try s.setCategory(.playback, mode: .spokenAudio)
        try s.setActive(true)
    }

    /// Listening while reading. A2DP without HFP keeps headphone sound full quality and uses the iPad's own mic,
    /// which then can't hear the reading at all. On speakers, voiceChat mode adds Apple's echo cancellation.
    static func forListening() throws {
        let s = AVAudioSession.sharedInstance()
        try s.setCategory(.playAndRecord, mode: onHeadphones ? .default : .voiceChat, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        try s.setActive(true)
    }
}
