import AppKit
import Combine

enum Tab: String, CaseIterable, Identifiable {
    case timer = "Timer", history = "History", settings = "Settings"
    var id: String { rawValue }
}

@MainActor
final class TimerClock: ObservableObject {
    @Published var now = Date()
}

@MainActor
final class MenuBarTitle: ObservableObject {
    @Published var text = ""
}

@MainActor
final class AppState: ObservableObject {
    let store: DataStore
    let clock = TimerClock()
    let menuBar = MenuBarTitle()
    private let hotKey = HotKey()
    private var ticker: AnyCancellable?
    private var wakeObserver: AnyCancellable?
    private var rightClickMonitor: Any?
    private(set) var lastTick = Date()
    private var isPanelVisible = false

    @Published var tab: Tab = .timer {
        didSet {
            if tab == .timer { clock.now = lastTick }
        }
    }
    @Published private(set) var today = Calendar.current.startOfDay(for: Date())
    @Published private(set) var engine: TimerEngine
    @Published private(set) var stats: Stats
    @Published var library: TemplateLibrary { didSet { store.save(library) } }
    @Published var settings: Settings { didSet { settingsChanged(from: oldValue) } }
    @Published var history: History {
        didSet {
            stats = Stats(sessions: history.sessions)
            store.save(history)
        }
    }
    @Published var pendingTemplate: Template?
    @Published var message: String?
    @Published var shortcutOK = true
    @Published var recordingShortcut = false { didSet { applyShortcut() } }

