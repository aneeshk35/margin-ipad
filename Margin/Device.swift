import Foundation

/// Words that differ between iPad and Mac.
enum Device {
    #if targetEnvironment(macCatalyst)
    static let isMac = true
    static let name = "Mac"
    static let voiceSettings = "System Settings > Accessibility > Read & Speak (called Spoken Content on older Macs)"
    static let microphoneSettings = "System Settings > Privacy & Security"
    static let dictationSettings = "System Settings > Keyboard"
    #else
    static let isMac = false
    static let name = "iPad"
    static let voiceSettings = "Settings > Accessibility > Read & Speak > Voices"
    static let microphoneSettings = "Settings"
    static let dictationSettings = "Settings > General > Keyboard"
    #endif
}
