import AppKit
import SwiftUI

struct AppLaunchBehavior {
    private static let completedFirstLaunchKey = "app.completedFirstLaunch"

    static func shouldBootstrap(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        if arguments.contains("--ui-testing") { return true }
        return environment["XCTestConfigurationFilePath"] == nil
    }

    static func shouldShowDashboard(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        defaults: UserDefaults = .standard
    ) -> Bool {
        if arguments.contains("--ui-testing") { return true }
        return !defaults.bool(forKey: completedFirstLaunchKey)
    }

    static func markFirstLaunchCompleted(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: completedFirstLaunchKey)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let environment = AppEnvironment()
    private var statusBarController: StatusBarController?
    private var settingsBridgeWindow: NSWindow?
    private var showcasePopoverWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard AppLaunchBehavior.shouldBootstrap() else { return }
        NSApp.setActivationPolicy(.accessory)
        environment.dashboardWindowController = DashboardWindowController(environment: environment)
        statusBarController = StatusBarController(environment: environment)
        installSettingsBridge()
        environment.start()
        if ProcessInfo.processInfo.arguments.contains("--ui-testing-showcase-popover") {
            showShowcasePopoverWindow()
        } else if AppLaunchBehavior.shouldShowDashboard() {
            AppLaunchBehavior.markFirstLaunchCompleted()
            environment.showDashboard()
        }
    }

    /// 纯菜单栏应用没有 Dock 图标；用户再次从启动台或访达打开时给出可见的窗口。
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        environment.showDashboard()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        environment.stop()
    }

    private func installSettingsBridge() {
        let view = SettingsActionCapture { [weak environment] action in
            environment?.openSettingsAction = { action() }
        }
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentView = NSHostingView(rootView: view)
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        panel.isExcludedFromWindowsMenu = true
        panel.orderFrontRegardless()
        settingsBridgeWindow = panel
    }

    private func showShowcasePopoverWindow() {
        let rootView = MenuBarPopoverView()
            .environment(environment)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
            )
        let controller = NSHostingController(rootView: rootView)
        controller.sizingOptions = [.preferredContentSize]
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 300),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.title = "Prism Popover"
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.contentViewController = controller
        window.layoutIfNeeded()
        if let screen = NSScreen.screens.first {
            let visible = screen.visibleFrame
            window.setFrameOrigin(NSPoint(
                x: visible.midX - window.frame.width / 2,
                y: visible.midY - window.frame.height / 2
            ))
        } else {
            window.center()
        }
        showcasePopoverWindow = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}

private struct SettingsActionCapture: View {
    @Environment(\.openSettings) private var openSettings
    let capture: (OpenSettingsAction) -> Void

    var body: some View {
        Color.clear.frame(width: 1, height: 1).onAppear { capture(openSettings) }
    }
}
