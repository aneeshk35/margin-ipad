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
        // Small enough that the Dock never covers the controls on a 13-inch Mac.
        .defaultSize(width: 1000, height: 620)
        .commands { ReadingCommands() }
    }
}
