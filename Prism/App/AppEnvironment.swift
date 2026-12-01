import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class DashboardNavigationModel {
    enum Destination: String, CaseIterable, Identifiable {
        case overview
        case networkTest
        case history
        case diagnostics
        var id: String { rawValue }
    }

    var destination: Destination = .overview
    var isWindowVisible = false
}

@MainActor
@Observable
final class AppEnvironment {
    let settings: SettingsStore
    let historyStore: NetworkHistoryStore
    let lookupService: NetworkLookupService
    let networkViewModel: NetworkStatusViewModel
    let domesticIPv4ViewModel: DomesticIPv4ViewModel
    let settingsViewModel: SettingsViewModel
    let refreshCoordinator: RefreshCoordinator
    let notificationService: NotificationService
    let providerHealth: ProviderHealthRegistry
    let cityLocalizer: CityLocalizer
    let latencyModel = ProbeLatencyModel()
    let networkTestViewModel: NetworkTestViewModel
    let dashboardNavigation = DashboardNavigationModel()
    /// 所选全局快捷键已被系统或其他应用占用。
    private(set) var hotKeyUnavailable = false

    /// 当前已确认的出口是否落在期望地区之外。
    var isOutsideExpectedRegion: Bool {
        settings.regionGuard.isViolated(by: networkViewModel.status)
    }

    var openSettingsAction: (@MainActor () -> Void)?
    var dashboardWindowController: DashboardWindowController?
    @ObservationIgnored private weak var settingsWindow: NSWindow?

    @ObservationIgnored private var notificationTask: Task<Void, Never>?
    @ObservationIgnored private var started = false
    @ObservationIgnored private let globalHotKey = GlobalHotKey()
    @ObservationIgnored private var lastGuardAlertCountry: String?

    init(isUITesting: Bool = ProcessInfo.processInfo.arguments.contains("--ui-testing")) {
        let isShowcase = isUITesting && ProcessInfo.processInfo.arguments.contains("--ui-testing-showcase")
        let testLocationFailure = isUITesting && (
            ProcessInfo.processInfo.arguments.contains("--ui-testing-location-unavailable") ||
            ProcessInfo.processInfo.arguments.contains("--ui-testing-offline-country")
        )
        let uiTestDirectory = isUITesting
            ? FileManager.default.temporaryDirectory
                .appendingPathComponent("prism-ui-tests-\(UUID().uuidString)", isDirectory: true)
            : nil
        let defaults: UserDefaults = isUITesting ? Self.makeUITestDefaults(showcase: isShowcase) : .standard
        settings = SettingsStore(defaults: defaults)
        let countryLookup: any CountryLookingUp = isUITesting
            ? PreviewCountryLookup(country: ProcessInfo.processInfo.arguments.contains("--ui-testing-offline-country") ? "JP" : nil)
            : OfflineCountryLookup()
        networkTestViewModel = NetworkTestViewModel(
            probe: isUITesting ? PreviewNetworkTestProbe(variedLatencies: isShowcase) : NetworkTestService(),
            rtc: isUITesting ? PreviewWebRTCProbe() : WebRTCProbe(),
            countryLookup: countryLookup
        )
        cityLocalizer = isUITesting
            ? CityLocalizer(defaults: defaults, lookup: nil)
            : CityLocalizer(defaults: defaults)
        let previewInfo = isShowcase ? Self.makeShowcaseInfo() : .preview
        if isUITesting {
            let initialEntries: [NetworkHistoryEntry]
            if testLocationFailure {
                initialEntries = []
            } else if isShowcase {
                initialEntries = Self.makeShowcaseHistoryEntries(current: previewInfo)
            } else {
                initialEntries = [NetworkHistoryEntry(info: .preview)]
            }
            historyStore = NetworkHistoryStore(
                fileURL: uiTestDirectory!.appendingPathComponent("history.json"),
                settlingDelay: .zero,
                initialEntries: initialEntries
            )
        } else {
            historyStore = NetworkHistoryStore()
        }
        let cache = NetworkInfoCache(directory: uiTestDirectory)
        providerHealth = ProviderHealthRegistry()
        if isShowcase {
            latencyModel.record(.milliseconds(140))
        }
        let publicIP: any PublicIPProviding = isUITesting
            ? PreviewPublicIPProvider(addresses: previewInfo.addresses)
            : PublicIPService()
        let geo: any GeoIPProvider = isUITesting
            ? PreviewGeoIPProvider(
                info: previewInfo,
                failsLookup: testLocationFailure
            )
            : FallbackGeoIPProvider(providers: [
                IPWhoIsGeoProvider(),
                IPGuideGeoProvider(),
                IPSBGeoProvider(),
                IPIPGeoProvider()
            ], health: providerHealth)
        let privacy: any PrivacyClassifying = isUITesting
            ? PreviewPrivacyProvider(classification: isShowcase ? .notDetected : .suspected)
            : PrivacyClassificationService()
        lookupService = NetworkLookupService(
            publicIPProvider: publicIP,
            geoProvider: geo,
            privacyProvider: privacy,
            cache: cache,
            history: historyStore,
            countryLookup: countryLookup
        )
        networkViewModel = NetworkStatusViewModel(service: lookupService)
        let domesticProbe: any DomesticIPv4Probing = isUITesting
            ? PreviewDomesticIPv4Probe()
            : IPIPDomesticIPv4Probe()
        domesticIPv4ViewModel = DomesticIPv4ViewModel(probe: domesticProbe)
        let launchService = LaunchAtLoginService()
        notificationService = NotificationService()
        settingsViewModel = SettingsViewModel(
            settings: settings,
            launchAtLoginService: launchService,
            notificationService: notificationService
        )
        let exitProbe: any ExitAddressProbing = isUITesting
            ? PreviewExitAddressProbe(
                info: previewInfo,
                isDomesticFallback: ProcessInfo.processInfo.arguments.contains("--ui-testing-domestic-fallback")
            )
            : IPifyExitAddressProbe(latencyRecorder: { [latencyModel] duration in
                Task { @MainActor in latencyModel.record(duration) }
            })
        let realtimeExitMonitor = RealtimeExitMonitor(
            probe: exitProbe,
            lookupService: lookupService,
            sensitivity: settings.detectionSensitivity
        )
        let proxyConfigurationMonitor = ProxyConfigurationMonitor()
        refreshCoordinator = RefreshCoordinator(
            lookupService: lookupService,
            monitor: NetworkMonitor(),
            settings: settings,
            realtimeExitMonitor: realtimeExitMonitor,
            domesticIPv4ViewModel: domesticIPv4ViewModel,
            proxyConfigurationMonitor: proxyConfigurationMonitor
        )
        refreshCoordinator.onNetworkEnvironmentChanged = { [weak networkTestViewModel] reason in
            networkTestViewModel?.invalidate(reason: reason)
        }
    }

