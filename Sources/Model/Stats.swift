import Foundation

struct DayTotal: Identifiable {
    var day: Date
    var minutes: Double
    var id: Date { day }
}

struct Stats {
    let sessions: [Session]
    private let calendar: Calendar
    private let totals: [Date: Double]

    init(sessions: [Session], calendar: Calendar = .current) {
        self.sessions = sessions
        self.calendar = calendar
        totals = sessions.reduce(into: [:]) { totals, session in
            totals[calendar.startOfDay(for: session.start), default: 0] += session.minutes
        }
    }

    func minutes(on day: Date) -> Double {
        totals[calendar.startOfDay(for: day), default: 0]
    }

    func week(containing day: Date) -> [DayTotal] {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: day) else { return [] }
        return (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: interval.start).map { DayTotal(day: $0, minutes: minutes(on: $0)) }
        }
    }

    func weekTotal(containing day: Date) -> Double {
        week(containing: day).reduce(0) { $0 + $1.minutes }
    }

    private func hitGoal(on day: Date, goal: Int) -> Bool {
        let m = minutes(on: day)
        return goal > 0 ? m >= Double(goal) : m > 0
    }

    func streak(asOf today: Date, goal: Int) -> Int {
        var day = calendar.startOfDay(for: today)
        if !hitGoal(on: day, goal: goal) {
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = previous
        }
        var count = 0
        while hitGoal(on: day, goal: goal) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    func groupedByDay() -> [(day: Date, sessions: [Session])] {
        let groups = Dictionary(grouping: sessions) { calendar.startOfDay(for: $0.start) }
        return groups.keys.sorted(by: >).map { key in
            (key, groups[key]!.sorted { $0.start > $1.start })
        }
    }

    func recentLabels(limit: Int = 6) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for s in sessions.sorted(by: { $0.start > $1.start }) {
            let label = s.label.trimmingCharacters(in: .whitespaces)
            guard !label.isEmpty, seen.insert(label.lowercased()).inserted else { continue }
            result.append(label)
            if result.count == limit { break }
        }
        return result
    }

    func allLabels() -> [String] {
        Array(Set(sessions.map { $0.label.trimmingCharacters(in: .whitespaces) }).subtracting([""])).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
}

enum CSV {
    static func export(_ sessions: [Session]) -> String {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        iso.timeZone = .current
        var lines = ["start,end,minutes,template,label,status"]
        for s in sessions.sorted(by: { $0.start < $1.start }) {
            let fields = [
                iso.string(from: s.start),
                iso.string(from: s.end),
                String(format: "%.1f", s.minutes),
                escape(s.template),
                escape(s.label),
                s.completed ? "completed" : "stopped",
            ]
            lines.append(fields.joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func escape(_ value: String) -> String {
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
