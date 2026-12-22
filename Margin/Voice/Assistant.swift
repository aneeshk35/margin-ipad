import Foundation
import MarginCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Uses the language model Apple ships inside iPadOS, so the app adds nothing to storage and holds no model in memory.
/// iPads without it still get every core feature; these extras fall back to simpler answers.
@MainActor
enum Assistant {
    static var available: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    static func explain(_ passage: String, context: String) async -> String? {
        await ask("You help a student understand a reading. Explain the passage in two short, plain sentences. Use only what the text says.",
                  "Surrounding text:\n\(context.suffix(2500))\n\nPassage to explain:\n\(passage)")
    }

    static func summarize(_ text: String) async -> String? {
        await ask("You help a student who lost focus catch up. In at most three short sentences, say what this text has argued so far. Use only what the text says.",
                  String(text.suffix(8000)))
    }

    static func answer(_ question: String, context: String) async -> String? {
        await ask("Answer the student's question about their reading in at most two short sentences. If the text doesn't say, say so.",
                  "Text:\n\(context.suffix(7000))\n\nQuestion: \(question)")
    }

    private static func ask(_ instructions: String, _ prompt: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26, *), SystemLanguageModel.default.isAvailable {
            let session = LanguageModelSession(instructions: instructions)
            return try? await session.respond(to: prompt).content
        }
        #endif
        return nil
    }
}