    private static func makeUITestDefaults(showcase: Bool = false) -> UserDefaults {
        let suiteName = "com.mraz.prism.ui-tests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else { return .standard }
        defaults.removePersistentDomain(forName: suiteName)
        if showcase {
            defaults.set(CountryFlagStyle.gradient.rawValue, forKey: "menuBar.flagStyle")
            defaults.set(MenuBarDisplayMode.flagAndCode.rawValue, forKey: "menuBar.displayMode")
            defaults.set(DetectionSensitivity.responsive.rawValue, forKey: "detection.sensitivity")
            defaults.set(true, forKey: "notifications.exitChanges")
            defaults.set(true, forKey: "regionGuard.enabled")
            defaults.set("JP, SG", forKey: "regionGuard.countries")
            defaults.set([
                "JP|tokyo": "东京",
                "SG|singapore": "新加坡",
                "US|los angeles": "洛杉矶",
                "HK|hong kong": "香港",
                "CN|shanghai": "上海"
            ], forKey: "cityLocalizer.zhNames")
        }
        return defaults
    }

    private static func makeShowcaseInfo() -> NetworkInfo {
        NetworkInfo(
            addresses: IPAddressSet(ipv4: "203.0.113.42", ipv6: "2001:db8:85a3::42"),
            location: LocationInfo(
                countryCode: "JP",
                region: "Tokyo",
                city: "Tokyo",
                timezone: "Asia/Tokyo",
                latitude: 35.6895,
                longitude: 139.6917
            ),
            network: NetworkIdentity(
                isp: "Example Cloud Tokyo",
                asn: 16509,
                organization: "Example Edge Services Japan",
                networkType: "ISP"
            ),
            privacy: .notDetected,
            providerIdentifier: "ipwho.is",
            routeMode: .proxy,
            exitSource: .overseasIPv4,
            checkedAt: .now,
            locationCheckedAt: .now,
            locationSource: .online
        )
    }

