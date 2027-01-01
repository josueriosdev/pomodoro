import Charts
import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var state: AppState
    @State private var filter = ""

    var filtered: [Session] {
        filter.isEmpty ? state.history.sessions : state.history.sessions.filter { $0.label.caseInsensitiveCompare(filter) == .orderedSame }
    }

    var body: some View {
        let all = state.stats
        let stats = filter.isEmpty ? all : Stats(sessions: filtered)
        let labels = all.allLabels()
        let goal = state.settings.dailyGoalMinutes
        let today = stats.minutes(on: state.today)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading) {
                    Text("Today").font(.caption).foregroundStyle(.secondary)
                    Text("\(Int(today)) min").font(.title3.bold())
                }
                Spacer()
                VStack(alignment: .leading) {
                    Text("This week").font(.caption).foregroundStyle(.secondary)
                    Text(Self.hours(stats.weekTotal(containing: state.today))).font(.title3.bold())
                }
                Spacer()
                VStack(alignment: .leading) {
                    Text("Streak").font(.caption).foregroundStyle(.secondary)
                    Text("\(all.streak(asOf: state.today, goal: goal)) 🔥").font(.title3.bold())
                }
            }
            if goal > 0 {
                ProgressView(value: min(today, Double(goal)), total: Double(goal)) {
                    Text("\(Int(min(today / Double(goal), 9.99) * 100))% of \(goal) min goal").font(.caption)
                }
            }
            Chart {
                ForEach(stats.week(containing: state.today)) { d in
                    BarMark(x: .value("Day", d.day, unit: .day), y: .value("Minutes", d.minutes))
                        .foregroundStyle(Calendar.current.isDateInToday(d.day) ? Color.red : Color.red.opacity(0.45))
                }
                if goal > 0 { RuleMark(y: .value("Goal", goal)).foregroundStyle(.secondary).lineStyle(StrokeStyle(lineWidth: 1, dash: [3])) }
            }
            .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true) } }
            .chartYAxis { AxisMarks(position: .leading) }
            .frame(height: 80)

            HStack {
                Picker("Label", selection: $filter) {
                    Text("All labels").tag("")
                    ForEach(labels, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .onChange(of: labels) {
                    if !labels.contains(filter) { filter = "" }
                }
                Button { state.exportCSV(stats.sessions) } label: { Label("CSV", systemImage: "square.and.arrow.up") }
                    .help("Export these sessions to CSV")
            }

            if stats.sessions.isEmpty {
                Text("No sessions yet. Finished or stopped focus sessions show up here.")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(stats.groupedByDay(), id: \.day) { group in
                        Section {
                            ForEach(group.sessions) { SessionRow(session: $0) }
                        } header: {
                            HStack {
                                Text(group.day, format: .dateTime.weekday(.wide).month().day())
                                Spacer()
                                Text("\(Int(stats.minutes(on: group.day))) min")
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    static func hours(_ minutes: Double) -> String {
        let m = Int(minutes)
        return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m) min"
    }
}

struct SessionRow: View {
    @EnvironmentObject var state: AppState
    let session: Session

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: session.completed ? "checkmark.circle.fill" : "stop.circle")
                .foregroundStyle(session.completed ? .green : .orange)
                .help(session.completed ? "Completed" : "Stopped early")
            VStack(alignment: .leading, spacing: 1) {
                Text(session.label.isEmpty ? session.template : session.label).lineLimit(1)
                Text("\(session.start, format: .dateTime.hour().minute())–\(session.end, format: .dateTime.hour().minute()) · \(session.template)")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text(String(format: "%.0f min", session.minutes)).monospacedDigit()
            Button { state.deleteSession(session) } label: { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .help("Delete session")
        }
    }
}
