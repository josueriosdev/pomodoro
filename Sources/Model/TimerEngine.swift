import Foundation

enum Phase {
    case focus, shortBreak, longBreak

    var title: String {
        switch self {
        case .focus: return "Focus"
        case .shortBreak: return "Short break"
        case .longBreak: return "Long break"
        }
    }

    var isBreak: Bool { self != .focus }
}

struct AutoStart {
    var breaks: Bool
    var focus: Bool

    func applies(to phase: Phase) -> Bool { phase == .focus ? focus : breaks }
}

enum TimerEvent {
    case focusEnded(start: Date, end: Date, seconds: Double, completed: Bool)
    case phaseEnded(Phase, next: Phase, natural: Bool)
}

struct TimerEngine {
    static let minimumLoggedSeconds: Double = 60

    private(set) var template: Template
    private(set) var phase: Phase = .focus
    private var completedInCycle = 0
    private var endDate: Date?
    private var pausedRemaining: TimeInterval?
    private var startedDuration: TimeInterval?
    private var focusStart: Date?

    init(template: Template) {
        self.template = template.sanitized
    }

    var isRunning: Bool { endDate != nil }

    func needsTick(at now: Date) -> Bool {
        guard let endDate else { return false }
        return now >= endDate
    }

    private func duration(of phase: Phase) -> TimeInterval {
        switch phase {
        case .focus: return TimeInterval(template.focusMinutes * 60)
        case .shortBreak: return TimeInterval(template.shortBreakMinutes * 60)
        case .longBreak: return TimeInterval(template.longBreakMinutes * 60)
        }
    }

    var currentDuration: TimeInterval { startedDuration ?? duration(of: phase) }

    func remaining(at now: Date) -> TimeInterval {
        guard let endDate else { return pausedRemaining ?? currentDuration }
        return max(0, endDate.timeIntervalSince(now))
    }

    func progress(at now: Date) -> Double {
        let total = currentDuration
        guard total > 0 else { return 0 }
        return min(max(1 - remaining(at: now) / total, 0), 1)
    }

    var hasStarted: Bool {
        startedDuration != nil || phase != .focus || completedInCycle > 0
    }

    private var round: Int { max(1, completedInCycle + (phase == .focus ? 1 : 0)) }

    var roundText: String {
        let r = template.roundsBeforeLongBreak
        return r > 0 ? "round \(min(round, r)) of \(r)" : "round \(round)"
    }

    mutating func start(at now: Date) {
        guard !isRunning else { return }
        startedDuration = currentDuration
        endDate = now.addingTimeInterval(pausedRemaining ?? currentDuration)
        if phase == .focus && focusStart == nil { focusStart = now }
    }

    mutating func pause(at now: Date) {
        guard isRunning else { return }
        pausedRemaining = remaining(at: now)
        endDate = nil
    }

    mutating func toggle(at now: Date) {
        isRunning ? pause(at: now) : start(at: now)
    }

    mutating func tick(at now: Date, auto: AutoStart) -> [TimerEvent] {
        var events: [TimerEvent] = []
        // Anchor each phase to the previous deadline so sleep does not shift the schedule.
        while let end = endDate, now >= end {
            events += advance(at: end, natural: true, auto: auto)
        }
        return events
    }

    mutating func skip(at now: Date, auto: AutoStart) -> [TimerEvent] {
        advance(at: now, natural: false, auto: auto)
    }

    mutating func reset(at now: Date) -> [TimerEvent] {
        var events: [TimerEvent] = []
        if let logged = focusLog(at: now, completed: false) { events.append(logged) }
        self = TimerEngine(template: template)
        return events
    }

    mutating func setTemplate(_ newTemplate: Template) {
        template = newTemplate.sanitized
        if startedDuration == nil && currentDuration == 0 {
            begin(.focus)
        }
    }

    private mutating func begin(_ next: Phase) {
        phase = next
        focusStart = nil
        startedDuration = nil
        pausedRemaining = nil
        endDate = nil
        let rounds = template.roundsBeforeLongBreak
        if next == .focus && rounds > 0 && completedInCycle >= rounds { completedInCycle = 0 }
    }

    private func focusLog(at time: Date, completed: Bool) -> TimerEvent? {
        guard phase == .focus, let start = focusStart else { return nil }
        let elapsed = currentDuration - remaining(at: time)
        guard elapsed >= TimerEngine.minimumLoggedSeconds else { return nil }
        return .focusEnded(start: start, end: time, seconds: elapsed, completed: completed)
    }

    private func nextPhase() -> Phase {
        if phase.isBreak { return .focus }
        let rounds = template.roundsBeforeLongBreak
        if rounds > 0 && completedInCycle >= rounds && template.longBreakMinutes > 0 { return .longBreak }
        return template.shortBreakMinutes > 0 ? .shortBreak : .focus
    }

    private mutating func advance(at time: Date, natural: Bool, auto: AutoStart) -> [TimerEvent] {
        var events: [TimerEvent] = []
        let finished = phase
        if finished == .focus {
            let done = natural || remaining(at: time) <= 0
            if let logged = focusLog(at: time, completed: done) { events.append(logged) }
            completedInCycle += 1
        }
        let next = nextPhase()
        events.append(.phaseEnded(finished, next: next, natural: natural))
        begin(next)
        if auto.applies(to: next) { start(at: time) }
        return events
    }
}
