import MarginCore
import SwiftUI

/// The Mac menu bar, and the shortcut list an iPad shows when you hold Command.
struct ReadingCommands: Commands {
    @FocusedValue(ReaderModel.self) private var model

    var body: some Commands {
        CommandMenu("Reading") {
            Group {
                Button(model?.playing == true ? "Pause" : "Play") { model?.toggle() }
                    .keyboardShortcut(.return, modifiers: .command)
                Button("I Zoned Out") { model?.zonedOut() }
                    .keyboardShortcut("r")
                Button("Back a Sentence") { if let model { model.jump(to: model.sentence - 1) } }
                    .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
                Button("Skip a Sentence") { if let model { model.jump(to: model.sentence + 1) } }
                    .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
                Divider()
                Button("Read Faster") { model?.changeSpeed(0.15) }
                    .keyboardShortcut("]")
                Button("Read Slower") { model?.changeSpeed(-0.15) }
                    .keyboardShortcut("[")
                Divider()
                Button(model?.listener.state == .listening ? "Stop Listening" : "Listen for Voice Commands") { model?.toggleListening() }
                    .keyboardShortcut("l")
            }
            .disabled(model == nil)
        }
        CommandMenu("Highlight") {
            Group {
                ForEach(Array(MarkKind.allCases.enumerated()), id: \.element) { i, kind in
                    Button(kind.label) { model?.markCurrent(kind) }
                        .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                }
                Divider()
                Button("Undo Last Mark") { model?.undo() }
                    .keyboardShortcut("z", modifiers: [.command, .option])
            }
            .disabled(model == nil)
        }
    }
}
