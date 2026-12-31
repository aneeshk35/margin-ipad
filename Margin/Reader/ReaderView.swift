import MarginCore
import SwiftUI

struct ReaderView: View {
    let reading: Reading
    @Environment(Library.self) private var library
    @Environment(Preferences.self) private var prefs
    @State private var model: ReaderModel?

    var body: some View {
        Group {
            if let model { ReaderContent(model: model) } else { ProgressView() }
        }
        .task {
            guard model == nil else { return }
            let m = ReaderModel(reading: reading, library: library, prefs: prefs)
            model = m
            m.appear()
        }
        .onDisappear { model?.disappear() }
    }
}

private struct ReaderContent: View {
    let model: ReaderModel
    @Environment(Preferences.self) private var prefs
    @Environment(\.scenePhase) private var phase
    @State private var showNotes = CommandLine.arguments.contains("-notes")
    @State private var showSettings = false

    var body: some View {
        Page(model: model)
            .overlay(alignment: .bottom) { messages.padding(.bottom, 12) }
            .safeAreaInset(edge: .bottom, spacing: 0) { Controls(model: model) }
            .onChange(of: phase) { _, p in model.sceneChanged(active: p != .background) }
            .navigationTitle(model.reading.title)
            .navigationBarTitleDisplayMode(.inline)
            .focusedSceneValue(model)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Text and voice", systemImage: "textformat.size") { showSettings = true }
                        .help("Text and voice").accessibilityLabel("Text and voice")
                        // macOS 15 toolbars don't pass the environment on, and SettingsView crashes without it.
                        .popover(isPresented: $showSettings) { SettingsView(model: model).environment(prefs) }
                    Button("Notes", systemImage: "list.bullet.rectangle") { showNotes.toggle() }
                        .help("Notes").accessibilityLabel("Notes")
                }
            }
            .inspector(isPresented: $showNotes) {
                NotesView(model: model).inspectorColumnWidth(min: 280, ideal: 340, max: 420)
            }
            .sheet(isPresented: Binding(get: { model.editing != nil }, set: { if !$0 { model.editing = nil } })) {
                if let a = model.reading.annotations.first(where: { $0.id == model.editing }) { MarkEditor(model: model, mark: a) }
            }
            .sheet(isPresented: Binding(get: { model.lookup != nil }, set: { if !$0 { model.lookup = nil } })) {
                if let t = model.lookup { DictionaryView(term: t).ignoresSafeArea() }
            }
    }

    @ViewBuilder private var messages: some View {
        VStack(spacing: 10) {
            if let r = model.reply {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(r.title).font(.headline)
                        Spacer()
                        Button("Close", systemImage: "xmark") { model.closeReply() }.labelStyle(.iconOnly)
                    }
                    ScrollView { Text(r.text).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 200).fixedSize(horizontal: false, vertical: true)
                }
                .padding(18)
                .frame(maxWidth: 560)
                .background(.regularMaterial, in: .rect(cornerRadius: 16))
            }
            if model.thinking {
                ProgressView("Thinking").padding(14).background(.regularMaterial, in: .capsule)
            } else if let t = model.toast {
                HStack(spacing: 14) {
                    Text(t.text)
                    if t.undo { Button("Undo") { model.undo() }.fontWeight(.semibold) }
                }
                .padding(.horizontal, 18).padding(.vertical, 11)
                .background(.regularMaterial, in: .capsule)
                .accessibilityIdentifier("toast")
            } else if !model.listener.hearing.isEmpty {
                Text(model.listener.hearing).lineLimit(1).truncationMode(.head)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 18).padding(.vertical, 11)
                    .background(.regularMaterial, in: .capsule)
            }
        }
        .padding(.horizontal, 20)
        .buttonStyle(.borderless)
        .animation(.easeOut(duration: 0.18), value: model.toast)
    }
}

private struct Controls: View {
    let model: ReaderModel
    private var listening: Bool { model.listener.state == .listening }

    private var voiceButtons: some View {
        HStack(spacing: 20) {
            Button { model.toggleListening() } label: {
                Label(listening ? "Listening" : "Talk", systemImage: listening ? "mic.fill" : "mic")
                    .padding(.horizontal, listening ? 12 : 0)
                    .frame(minWidth: 44, minHeight: 44)
                    .foregroundStyle(listening ? AnyShapeStyle(.background) : AnyShapeStyle(.tint))
                    .background(listening ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: .capsule)
            }
            .accessibilityHint(listening ? "Stops listening for voice commands" : "Listens for voice commands while reading")
            Button { model.zonedOut() } label: {
                Label("Zoned out", systemImage: "moon.zzz").frame(minHeight: 44)
            }
            .accessibilityHint("Restarts the paragraph")
        }
        .fixedSize()
    }