    private static func makeShowcaseHistoryEntries(current: NetworkInfo) -> [NetworkHistoryEntry] {
        let now = Date.now
        let items: [(TimeInterval, String, String?, String, String?, Int?, NetworkRouteMode, ExitSource)] = [
            (-3 * 3600, "198.51.100.86", nil, "CN", "Shanghai", 4134, .direct, .domesticFallback),
            (-2.25 * 3600, "192.0.2.18", nil, "HK", "Hong Kong", 13335, .proxy, .overseasIPv4),
            (-1.5 * 3600, "198.51.100.24", nil, "US", "Los Angeles", 15169, .proxy, .overseasIPv4),
            (-42 * 60, "203.0.113.19", nil, "SG", "Singapore", 13335, .proxy, .overseasIPv4)
        ]
        let previousEntries = items.map { offset, ipv4, ipv6, country, city, asn, route, source in
            let timestamp = now.addingTimeInterval(offset)
            let info = NetworkInfo(
                addresses: IPAddressSet(ipv4: ipv4, ipv6: ipv6),
                location: LocationInfo(countryCode: country, region: nil, city: city, timezone: nil, latitude: nil, longitude: nil),
                network: NetworkIdentity(isp: nil, asn: asn, organization: nil, networkType: nil),
                privacy: .notDetected,
                providerIdentifier: "ipwho.is",
                routeMode: route,
                exitSource: source,
                checkedAt: timestamp,
                locationCheckedAt: timestamp,
                locationSource: .online
            )
            return NetworkHistoryEntry(recordedAt: timestamp, info: info)
        }
        return previousEntries + [NetworkHistoryEntry(recordedAt: now.addingTimeInterval(-12 * 60), info: current)]
    }

    func start() {
        guard !started else { return }
        started = true
        observeAppearance()
        observeHotKey()
        notificationService.install()
        notificationService.onOpenHistory = { [weak self] in self?.showDashboard(.history) }
        networkViewModel.start()
        observeForNotifications()
        refreshCoordinator.start()
    }

    func stop() {
        networkTestViewModel.stop()
        notificationTask?.cancel()
        globalHotKey.unregister()
        refreshCoordinator.stop()
        started = false
    }

    /// 打开设置窗口。菜单栏 accessory 应用必须先激活，否则 SwiftUI Settings 窗口不会出现在前台。
    func openSettings() {
        NSApp.activate()
        if let settingsWindow, settingsWindow.isVisible {
            settingsWindow.makeKeyAndOrderFront(nil)
            Self.dropInitialTextFocus(in: settingsWindow)
        } else if let openSettingsAction {
            // 新建的窗口由 SettingsRootView 挂载后通过 registerSettingsWindow 置前。
            openSettingsAction()
        } else {
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        }
    }

    func registerSettingsWindow(_ window: NSWindow) {
        settingsWindow = window
        Self.moveToPrimaryScreenIfUITesting(window)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        Self.dropInitialTextFocus(in: window)
        DispatchQueue.main.async {
            Self.moveToPrimaryScreenIfUITesting(window)
        }
    }

    private static func moveToPrimaryScreenIfUITesting(_ window: NSWindow) {
        guard ProcessInfo.processInfo.arguments.contains("--ui-testing"),
              let screen = NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        window.setFrameOrigin(NSPoint(
            x: visible.midX - window.frame.width / 2,
            y: visible.midY - window.frame.height / 2
        ))
    }

    /// 打开设置时系统会把第一个输入框设为焦点，光标一直闪烁；改为不默认聚焦任何输入框。
    static func dropInitialTextFocus(in window: NSWindow) {
        DispatchQueue.main.async {
            if window.firstResponder is NSText { window.makeFirstResponder(nil) }
        }
    }

    func showDashboard(_ destination: DashboardNavigationModel.Destination = .overview) {
        dashboardNavigation.destination = destination
        dashboardWindowController?.showWindow()
    }

    func closeActiveWindow(
        keyWindow: NSWindow? = NSApp.keyWindow,
        mainWindow: NSWindow? = NSApp.mainWindow,
        notificationCenter: NotificationCenter = .default
    ) {
        guard let window = keyWindow ?? mainWindow else { return }
        if let sheetParent = window.sheetParent {
            sheetParent.endSheet(window)
            return
        }
        if window.styleMask.contains(.closable) {
            window.performClose(nil)
            return
        }
        if window.isVisible, window.alphaValue > 0 {
            notificationCenter.post(name: .prismClosePopover, object: nil)
        }
    }

