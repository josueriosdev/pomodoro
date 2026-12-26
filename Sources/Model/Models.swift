import Foundation

struct Template: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var focusMinutes: Int
    var shortBreakMinutes: Int
    var longBreakMinutes: Int
    var roundsBeforeLongBreak: Int

    init(name: String, focus: Int, short: Int, long: Int, rounds: Int) {
        self.id = UUID()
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
        templates = try c.decode([Template].self, forKey: .templates)
        guard !templates.isEmpty, Set(templates.map(\.id)).count == templates.count else {
            throw DecodingError.dataCorruptedError(forKey: .templates, in: c, debugDescription: "Expected templates with unique IDs")
        }
        defaultID = try c.decodeIfPresent(UUID.self, forKey: .defaultID)
        if !templates.contains(where: { $0.id == defaultID }) { defaultID = templates.first?.id }
    }

    static var starter: TemplateLibrary {
        TemplateLibrary(templates: Template.starters, defaultID: Template.starters.first?.id)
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
        let c = try decoder.container(keyedBy: CodingKeys.self)
        autoStartBreaks = (try? c.decode(Bool.self, forKey: .autoStartBreaks)) ?? autoStartBreaks
        autoStartFocus = (try? c.decode(Bool.self, forKey: .autoStartFocus)) ?? autoStartFocus
        if c.contains(.sound) { sound = try? c.decodeIfPresent(String.self, forKey: .sound) }
        volume = min(max((try? c.decode(Double.self, forKey: .volume)) ?? volume, 0), 1)
        notifications = (try? c.decode(Bool.self, forKey: .notifications)) ?? notifications
        menuBarStyle = (try? c.decode(MenuBarStyle.self, forKey: .menuBarStyle)) ?? menuBarStyle
        focusIcon = (try? c.decode(String.self, forKey: .focusIcon)) ?? focusIcon
        breakIcon = (try? c.decode(String.self, forKey: .breakIcon)) ?? breakIcon
        dailyGoalMinutes = min(1440, max((try? c.decode(Int.self, forKey: .dailyGoalMinutes)) ?? dailyGoalMinutes, 0))
        launchAtLogin = (try? c.decode(Bool.self, forKey: .launchAtLogin)) ?? launchAtLogin
        shortcutEnabled = (try? c.decode(Bool.self, forKey: .shortcutEnabled)) ?? shortcutEnabled
        shortcut = (try? c.decode(Shortcut.self, forKey: .shortcut)) ?? shortcut
        if shortcut.modifiers & (Shortcut.controlFlag | Shortcut.optionFlag | Shortcut.commandFlag) == 0 {
            shortcut = .standard
        }
        currentLabel = (try? c.decode(String.self, forKey: .currentLabel)) ?? currentLabel
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(autoStartBreaks, forKey: .autoStartBreaks)
        try c.encode(autoStartFocus, forKey: .autoStartFocus)
        // Explicit null means sound is off. A missing key uses the default.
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

struct Session: Codable, Identifiable {
    var id = UUID()
    var start: Date
    var end: Date
    var minutes: Double
    var template: String
    var label: String
    var completed: Bool
}

struct History: Codable {
    var sessions: [Session] = []

    init(sessions: [Session] = []) { self.sessions = sessions }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessions = try c.decode([Session].self, forKey: .sessions)
        guard sessions.allSatisfy({ (0...600).contains($0.minutes) }),
              Set(sessions.map(\.id)).count == sessions.count else {
            throw DecodingError.dataCorruptedError(forKey: .sessions, in: c, debugDescription: "Invalid minutes or duplicate session IDs")
        }
    }
}

struct ExportBundle: Codable {
    var version = 1
    var templates: TemplateLibrary
    var settings: Settings
    var history: History
}
