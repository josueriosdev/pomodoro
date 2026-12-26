import SwiftUI

struct PanelView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Picker("", selection: $state.tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Button("Quit") { NSApp.terminate(nil) }
                    .buttonStyle(.borderless)
                    .keyboardShortcut("q")
                    .help("Quit Pomodoro (⌘Q)")
            }
            if let message = state.message {
                HStack(alignment: .top) {
                    Text(message).font(.caption).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button { state.message = nil } label: { Image(systemName: "xmark") }.buttonStyle(.borderless)
                }
                .padding(8)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
            }
            Group {
                switch state.tab {
                case .timer: TimerView()
                case .history: HistoryView()
                case .settings: SettingsView()
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(12)
        .frame(width: 340, height: 500)
    }
}
