import SwiftUI

@main
struct PomodoroApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        MenuBarExtra {
            PanelView().environmentObject(state)
        } label: {
            Text(state.menuTitle).monospacedDigit()
        }
        .menuBarExtraStyle(.window)
    }
}
