import SwiftUI

@main
struct MarginApp: App {
    @State private var library = Library()
    @State private var prefs = Preferences()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environment(library)
                .environment(prefs)
                #if DEBUG
                .preferredColorScheme(CommandLine.arguments.contains("-dark") ? .dark : nil)
                #endif
                .onOpenURL { url in Task { await library.importFile(url) } }
                .onChange(of: phase, initial: true) { _, p in
                    if p == .active { Task { await library.collectShared() } }
                }
        }
        .defaultSize(width: 1100, height: 820)
        .commands { ReadingCommands() }
    }
}
