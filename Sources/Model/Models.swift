import Foundation

struct Template: Codable, Identifiable, Equatable, Hashable {
    var id: UUID
    var name: String
    var focusMinutes: Int
    var shortBreakMinutes: Int
    var longBreakMinutes: Int
    var roundsBeforeLongBreak: Int

    init(id: UUID = UUID(), name: String, focus: Int, short: Int, long: Int, rounds: Int) {
        self.id = id
        self.name = name
        self.focusMinutes = focus
        self.shortBreakMinutes = short
        self.longBreakMinutes = long
        self.roundsBeforeLongBreak = rounds
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Untitled"
        focusMinutes = try c.decodeIfPresent(Int.self, forKey: .focusMinutes) ?? 25
        shortBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .shortBreakMinutes) ?? 5
        longBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .longBreakMinutes) ?? 15
        roundsBeforeLongBreak = try c.decodeIfPresent(Int.self, forKey: .roundsBeforeLongBreak) ?? 4
        self = sanitized
    }

    var sanitized: Template {
        var t = self
        t.focusMinutes = min(max(t.focusMinutes, 1), 600)
        t.shortBreakMinutes = min(max(t.shortBreakMinutes, 0), 600)
        t.longBreakMinutes = min(max(t.longBreakMinutes, 0), 600)
        t.roundsBeforeLongBreak = min(max(t.roundsBeforeLongBreak, 0), 50)
        return t
    }

    var summary: String {
        let base = "\(focusMinutes)/\(shortBreakMinutes)"
        if roundsBeforeLongBreak == 0 || longBreakMinutes == 0 { return base + " · no long break" }
        return base + " · long \(longBreakMinutes) after \(roundsBeforeLongBreak)"
    }

    static let starters: [Template] = [
        Template(name: "Deep study", focus: 50, short: 10, long: 30, rounds: 3),
        Template(name: "Classic", focus: 25, short: 5, long: 15, rounds: 4),
        Template(name: "Long block", focus: 90, short: 20, long: 0, rounds: 0),
    ]
}

struct TemplateLibrary: Codable, Equatable {
    var templates: [Template]
    var defaultID: UUID?

    init(templates: [Template], defaultID: UUID?) {
        self.templates = templates
        self.defaultID = defaultID
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        templates = try c.decodeIfPresent([Template].self, forKey: .templates) ?? []
        defaultID = try c.decodeIfPresent(UUID.self, forKey: .defaultID)
        if templates.isEmpty { self = .starter }
    }

    static var starter: TemplateLibrary {
        let list = Template.starters.map { Template(name: $0.name, focus: $0.focusMinutes, short: $0.shortBreakMinutes, long: $0.longBreakMinutes, rounds: $0.roundsBeforeLongBreak) }
        return TemplateLibrary(templates: list, defaultID: list.first?.id)
    }

    var defaultTemplate: Template {
        templates.first { $0.id == defaultID } ?? templates.first ?? Template.starters[0]
    }
}

enum MenuBarStyle: String, Codable, CaseIterable, Identifiable {
    case iconAndTime, timeOnly, iconOnly
    var id: String { rawValue }
    var title: String {
        switch self {
        case .iconAndTime: return "Icon + time"
        case .timeOnly: return "Time only"
        case .iconOnly: return "Icon only"
        }
    }
}

struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32
    var key: String

    static let controlFlag: UInt32 = 0x1000
    static let optionFlag: UInt32 = 0x0800
    static let shiftFlag: UInt32 = 0x0200
    static let commandFlag: UInt32 = 0x0100

    static let standard = Shortcut(keyCode: 35, modifiers: controlFlag | optionFlag, key: "P")

    var display: String {
        var s = ""
        if modifiers & Shortcut.controlFlag != 0 { s += "⌃" }
        if modifiers & Shortcut.optionFlag != 0 { s += "⌥" }
        if modifiers & Shortcut.shiftFlag != 0 { s += "⇧" }
        if modifiers & Shortcut.commandFlag != 0 { s += "⌘" }
        return s + key
    }
}

