import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var confirmReset = false
    @State private var sounds: [String] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TemplatesSection()

                SettingsGroup("Timer") {
                    Toggle("Auto-start breaks", isOn: $state.settings.autoStartBreaks)
                    Toggle("Auto-start next focus", isOn: $state.settings.autoStartFocus)
                    Stepper("Daily goal: \(state.settings.dailyGoalMinutes) min", value: $state.settings.dailyGoalMinutes, in: 0...1440, step: 10)
                }

                SettingsGroup("Alerts") {
                    Picker("Sound", selection: $state.settings.sound) {
                        Text("Off").tag(String?.none)
                        ForEach(sounds, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                    HStack {
                        Image(systemName: "speaker.fill").foregroundStyle(.secondary)
                        Slider(value: $state.settings.volume, in: 0...1) { editing in
                            if !editing { Sounds.play(state.settings.sound, volume: state.settings.volume) }
                        }
                        Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
                    }
                    .disabled(state.settings.sound == nil)
                    Toggle("Notification when a phase ends", isOn: $state.settings.notifications)
                }

                SettingsGroup("Menu bar") {
                    Picker("Show", selection: $state.settings.menuBarStyle) {
                        ForEach(MenuBarStyle.allCases) { Text($0.title).tag($0) }
                    }
                    HStack {
                        Text("Icons")
                        Spacer()
                        TextField("Focus", text: $state.settings.focusIcon).frame(width: 50).multilineTextAlignment(.center)
                        TextField("Break", text: $state.settings.breakIcon).frame(width: 50).multilineTextAlignment(.center)
                    }
                    .textFieldStyle(.roundedBorder)
                }

                SettingsGroup("System") {
                    Toggle("Launch at login", isOn: $state.settings.launchAtLogin)
                    Toggle("Global start/pause shortcut", isOn: $state.settings.shortcutEnabled)
                    if state.settings.shortcutEnabled {
                        HStack {
                            Text("Shortcut")
                            Spacer()
                            ShortcutRecorder()
                        }
                        if !state.shortcutOK {
                            Text("That shortcut is taken by another app. Pick another.").font(.caption).foregroundStyle(.red)
                        }
                    }
                }

                SettingsGroup("Data") {
                    HStack {
                        Button("Export all…") { state.exportAll() }
                        Button("Import…") { state.importAll() }
                        Spacer()
                        Button("Open folder") { NSWorkspace.shared.open(state.store.directory) }
                    }
                    if confirmReset {
                        HStack {
                            Text("Reset all settings?").font(.caption)
                            Spacer()
                            Button("Cancel") { confirmReset = false }
                            Button("Reset") { state.resetSettings(); confirmReset = false }
                        }
                    } else {
                        Button("Reset all settings…", role: .destructive) { confirmReset = true }
                    }
                    Text("Templates and history are kept when settings reset.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.trailing, 8)
        }
        .onAppear { sounds = Sounds.available() }
    }
}

struct SettingsGroup<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            content
        }
    }
}

struct TemplatesSection: View {
    @EnvironmentObject var state: AppState
    @State private var editing: UUID?
    @State private var pendingDelete: UUID?

