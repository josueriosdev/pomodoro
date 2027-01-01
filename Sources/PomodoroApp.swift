import SwiftUI

@main
struct PomodoroApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        MenuBarExtra {
            PanelView().environmentObject(state)
        } label: {
            MenuBarLabel(menuBar: state.menuBar)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarLabel: View {
    @ObservedObject var menuBar: MenuBarTitle

    var body: some View {
        Text(menuBar.text).monospacedDigit()
    }
}
