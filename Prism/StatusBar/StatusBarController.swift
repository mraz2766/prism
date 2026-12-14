import AppKit
import Observation
import QuartzCore

extension Notification.Name {
    static let prismClosePopover = Notification.Name("com.mraz.prism.closePopover")
}

enum PopoverPresentationAction: Equatable {
    case open
    case close
}

enum PopoverPointerTarget: Equatable {
    case statusItem
    case popover
    case outside
}

struct PopoverPresentationState: Equatable {
    private(set) var isPresented = false

    static let closed = PopoverPresentationState()

    mutating func requestToggle() -> PopoverPresentationAction {
        isPresented.toggle()
        return isPresented ? .open : .close
    }

    mutating func requestClose() -> PopoverPresentationAction? {
        guard isPresented else { return nil }
        isPresented = false
        return .close
    }

    mutating func requestPointerDown(on target: PopoverPointerTarget) -> PopoverPresentationAction? {
        switch target {
        case .statusItem:
            requestToggle()
        case .outside:
            requestClose()
        case .popover:
            nil
        }
    }

    mutating func didClose() {
        isPresented = false
    }
}

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    private let environment: AppEnvironment
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popoverHost: PopoverHost
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var rightClickMonitor: Any?
    private var closeObserver: NSObjectProtocol?
    private var toggleObserver: NSObjectProtocol?
    /// 打开弹窗前处于前台的应用；弹窗关闭后把焦点还给它。
    private var previousApplication: NSRunningApplication?
    private var observing = false
    private var presentationState = PopoverPresentationState.closed
    private var lastRendered: RenderedState?
    private var pendingRenderTask: Task<Void, Never>?
    private var imageCache: [String: NSImage] = [:]
    private var appearanceObservation: NSKeyValueObservation?
    private var appAppearanceObservation: NSKeyValueObservation?
    private var themeNotificationObserver: NSObjectProtocol?
    private var appearanceObserverView: AppearanceObserverView?
    /// 绝大多数候选在 500ms 内确认或撤销；短暂候选不在菜单栏闪烁。
    private let confirmingRevealDelay: Duration = .milliseconds(350)

    private struct RenderedState: Equatable {
        let presentation: MenuBarPresentation
        let flagStyle: CountryFlagStyle
        let appearanceMode: AppearanceMode
        let isDarkMenuBar: Bool
        let effectiveAppearanceName: NSAppearance.Name
        let toolTip: String
        let accessibilityLabel: String
    }

    /// 穿透点击并转发菜单栏按钮的有效外观变化（系统切换浅/深色或桌面壁纸变更时触发）。
    private final class AppearanceObserverView: NSView {
        var onEffectiveAppearanceChange: (() -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            onEffectiveAppearanceChange?()
        }
    }

    init(environment: AppEnvironment) {
        self.environment = environment
        popoverHost = PopoverHost(environment: environment)
        super.init()
        popoverHost.popover.delegate = self
        configureButton()
        observeChanges()
        closeObserver = NotificationCenter.default.addObserver(
            forName: .prismClosePopover,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.requestClosePopover() }
        }
        toggleObserver = NotificationCenter.default.addObserver(
            forName: .prismTogglePopover,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.performPresentationAction(self.presentationState.requestToggle())
            }
        }
    }

    private func configureButton() {
        guard let button = statusItem.button else { return }
        statusItem.autosaveName = "com.mraz.prism.statusItem"
        button.target = self
        button.action = #selector(handleClick(_:))
        button.setAccessibilityExpanded(false)
        installRightClickMonitor()
        let observerView = AppearanceObserverView(frame: button.bounds)
        observerView.autoresizingMask = [.width, .height]
        observerView.onEffectiveAppearanceChange = { [weak self] in
            Task { @MainActor [weak self] in self?.handleAppearanceChange() }
        }
        button.addSubview(observerView)
        appearanceObserverView = observerView

        appearanceObservation = button.observe(\.effectiveAppearance) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.handleAppearanceChange() }
        }
        appAppearanceObservation = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.handleAppearanceChange() }
        }
        themeNotificationObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.handleAppearanceChange(forceRefresh: true) }
        }
        render()
    }

    private func handleAppearanceChange(forceRefresh: Bool = false) {
        if forceRefresh {
            imageCache.removeAll()
            lastRendered = nil
        }
        render()
        if forceRefresh {
            statusItem.button?.needsDisplay = true
        }
    }

    @objc private func handleClick(_ sender: NSStatusBarButton) {
        performPresentationAction(presentationState.requestPointerDown(on: .statusItem))
    }

    private func scheduleRender() {
        pendingRenderTask?.cancel()
        pendingRenderTask = nil
        let status = environment.networkViewModel.status
        let isCandidate: Bool
        if case .verifying = status { isCandidate = true } else { isCandidate = false }
        guard isCandidate, lastRendered?.presentation.badge == nil else {
            render()
            return
        }
        let delay = confirmingRevealDelay
        pendingRenderTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: delay) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.pendingRenderTask = nil
            self.render()
        }
    }

    private func render() {
        guard let button = statusItem.button else { return }
        let flagStyle = environment.settings.countryFlagStyle
        let status = environment.networkViewModel.status
        let presentation = MenuBarLabelRenderer.presentation(
            status: status,
            mode: environment.settings.menuBarDisplayMode,
            flagStyle: flagStyle,
            customTemplate: environment.settings.customMenuTemplate,
            cityOverride: status.info.flatMap { environment.cityLocalizer.displayCity(for: $0) },
            outsideExpectedRegion: environment.isOutsideExpectedRegion
        )

        let toolTip: String
        let accessibilityLabel: String
        let statusDescription: String
        switch status {
        case .stale(_, let failure), .failed(let failure):
            statusDescription = "\(status.shortLabel) · \(failure.userDescription)"
        case .locationUnavailable(_, let failure):
            statusDescription = "\(status.shortLabel) · \(failure.locationDescription)"
        default:
            statusDescription = status.shortLabel
        }
        if let info = status.info {
            let guardNote = environment.isOutsideExpectedRegion
                ? " · \(String(localized: "Outside expected region"))" : ""
            toolTip = "\(statusDescription) · \(Self.summary(of: info, cityLocalizer: environment.cityLocalizer))\(guardNote)"
            accessibilityLabel = "\(statusDescription), \(info.location.localizedCountry())\(guardNote)"
        } else {
            toolTip = statusDescription
            accessibilityLabel = statusDescription
        }

        let effectiveAppearanceName = button.effectiveAppearance.name
        let isDarkMenuBar = (button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)

        // 时间戳等无关字段变化时不重绘菜单栏。
        let state = RenderedState(
            presentation: presentation,
            flagStyle: flagStyle,
            appearanceMode: environment.settings.appearanceMode,
            isDarkMenuBar: isDarkMenuBar,
            effectiveAppearanceName: effectiveAppearanceName,
            toolTip: toolTip,
            accessibilityLabel: accessibilityLabel
        )
        guard state != lastRendered else { return }
        if state.appearanceMode != lastRendered?.appearanceMode
            || state.isDarkMenuBar != lastRendered?.isDarkMenuBar
            || state.effectiveAppearanceName != lastRendered?.effectiveAppearanceName {
            imageCache.removeAll()
        }
        let indicatorChanged = lastRendered.map {
            $0.presentation.indicator != presentation.indicator || $0.flagStyle != flagStyle
        } ?? false
        lastRendered = state

        // 国旗切换时做一次短暂的交叉淡化，而不是硬切。
        if indicatorChanged, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            button.wantsLayer = true
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.16
            fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
            button.layer?.add(fade, forKey: "prism.indicator")
        }
        button.title = presentation.title
        button.image = indicatorImage(for: presentation, style: flagStyle, isDarkMenuBar: isDarkMenuBar)
        button.imagePosition = presentation.title.isEmpty ? .imageOnly : .imageLeading
        button.toolTip = toolTip
        button.setAccessibilityLabel(accessibilityLabel)
    }

    private func indicatorImage(
        for presentation: MenuBarPresentation,
        style: CountryFlagStyle,
        isDarkMenuBar: Bool
    ) -> NSImage? {
        let appearanceKey = isDarkMenuBar ? "dark" : "light"
        let key: String
        switch presentation.indicator {
        case .none:
            return nil
        case .flag(let countryCode):
            key = "flag/\(style.rawValue)/\(countryCode)/\(presentation.badge?.rawValue ?? "-")/\(appearanceKey)"
        case .systemSymbol(let name):
            key = "symbol/\(name)/\(presentation.badge?.rawValue ?? "-")/\(appearanceKey)"
        }
        if let cached = imageCache[key] { return cached }

        let base: NSImage?
        switch presentation.indicator {
        case .none:
            base = nil
        case .flag(let countryCode):
            base = MenuBarFlagImageFactory.flagImage(
                for: countryCode,
                style: style,
                appearance: nil
            )
        case .systemSymbol(let name):
            let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
            image?.isTemplate = true
            image?.size = NSSize(width: 15, height: 15)
            base = image
        }
        guard let base else { return nil }
        let badgedImage = presentation.badge.map { badged(base, with: $0) } ?? base
        let image = MenuBarIconLayout.alignedImage(badgedImage)

        if imageCache.count >= 48 { imageCache.removeAll(keepingCapacity: true) }
        imageCache[key] = image
        return image
    }

    private func badged(_ base: NSImage, with badge: MenuBarStatusBadge) -> NSImage {
        let size = base.size
        let color: NSColor = switch badge {
        case .confirming: StatusPalette.confirmingNSColor
        case .stale: StatusPalette.staleNSColor
        case .guardAlert: StatusPalette.offlineNSColor
        }
        let image = NSImage(size: size, flipped: false) { rect in
            if base.isTemplate, let context = NSGraphicsContext.current?.cgContext {
                context.saveGState()
                context.beginTransparencyLayer(in: rect, auxiliaryInfo: nil)
                base.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
                NSColor.labelColor.setFill()
                rect.fill(using: .sourceAtop)
                context.endTransparencyLayer()
                context.restoreGState()
            } else {
                base.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
            }
            let dot = NSRect(x: rect.maxX - 6.5, y: 1, width: 6, height: 6)
            // 先挖出一圈透明描边，让角标在任意壁纸和菜单栏颜色上都清晰。
            if let context = NSGraphicsContext.current {
                context.saveGraphicsState()
                context.compositingOperation = .destinationOut
                NSColor.black.setFill()
                NSBezierPath(ovalIn: dot.insetBy(dx: -1.25, dy: -1.25)).fill()
                context.restoreGraphicsState()
            }
            color.setFill()
            NSBezierPath(ovalIn: dot).fill()
            return true
        }
        image.isTemplate = false
        return image
    }

    private func observeChanges() {
        guard !observing else { return }
        observing = true
        withObservationTracking {
            _ = environment.networkViewModel.status
            _ = environment.settings.menuBarDisplayMode
            _ = environment.settings.countryFlagStyle
            _ = environment.settings.customMenuTemplate
            _ = environment.settings.appearanceMode
            _ = environment.settings.regionGuardEnabled
            _ = environment.settings.regionGuardCountries
            _ = environment.cityLocalizer.names
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.observing = false
                self.scheduleRender()
                self.observeChanges()
            }
        }
    }

    private func openPopover() {
        guard let button = statusItem.button else {
            _ = presentationState.requestClose()
            presentationState.didClose()
            return
        }
        if case .online(let info) = environment.networkViewModel.status,
           info.location.city?.isEmpty != false {
            Task { await environment.lookupService.refreshMissingCity() }
        }
        installDismissMonitors()
        let frontmost = NSWorkspace.shared.frontmostApplication
        previousApplication = frontmost?.processIdentifier == ProcessInfo.processInfo.processIdentifier
            ? nil : frontmost
        popoverHost.popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        popoverHost.popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        button.highlight(true)
        button.setAccessibilityExpanded(true)
        NSApp.activate()
        popoverHost.popover.contentViewController?.view.window?.makeKey()
    }

    private func closePopover() {
        statusItem.button?.highlight(false)
        statusItem.button?.setAccessibilityExpanded(false)
        removeDismissMonitors()
        if popoverHost.popover.isShown {
            popoverHost.popover.performClose(nil)
        } else {
            presentationState.didClose()
        }
    }

    private func performPresentationAction(_ action: PopoverPresentationAction?) {
        switch action {
        case .open:
            openPopover()
        case .close:
            closePopover()
        case nil:
            break
        }
    }

    private func requestClosePopover() {
        performPresentationAction(presentationState.requestClose())
    }

    private var statusItemScreenFrame: NSRect? {
        guard let button = statusItem.button, let window = button.window else { return nil }
        let frameInWindow = button.convert(button.bounds, to: nil)
        return window.convertToScreen(frameInWindow).insetBy(dx: -4, dy: -4)
    }

    private func isPointerInsideStatusItem(_ event: NSEvent) -> Bool {
        let screenPoint: NSPoint
        if let window = event.window {
            screenPoint = window.convertPoint(toScreen: event.locationInWindow)
        } else {
            screenPoint = event.locationInWindow
        }
        return statusItemScreenFrame?.contains(screenPoint) == true
    }

    private func isStatusItemEvent(_ event: NSEvent) -> Bool {
        guard let statusWindow = statusItem.button?.window, let eventWindow = event.window else {
            return false
        }
        return eventWindow === statusWindow || eventWindow.windowNumber == statusWindow.windowNumber
    }

    private func isPopoverEvent(_ event: NSEvent) -> Bool {
        guard let popoverWindow = popoverHost.popover.contentViewController?.view.window else {
            return false
        }
        return event.window === popoverWindow
    }

    private func installRightClickMonitor() {
        guard rightClickMonitor == nil else { return }
        rightClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .rightMouseDown) { [weak self] event in
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.isPointerInsideStatusItem(event) else { return false }
                self.requestClosePopover()
                self.showContextMenu()
                return true
            }
            return handled ? nil : event
        }
    }

    private func installDismissMonitors() {
        removeDismissMonitors()
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            let screenPoint = event.locationInWindow
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.statusItemScreenFrame?.contains(screenPoint) == true { return }
                self.requestClosePopover()
            }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            let shouldSuppress = MainActor.assumeIsolated { () -> Bool in
                guard let self else { return false }
                guard event.window != nil else { return false }
                if event.type == .leftMouseDown,
                   self.isStatusItemEvent(event) || self.isPointerInsideStatusItem(event) {
                    self.requestClosePopover()
                    return true
                }
                guard !self.isPopoverEvent(event) else { return false }
                self.requestClosePopover()
                return false
            }
            return shouldSuppress ? nil : event
        }
    }

    private func removeDismissMonitors() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor); self.globalMonitor = nil }
        if let localMonitor { NSEvent.removeMonitor(localMonitor); self.localMonitor = nil }
    }

    nonisolated func popoverDidShow(_ notification: Notification) {
        MainActor.assumeIsolated { [weak self] in
            self?.statusItem.button?.highlight(true)
        }
    }

    nonisolated func popoverWillClose(_ notification: Notification) {
        MainActor.assumeIsolated { [weak self] in
            self?.removeDismissMonitors()
        }
    }

    nonisolated func popoverDidClose(_ notification: Notification) {
        MainActor.assumeIsolated { [weak self] in
            guard let self else { return }
            guard !self.popoverHost.popover.isShown else { return }
            self.presentationState.didClose()
            self.statusItem.button?.highlight(false)
            self.statusItem.button?.setAccessibilityExpanded(false)
            self.removeDismissMonitors()
            self.restorePreviousApplicationIfNeeded()
        }
    }

    /// 弹窗是因为按 Esc 或再次点击图标而关闭、且没有打开 Prism 的其它窗口时，把焦点还给之前的应用。
    /// 用户点击其它应用关闭弹窗时系统已经切换了前台，这里不做任何事。
    private func restorePreviousApplicationIfNeeded() {
        defer { previousApplication = nil }
        guard let previousApplication, NSApp.isActive else { return }
        let hasVisibleWindow = NSApp.windows.contains { window in
            window.isVisible && window.canBecomeMain && !(window is NSPanel)
        }
        guard !hasVisibleWindow else { return }
        previousApplication.activate()
    }

    static func summary(of info: NetworkInfo, cityLocalizer: CityLocalizer) -> String {
        var parts: [String] = []
        if info.hasLocation {
            parts.append(info.location.localizedCountry())
            if let city = cityLocalizer.displayCity(for: info), !city.isEmpty { parts.append(city) }
        }
        if let address = info.addresses.preferredForLookup { parts.append(address) }
        return parts.joined(separator: " · ")
    }

    private func showContextMenu() {
        let menu = NSMenu()
        let status = environment.networkViewModel.status
        let header = NSMenuItem(title: contextMenuHeader(for: status), action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        if status.info?.addresses.preferredForLookup != nil {
            menu.addItem(item(title: String(localized: "Copy IP address"), action: #selector(copyAddress), key: "c"))
        }
        menu.addItem(.separator())
        menu.addItem(item(title: String(localized: "Refresh"), action: #selector(refresh), key: "r"))
        menu.addItem(item(title: String(localized: "Open Details"), action: #selector(openDetails), key: "o"))
        menu.addItem(item(title: String(localized: "Network Test"), action: #selector(openNetworkTest), key: "t"))
        menu.addItem(item(title: String(localized: "Exit History"), action: #selector(openHistory), key: "y"))
        menu.addItem(.separator())
        menu.addItem(item(title: String(localized: "Settings…"), action: #selector(openSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(item(title: String(localized: "Quit Prism"), action: #selector(quit), key: "q"))
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    private func contextMenuHeader(for status: NetworkStatus) -> String {
        guard let info = status.info else { return status.shortLabel }
        let summary = Self.summary(of: info, cityLocalizer: environment.cityLocalizer)
        return summary.isEmpty ? status.shortLabel : "\(status.shortLabel) · \(summary)"
    }

    private func item(title: String, action: Selector, key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func refresh() { environment.refreshCoordinator.triggerManual() }
    @objc private func openDetails() { environment.showDashboard() }
    @objc private func openHistory() { environment.showDashboard(.history) }
    @objc private func openNetworkTest() { environment.showDashboard(.networkTest) }
    @objc private func copyAddress() {
        guard let address = environment.networkViewModel.status.info?.addresses.preferredForLookup else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(address, forType: .string)
    }
    @objc private func openSettings() { environment.openSettings() }
    @objc private func quit() { NSApp.terminate(nil) }
}