    var body: some View {
        SettingsGroup("Templates") {
            VStack(spacing: 4) {
                ForEach(state.library.templates) { t in
                    VStack(spacing: 6) {
                        HStack(spacing: 6) {
                            Button { state.makeDefault(t) } label: {
                                Image(systemName: state.library.defaultID == t.id ? "star.fill" : "star")
                                    .foregroundStyle(state.library.defaultID == t.id ? .yellow : .secondary)
                            }
                            .buttonStyle(.borderless)
                            .help("Set as default")
                            VStack(alignment: .leading, spacing: 1) {
                                Text(t.name).lineLimit(1)
                                Text(t.summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Button { editing = editing == t.id ? nil : t.id } label: { Image(systemName: editing == t.id ? "checkmark" : "pencil") }
                                .help(editing == t.id ? "Done" : "Edit")
                            Menu {
                                Button("Move up") { state.move(t, by: -1) }.disabled(state.library.templates.first == t)
                                Button("Move down") { state.move(t, by: 1) }.disabled(state.library.templates.last == t)
                                Button("Duplicate") { state.duplicate(t) }
                                Button("Set as default") { state.makeDefault(t) }
                                Divider()
                                Button("Delete", role: .destructive) {
                                    if state.currentTemplate.id == t.id && state.engine.hasStarted {
                                        pendingDelete = t.id
                                    } else {
                                        state.delete(t)
                                    }
                                }
                                .disabled(state.library.templates.count < 2)
                            } label: { Image(systemName: "ellipsis") }
                                .menuStyle(.borderlessButton)
                                .menuIndicator(.hidden)
                                .fixedSize()
                        }
                        .buttonStyle(.borderless)
                        if pendingDelete == t.id {
                            HStack {
                                Text("Delete and reset the timer?").font(.caption)
                                Spacer()
                                Button("Cancel") { pendingDelete = nil }
                                Button("Delete", role: .destructive) {
                                    pendingDelete = nil
                                    state.delete(t)
                                }
                            }
                        } else if editing == t.id {
                            TemplateEditor(template: t)
                        }
                    }
                    .padding(6)
                    .background(Color.secondary.opacity(state.currentTemplate.id == t.id ? 0.12 : 0.05), in: RoundedRectangle(cornerRadius: 6))
                }
                Button { editing = state.addTemplate().id } label: { Label("Add template", systemImage: "plus") }
                    .buttonStyle(.borderless)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

struct TemplateEditor: View {
    @EnvironmentObject var state: AppState
    let template: Template

    func binding<V>(_ key: WritableKeyPath<Template, V>) -> Binding<V> {
        Binding(
            get: { (state.library.templates.first { $0.id == template.id } ?? template)[keyPath: key] },
            set: { value in
                var t = state.library.templates.first { $0.id == template.id } ?? template
                t[keyPath: key] = value
                state.updateTemplate(t)
            })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Name", text: binding(\.name)).textFieldStyle(.roundedBorder)
            row("Focus", "\(template.focusMinutes) min", binding(\.focusMinutes), 1...600)
            row("Short break", "\(template.shortBreakMinutes) min", binding(\.shortBreakMinutes), 0...600)
            row("Long break", "\(template.longBreakMinutes) min", binding(\.longBreakMinutes), 0...600)
            let rounds = template.roundsBeforeLongBreak
            row("Long break after", rounds == 0 ? "never" : "\(rounds) rounds", binding(\.roundsBeforeLongBreak), 0...50)
        }
        .font(.callout)
    }

    func row(_ title: String, _ value: String, _ binding: Binding<Int>, _ range: ClosedRange<Int>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(.secondary)
            Stepper(title, value: binding, in: range).labelsHidden()
        }
    }
}

struct ShortcutRecorder: View {
    @EnvironmentObject var state: AppState
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 4) {
            Button(state.recordingShortcut ? "Type shortcut…" : state.settings.shortcut.display) {
                state.recordingShortcut ? stop() : start()
            }
            .frame(minWidth: 90)
            if state.settings.shortcut != .standard && !state.recordingShortcut {
                Button { state.settings.shortcut = .standard } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(.borderless)
                    .help("Restore ⌃⌥P")
            }
        }
        .onDisappear { stop() }
    }

    private func start() {
        NSApp.activate()
        state.recordingShortcut = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { stop(); return nil }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            var mods: UInt32 = 0
            if flags.contains(.control) { mods |= Shortcut.controlFlag }
            if flags.contains(.option) { mods |= Shortcut.optionFlag }
            if flags.contains(.shift) { mods |= Shortcut.shiftFlag }
            if flags.contains(.command) { mods |= Shortcut.commandFlag }
            guard mods & (Shortcut.controlFlag | Shortcut.optionFlag | Shortcut.commandFlag) != 0 else { return nil }
            let key = Self.keyName(event)
            state.settings.shortcut = Shortcut(keyCode: UInt32(event.keyCode), modifiers: mods, key: key)
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if state.recordingShortcut { state.recordingShortcut = false }
    }

    static func keyName(_ event: NSEvent) -> String {
        let special: [UInt16: String] = [49: "Space", 36: "↩", 48: "⇥", 51: "⌫", 123: "←", 124: "→", 125: "↓", 126: "↑",
                                          122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12"]
        if let name = special[event.keyCode] { return name }
        return (event.charactersIgnoringModifiers ?? "?").uppercased()
    }
}