    init(store: DataStore = DataStore()) {
        self.store = store
        let library = store.loadTemplates()
        self.library = library
        var settings = store.loadSettings()
        settings.launchAtLogin = LoginItem.isEnabled
        self.settings = settings
        let history = store.loadHistory()
        self.history = history
        self.stats = Stats(sessions: history.sessions)
        self.engine = TimerEngine(template: library.defaultTemplate)
        self.menuBar.text = menuTitle(at: lastTick)
        store.onError = { [weak self] in self?.message = $0 }
        if !store.warnings.isEmpty { message = store.warnings.joined(separator: "\n") }
        if !FileManager.default.fileExists(atPath: store.templatesURL.path) { store.save(library) }
        if !FileManager.default.fileExists(atPath: store.settingsURL.path) { store.save(settings) }
        hotKey.action = { [weak self] in self?.toggle() }
        applyShortcut()
        Notifier.shared.setUp()
        if settings.notifications { Notifier.shared.requestPermission() }
        ticker = Timer.publish(every: 0.5, tolerance: 0.1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] date in
                guard let self, engine.isRunning || !Calendar.current.isDate(date, inSameDayAs: today) else { return }
                tick(date)
            }
        rightClickMonitor = StatusItemMenu.install()
        wakeObserver = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.tick(Date()) }
    }

    private var auto: AutoStart { AutoStart(breaks: settings.autoStartBreaks, focus: settings.autoStartFocus) }
    var currentTemplate: Template { engine.template }

    func timeText(at date: Date) -> String { Self.format(engine.remaining(at: date)) }

    private static func format(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    func menuTitle(at date: Date) -> String {
        let icon = engine.phase.isBreak ? settings.breakIcon : settings.focusIcon
        let time = timeText(at: date)
        switch settings.menuBarStyle {
        case .iconAndTime: return "\(icon) \(time)"
        case .timeOnly: return time
        case .iconOnly: return icon.isEmpty ? time : icon
        }
    }

    func setPanelVisible(_ visible: Bool) {
        isPanelVisible = visible
        if visible && tab == .timer {
            let now = Date()
            lastTick = now
            clock.now = now
        }
    }

    private func syncDisplay(at date: Date, forceClock: Bool = false) {
        let title = menuTitle(at: date)
        if menuBar.text != title { menuBar.text = title }
        if forceClock || (isPanelVisible && tab == .timer) {
            clock.now = date
        }
    }

    @discardableResult
    private func tick(_ date: Date) -> Bool {
        lastTick = date
        let day = Calendar.current.startOfDay(for: date)
        if day != today { today = day }
        var phaseAdvanced = false
        if engine.needsTick(at: date) {
            let events = engine.tick(at: date, auto: auto)
            if !events.isEmpty {
                handle(events)
                phaseAdvanced = true
            }
        }
        syncDisplay(at: date)
        return phaseAdvanced
    }

    // If a phase expired since the last screen update, the click only catches up the timer.
    func toggle() {
        guard !tick(Date()) else { return }
        engine.toggle(at: lastTick)
        syncDisplay(at: lastTick, forceClock: true)
    }

    func skip() {
        guard !tick(Date()) else { return }
        handle(engine.skip(at: lastTick, auto: auto))
        syncDisplay(at: lastTick, forceClock: true)
    }

    func reset() {
        tick(Date())
        handle(engine.reset(at: lastTick))
        syncDisplay(at: lastTick, forceClock: true)
    }

    private func handle(_ events: [TimerEvent]) {
        var sessions: [Session] = []
        var lastNatural: (Phase, Phase)?
        for event in events {
            switch event {
            case let .focusEnded(start, end, seconds, completed):
                let session = Session(start: start, end: end, minutes: (seconds / 6).rounded() / 10, template: engine.template.name, label: settings.currentLabel.trimmingCharacters(in: .whitespaces), completed: completed)
                sessions.append(session)
            case let .phaseEnded(phase, next, natural):
                if natural { lastNatural = (phase, next) }
            }
        }
        if !sessions.isEmpty { history.sessions.append(contentsOf: sessions) }
        if let (phase, next) = lastNatural { announce(finished: phase, next: next) }
    }

    private func announce(finished: Phase, next: Phase) {
        Sounds.play(settings.sound, volume: settings.volume)
        guard settings.notifications else { return }
        let title = finished == .focus ? "Focus done" : "\(finished.title) over"
        let action = auto.applies(to: next) ? "started" : "ready"
        Notifier.shared.post(title: title, body: "\(next.title) \(action) · \(AppState.format(engine.currentDuration))")
    }

    func requestTemplate(_ template: Template) {
        guard template.id != engine.template.id else { return }
        if engine.hasStarted { pendingTemplate = template } else { switchTemplate(template) }
    }

    func confirmPendingTemplate() {
        guard let t = pendingTemplate else { return }
        switchTemplate(t)
    }

    private func switchTemplate(_ template: Template) {
        reset()
        engine.setTemplate(template)
        pendingTemplate = nil
        syncDisplay(at: lastTick, forceClock: true)
    }

    func updateTemplate(_ template: Template) {
        guard let i = library.templates.firstIndex(where: { $0.id == template.id }) else { return }
        if pendingTemplate?.id == template.id { pendingTemplate = template }
        library.templates[i] = template.sanitized
        if template.id == engine.template.id {
            engine.setTemplate(template)
            syncDisplay(at: lastTick, forceClock: true)
        }
    }

    func addTemplate() -> Template {
        let t = Template(name: "New template", focus: 25, short: 5, long: 15, rounds: 4)
        library.templates.append(t)
        return t
    }

    func duplicate(_ template: Template) {
        guard let i = library.templates.firstIndex(of: template) else { return }
        var copy = template
        copy.id = UUID()
        copy.name = template.name + " copy"
        library.templates.insert(copy, at: i + 1)
    }

    func delete(_ template: Template) {
        guard library.templates.count > 1 else { return }
        if pendingTemplate?.id == template.id { pendingTemplate = nil }
        library.templates.removeAll { $0.id == template.id }
        if library.defaultID == template.id { library.defaultID = library.templates.first?.id }
        if engine.template.id == template.id { switchTemplate(library.defaultTemplate) }
    }

    func move(_ template: Template, by offset: Int) {
        guard let i = library.templates.firstIndex(of: template) else { return }
        let j = i + offset
        guard library.templates.indices.contains(j) else { return }
        library.templates.swapAt(i, j)
    }

    func makeDefault(_ template: Template) {
        library.defaultID = template.id
    }

    func deleteSession(_ session: Session) {
        history.sessions.removeAll { $0.id == session.id }
    }

    private func settingsChanged(from old: Settings) {
        store.save(settings)
        if settings.shortcut != old.shortcut || settings.shortcutEnabled != old.shortcutEnabled { applyShortcut() }
        if settings.launchAtLogin != old.launchAtLogin, settings.launchAtLogin != LoginItem.isEnabled {
            if let error = LoginItem.set(settings.launchAtLogin) {
                settings.launchAtLogin = LoginItem.isEnabled
                store.save(settings)
                message = "Launch at login: \(error)"
            }
        }
        if settings.notifications && !old.notifications { Notifier.shared.requestPermission() }
        if settings.sound != old.sound { Sounds.play(settings.sound, volume: settings.volume) }
        syncDisplay(at: lastTick)
    }

    private func applyShortcut() {
        if settings.shortcutEnabled && !recordingShortcut {
            shortcutOK = hotKey.register(settings.shortcut)
        } else {
            hotKey.unregister()
            shortcutOK = true
        }
    }

    func resetSettings() {
        do {
            try store.backupAll()
            message = "Settings reset. A backup was saved next to your data."
            settings = Settings()
        } catch { message = "Backup failed. \(error.localizedDescription)" }
    }

    func exportCSV(_ sessions: [Session]) {
        do {
            let url = try Files.export(data: Data(CSV.export(sessions).utf8), name: "pomodoro-history-\(Self.dayStamp()).csv")
            message = "Exported \(sessions.count) sessions to Downloads/\(url.lastPathComponent)."
        } catch { message = error.localizedDescription }
    }

    func exportAll() {
        do {
            let data = try store.exportAll(templates: library, settings: settings, history: history)
            let url = try Files.export(data: data, name: "pomodoro-data-\(Self.dayStamp()).json")
            message = "All data exported to Downloads/\(url.lastPathComponent)."
        } catch { message = error.localizedDescription }
    }

    func importAll() {
        Files.openJSON { [weak self] url in
            guard let self else { return }
            do {
                let data = try Data(contentsOf: url)
                guard var bundle = store.decodeBundle(data) else {
                    message = "That file isn't a supported Pomodoro export."
                    return
                }
                bundle.settings.launchAtLogin = settings.launchAtLogin
                try store.backupAll()
                try store.replaceAll(with: bundle, previous: ExportBundle(templates: library, settings: settings, history: history))
                message = "Imported \(bundle.history.sessions.count) sessions and \(bundle.templates.templates.count) templates."
                pendingTemplate = nil
                engine = TimerEngine(template: bundle.templates.defaultTemplate)
                library = bundle.templates
                settings = bundle.settings
                history = bundle.history
                syncDisplay(at: lastTick, forceClock: true)
            } catch { message = "Import failed. \(error.localizedDescription)" }
        }
    }

    private static func dayStamp() -> String {
        Date().ISO8601Format(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    }
}