    var body: some View {
        VStack(spacing: 0) {
            ProgressView(value: model.progress).accessibilityLabel("Progress")
            HStack(spacing: 0) {
                // Beside the notes panel there may only be room for the icons.
                ViewThatFits(in: .horizontal) {
                    voiceButtons
                    voiceButtons.labelStyle(.iconOnly)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 22) {
                    Button("Back a sentence", systemImage: "backward.fill") { model.jump(to: model.sentence - 1) }
                    Button(model.playing ? "Pause" : "Play", systemImage: model.playing ? "pause.circle.fill" : "play.circle.fill") { model.toggle() }
                        .font(.system(size: 46))
                        .foregroundStyle(.tint)
                        .contentTransition(.symbolEffect(.replace))
                        .keyboardShortcut(.space, modifiers: [])
                    Button("Skip a sentence", systemImage: "forward.fill") { model.jump(to: model.sentence + 1) }
                }
                .labelStyle(.iconOnly)
                .font(.title3)
                .foregroundStyle(.primary)

                Menu {
                    ForEach(MarkKind.allCases, id: \.self) { k in Button(k.label) { model.markCurrent(k) } }
                } label: {
                    Label("Highlight", systemImage: "highlighter").frame(minWidth: 44, minHeight: 44)
                } primaryAction: { model.markCurrent() }
                .accessibilityHint("Marks what you just heard. Hold for other colours.")
                .keyboardShortcut("h", modifiers: [])
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
        }
        // Without this a Mac draws grey push buttons around everything.
        .buttonStyle(.borderless)
        .menuStyle(.button)
        .background(.bar)
    }
}

private struct NotesView: View {
    let model: ReaderModel
    var body: some View {
        let marks = model.reading.annotations.sorted { $0.span.location < $1.span.location }
        Group {
            if marks.isEmpty {
                ContentUnavailableView("No marks yet", systemImage: "highlighter", description: Text("Say “highlight this” while it reads, or tap Highlight."))
            } else {
                List {
                    ForEach(marks) { m in
                        Button { model.jump(to: model.map.sentenceIndex(at: m.span.location) ?? 0) } label: { row(m) }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button("Delete", role: .destructive) { model.remove(m.id) }
                                Button("Edit") { model.editing = m.id }
                            }
                            .contextMenu {
                                Button("Edit", systemImage: "pencil") { model.editing = m.id }
                                Button("Delete", systemImage: "trash", role: .destructive) { model.remove(m.id) }
                            }
                    }
                    ShareLink(item: NotesExport.markdown(for: model.reading, map: model.map), subject: Text(model.reading.title)) {
                        Label("Export notes", systemImage: "square.and.arrow.up")
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private func row(_ m: MarginCore.Annotation) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(m.kind.label).font(.caption.weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(m.kind.color, in: .rect(cornerRadius: 5))
                if let p = model.map.page(at: m.span.location) { Text("p. \(p)").font(.caption).foregroundStyle(.secondary) }
            }
            Text(model.map.string(in: m.span)).font(.system(.subheadline, design: .serif)).lineLimit(5)
            if let n = m.note { Text(n).font(.subheadline.weight(.medium)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .padding(.vertical, Device.isMac ? 8 : 4)
    }
}

private struct MarkEditor: View {
    let model: ReaderModel
    @State var mark: MarginCore.Annotation
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section { Text(model.map.string(in: mark.span)).font(.system(.body, design: .serif)) }
                Picker("Type", selection: $mark.kind) { ForEach(MarkKind.allCases, id: \.self) { Text($0.label) } }
                Section("Note") {
                    TextField("Why this matters", text: Binding(get: { mark.note ?? "" }, set: { mark.note = $0.isEmpty ? nil : $0 }), axis: .vertical).lineLimit(3...10)
                }
                Button("Delete mark", role: .destructive) { model.remove(mark.id); dismiss() }
            }
            .navigationTitle("Mark").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { model.update(mark); dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct SettingsView: View {
    let model: ReaderModel
    @Environment(Preferences.self) private var prefs
    private let voices = Narrator.voices

    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Section("Text") {
                Stepper("Size \(Int(prefs.fontSize))", value: $prefs.fontSize, in: 15...44, step: 2)
                Toggle("Serif font", isOn: $prefs.serif)
                Picker("Page", selection: $prefs.paper) { ForEach(Paper.allCases) { Text($0.label).tag($0) } }
                Toggle("Fade other paragraphs while reading", isOn: $prefs.focus)
            }
            Section {
                Stepper("Speed \(prefs.speed.formatted())×", value: $prefs.speed, in: 0.5...3, step: 0.1) { editing in if !editing { model.voiceSettingsChanged() } }
                Picker("Voice", selection: $prefs.voiceID) {
                    Text("Best available").tag(String?.none)
                    ForEach(voices, id: \.identifier) { v in
                        Text(v.name + (v.quality == .premium ? " (Premium)" : v.quality == .enhanced ? " (Enhanced)" : "")).tag(Optional(v.identifier))
                    }
                }
                .onChange(of: prefs.voiceID) { model.voiceSettingsChanged() }
                Toggle("Skip citations and links", isOn: $prefs.skipCitations)
            } header: { Text("Voice") } footer: {
                Text("For a more natural voice, download a Premium one in \(Device.voiceSettings).")
            }
            Section {
                LabeledContent("Explain, summaries and questions", value: Assistant.available ? "On" : "Limited on this \(Device.name)")
            } footer: {
                Text("These use Apple's language model when Apple Intelligence is turned on. Everything else works without it.")
            }
            Section("Things you can say") {
                ForEach(["“Highlight this”", "“Highlight that as evidence”", "“Highlight the part about …”", "“Note that …”", "“I zoned out”", "“Explain that”", "“Undo”"], id: \.self) { Text($0) }
            }
        }
        .frame(minWidth: 380, minHeight: 560)
    }
}

private struct DictionaryView: UIViewControllerRepresentable {
    let term: String
    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController { UIReferenceLibraryViewController(term: term) }
    func updateUIViewController(_ c: UIReferenceLibraryViewController, context: Context) {}
}
