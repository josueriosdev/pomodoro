import SwiftUI

struct TimerView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(spacing: 14) {
            Picker("Template", selection: Binding(get: { state.currentTemplate.id }, set: { id in
                if let t = state.library.templates.first(where: { $0.id == id }) { state.requestTemplate(t) }
            })) {
                ForEach(state.library.templates) { t in Text("\(t.name)  ·  \(t.focusMinutes)/\(t.shortBreakMinutes)").tag(t.id) }
            }
            .labelsHidden()

            if let pending = state.pendingTemplate {
                VStack(spacing: 6) {
                    Text("Switch to \(pending.name)? This resets the current session.").font(.caption).multilineTextAlignment(.center)
                    HStack {
                        Button("Cancel") { state.pendingTemplate = nil }
                        Button("Reset & switch") { state.confirmPendingTemplate() }.keyboardShortcut(.defaultAction)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity)
                .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
            }

            TimerDial(state: state, clock: state.clock)

            HStack(spacing: 10) {
                Button { state.reset() } label: { Label("Reset", systemImage: "arrow.counterclockwise") }
                Button { state.toggle() } label: {
                    Label(state.engine.isRunning ? "Pause" : "Start", systemImage: state.engine.isRunning ? "pause.fill" : "play.fill")
                        .frame(width: 80)
                }
                .keyboardShortcut(.space, modifiers: [])
                .buttonStyle(.borderedProminent)
                Button { state.skip() } label: { Label("Skip", systemImage: "forward.end") }
            }
            .controlSize(.large)

            LabelField()
            Spacer(minLength: 0)
            HStack {
                Text("Today \(Int(state.stats.minutes(on: state.today))) / \(state.settings.dailyGoalMinutes) min")
                Spacer()
                if state.settings.shortcutEnabled { Text(state.settings.shortcut.display) }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}

private struct TimerDial: View {
    @ObservedObject var state: AppState
    @ObservedObject var clock: TimerClock

    var body: some View {
        let now = state.engine.isRunning ? clock.now : state.lastTick
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.18), lineWidth: 10)
            Circle()
                .trim(from: 0, to: state.engine.progress(at: now))
                .stroke(ringColor, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(state.engine.isRunning ? .linear(duration: 0.5) : nil, value: now)
            VStack(spacing: 4) {
                Text(state.engine.phase.title).font(.headline).foregroundStyle(ringColor)
                Text(state.timeText(at: now)).font(.system(size: 44, weight: .medium, design: .rounded)).monospacedDigit()
                Text(state.engine.roundText).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(width: 200, height: 200)
    }

    var ringColor: Color { state.engine.phase.isBreak ? .green : .red }
}

struct LabelField: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Label (optional), e.g. Algorithms", text: $state.settings.currentLabel)
                .textFieldStyle(.roundedBorder)
            let recent = state.stats.recentLabels().filter { $0 != state.settings.currentLabel }
            if !recent.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(recent, id: \.self) { label in
                            Button(label) { state.settings.currentLabel = label }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                        if !state.settings.currentLabel.isEmpty {
                            Button { state.settings.currentLabel = "" } label: { Image(systemName: "xmark.circle") }
                                .buttonStyle(.borderless)
                                .help("Clear label")
                        }
                    }
                }
            }
        }
    }
}