struct Settings: Codable, Equatable {
    var autoStartBreaks = true
    var autoStartFocus = false
    var sound: String? = "Glass"
    var volume = 0.7
    var notifications = true
    var menuBarStyle = MenuBarStyle.iconAndTime
    var focusIcon = "🍅"
    var breakIcon = "☕️"
    var dailyGoalMinutes = 150
    var launchAtLogin = false
    var shortcutEnabled = true
    var shortcut = Shortcut.standard
    var currentLabel = ""

    init() {}

    init(from decoder: Decoder) throws {
        let d = Settings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        autoStartBreaks = (try? c.decodeIfPresent(Bool.self, forKey: .autoStartBreaks)) ?? d.autoStartBreaks
        autoStartFocus = (try? c.decodeIfPresent(Bool.self, forKey: .autoStartFocus)) ?? d.autoStartFocus
        if c.contains(.sound) { sound = try? c.decodeIfPresent(String.self, forKey: .sound) } else { sound = d.sound }
        volume = min(max((try? c.decodeIfPresent(Double.self, forKey: .volume)) ?? d.volume, 0), 1)
        notifications = (try? c.decodeIfPresent(Bool.self, forKey: .notifications)) ?? d.notifications
        menuBarStyle = (try? c.decodeIfPresent(MenuBarStyle.self, forKey: .menuBarStyle)) ?? d.menuBarStyle
        focusIcon = (try? c.decodeIfPresent(String.self, forKey: .focusIcon)) ?? d.focusIcon
        breakIcon = (try? c.decodeIfPresent(String.self, forKey: .breakIcon)) ?? d.breakIcon
        dailyGoalMinutes = max((try? c.decodeIfPresent(Int.self, forKey: .dailyGoalMinutes)) ?? d.dailyGoalMinutes, 0)
        launchAtLogin = (try? c.decodeIfPresent(Bool.self, forKey: .launchAtLogin)) ?? d.launchAtLogin
        shortcutEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .shortcutEnabled)) ?? d.shortcutEnabled
        shortcut = (try? c.decodeIfPresent(Shortcut.self, forKey: .shortcut)) ?? d.shortcut
        currentLabel = (try? c.decodeIfPresent(String.self, forKey: .currentLabel)) ?? d.currentLabel
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(autoStartBreaks, forKey: .autoStartBreaks)
        try c.encode(autoStartFocus, forKey: .autoStartFocus)
        try c.encode(sound, forKey: .sound)
        try c.encode(volume, forKey: .volume)
        try c.encode(notifications, forKey: .notifications)
        try c.encode(menuBarStyle, forKey: .menuBarStyle)
        try c.encode(focusIcon, forKey: .focusIcon)
        try c.encode(breakIcon, forKey: .breakIcon)
        try c.encode(dailyGoalMinutes, forKey: .dailyGoalMinutes)
        try c.encode(launchAtLogin, forKey: .launchAtLogin)
        try c.encode(shortcutEnabled, forKey: .shortcutEnabled)
        try c.encode(shortcut, forKey: .shortcut)
        try c.encode(currentLabel, forKey: .currentLabel)
    }

    private enum CodingKeys: String, CodingKey {
        case autoStartBreaks, autoStartFocus, sound, volume, notifications, menuBarStyle, focusIcon, breakIcon
        case dailyGoalMinutes, launchAtLogin, shortcutEnabled, shortcut, currentLabel
    }
}

struct Session: Codable, Identifiable, Equatable {
    var id = UUID()
    var start: Date
    var end: Date
    var minutes: Double
    var template: String
    var label: String
    var completed: Bool
}

struct History: Codable, Equatable {
    var sessions: [Session] = []
}

struct ExportBundle: Codable {
    var version = 1
    var templates: TemplateLibrary
    var settings: Settings
    var history: History
}
