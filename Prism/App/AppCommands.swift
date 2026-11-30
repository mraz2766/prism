import SwiftUI

struct AppCommands: Commands {
    let environment: AppEnvironment

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button(String(localized: "Open Details")) {
                environment.showDashboard()
            }
            .keyboardShortcut("o", modifiers: [.command])
            Button(String(localized: "Network Test")) {
                environment.showDashboard(.networkTest)
            }
            .keyboardShortcut("t", modifiers: [.command])
            Button(String(localized: "Exit History")) {
                environment.showDashboard(.history)
            }
            .keyboardShortcut("y", modifiers: [.command])
        }
        CommandGroup(replacing: .newItem) {
            Button(String(localized: "Refresh")) {
                environment.refreshCoordinator.triggerManual()
            }
            .keyboardShortcut("r", modifiers: [.command])
        }
        CommandGroup(replacing: .saveItem) {
            Button(String(localized: "Close")) {
                environment.closeActiveWindow()
            }
            .keyboardShortcut("w", modifiers: [.command])
        }
    }
}