    private func observeForNotifications() {
        notificationTask = Task { [weak self, lookupService] in
            var previous: NetworkInfo?
            for await status in lookupService.stream() {
                guard let self else { return }
                cityLocalizer.resolveIfNeeded(for: status)
                if status.isOffline { latencyModel.reset() }
                guard case .online(let current) = status else { continue }
                networkTestViewModel.observedExitChanged(current.addresses)
                let old = previous
                previous = current
                if let old, !old.representsSameExit(as: current) {
                    domesticIPv4ViewModel.refreshIfStale()
                    if settings.changeNotificationsEnabled {
                        await notificationService.notify(
                            Self.changeEvent(from: old, to: current),
                            cityName: { [cityLocalizer] in cityLocalizer.displayCity(for: $0) }
                        )
                    }
                }
                await alertRegionGuardIfNeeded(for: current)
            }
        }
    }

    static func changeEvent(from old: NetworkInfo, to current: NetworkInfo) -> ExitNotificationEvent {
        let wasDomestic = old.exitSource == .domesticFallback
        let isDomestic = current.exitSource == .domesticFallback
        if !wasDomestic && isDomestic { return .fellBackToDomestic(current) }
        if wasDomestic && !isDomestic { return .overseasRecovered(current) }
        return .exitChanged(from: old, to: current)
    }

    /// 同一个越界国家只提醒一次；回到期望地区后重新布防。
    private func alertRegionGuardIfNeeded(for current: NetworkInfo) async {
        let guardRule = settings.regionGuard
        let code = current.location.countryCode.uppercased()
        guard guardRule.isViolated(by: code) else {
            if guardRule.isActive, !code.isEmpty { lastGuardAlertCountry = nil }
            return
        }
        guard lastGuardAlertCountry != code else { return }
        lastGuardAlertCountry = code
        await notificationService.notify(
            .leftExpectedRegion(current, expected: guardRule.expectedCodes),
            cityName: { [cityLocalizer] in cityLocalizer.displayCity(for: $0) }
        )
    }

    private func observeHotKey() {
        hotKeyUnavailable = !globalHotKey.apply(settings.globalHotKey)
        withObservationTracking {
            _ = settings.globalHotKey
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.started else { return }
                self.observeHotKey()
            }
        }
    }

    private func observeAppearance() {
        applyAppearance()
        withObservationTracking {
            _ = settings.appearanceMode
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.started else { return }
                self.observeAppearance()
            }
        }
    }

    private func applyAppearance() {
        NSApp.appearance = switch settings.appearanceMode {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

private struct PreviewPublicIPProvider: PublicIPProviding {
    var addresses: IPAddressSet = NetworkInfo.preview.addresses
    func fetchAddresses() async throws -> IPAddressSet { addresses }
}

private struct PreviewGeoIPProvider: GeoIPProvider {
    let identifier = "preview"
    var info: NetworkInfo = .preview
    var failsLookup = false

    func lookup(ipAddress: String) async throws -> GeoIPResult {
        if failsLookup { throw NetworkFailure.timeout }
        return GeoIPResult(
            location: info.location,
            network: info.network,
            providerIdentifier: identifier
        )
    }
}

private struct PreviewPrivacyProvider: PrivacyClassifying {
    var classification: PrivacyClassification = .suspected
    func classify(ipAddress: String) async throws -> PrivacyClassification { classification }
}

private struct PreviewDomesticIPv4Probe: DomesticIPv4Probing {
    func fetch() async throws -> DomesticIPv4Info {
        DomesticIPv4Info(
            address: "198.51.100.86",
            isChinese: true,
            checkedAt: .now
        )
    }
}

private struct PreviewExitAddressProbe: ExitAddressProbing {
    var info: NetworkInfo = .preview
    var isDomesticFallback = false

    func observeExit() async throws -> ExitObservation {
        ExitObservation(
            addresses: isDomesticFallback ? IPAddressSet(ipv4: "198.51.100.86", ipv6: nil) : info.addresses,
            source: isDomesticFallback ? .domesticFallback : .overseasIPv4,
            routeMode: isDomesticFallback ? .unknown : .proxy,
            preResolvedGeo: isDomesticFallback ? GeoIPResult(
                location: NetworkInfo.preview.location,
                network: NetworkInfo.preview.network,
                providerIdentifier: "preview-domestic"
            ) : nil
        )
    }
}

private struct PreviewCountryLookup: CountryLookingUp {
    let country: String?
    func countryCode(for ipAddress: String) -> String? { country }
}
