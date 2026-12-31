import SwiftUI

enum Paper: String, CaseIterable, Identifiable {
    case system, sepia
    var id: String { rawValue }
    var label: String { self == .system ? "Match \(Device.name)" : "Sepia" }
}

@Observable
final class Preferences {
    private let d = UserDefaults.standard

    var fontSize: Double { didSet { d.set(fontSize, forKey: "fontSize") } }
    var serif: Bool { didSet { d.set(serif, forKey: "serif") } }
    var paper: Paper { didSet { d.set(paper.rawValue, forKey: "paper") } }
    /// Fades everything except the paragraph being read.
    var focus: Bool { didSet { d.set(focus, forKey: "focus") } }
    var speed: Double { didSet { d.set(speed, forKey: "speed") } }
    var voiceID: String? { didSet { d.set(voiceID, forKey: "voiceID") } }
    var skipCitations: Bool { didSet { d.set(skipCitations, forKey: "skipCitations") } }
    /// Remembered so listening starts by itself next time.
    var handsFree: Bool { didSet { d.set(handsFree, forKey: "handsFree") } }

    init() {
        d.register(defaults: ["fontSize": 21.0, "serif": true, "focus": true, "speed": 1.0, "skipCitations": true])
        fontSize = d.double(forKey: "fontSize")
        serif = d.bool(forKey: "serif")
        paper = Paper(rawValue: d.string(forKey: "paper") ?? "") ?? .system
        focus = d.bool(forKey: "focus")
        speed = d.double(forKey: "speed")
        voiceID = d.string(forKey: "voiceID")
        skipCitations = d.bool(forKey: "skipCitations")
        handsFree = d.bool(forKey: "handsFree")
    }
}
