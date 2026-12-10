import SwiftUI

struct MenuBarSettingsView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var systemColorScheme

    @State private var previewState: PreviewState = .online
    @State private var previewColorScheme: ColorScheme?
    @State private var selectedSampleCountry: String?
    @State private var showsTemplateText = false

    private var reveal: Animation? { reduceMotion ? nil : .smooth(duration: 0.28) }
    private var effectivePreviewScheme: ColorScheme { previewColorScheme ?? systemColorScheme }

    var body: some View {
        @Bindable var settings = settings
        VStack(spacing: 0) {
            stickyPreviewHeader

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SettingsGroup(title: String(localized: "Display style"), systemImage: "text.alignleft") {
                        DisplayModeSelector(selection: $settings.menuBarDisplayMode)
                            .padding(10)
                        if settings.menuBarDisplayMode == .custom {
                            customComposer
                                .transition(.settingsReveal)
                        }
                    }

                    SettingsGroup(
                        title: String(localized: "Country flag style"),
                        systemImage: "flag",
                        badge: settings.menuBarDisplayMode == .countryCode
                            ? String(localized: "Popover & history only")
                            : nil,
                        footer: String(localized: "Flag style also applies to the popover, details, and history. Each style uses a compact menu bar rendering.")
                    ) {
                        FlagStyleBrowser(
                            selection: $settings.countryFlagStyle,
                            sampleCountryCode: sampleCountryCode
                        )
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 20)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .scrollIndicators(.automatic)
            .background(
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { SettingsFocus.clear() }
            )
        }
        .onChange(of: systemColorScheme) { _, _ in
            previewColorScheme = nil
        }
    }

    // MARK: 吸顶仿真预览

    private var stickyPreviewHeader: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                MenuBarMockup(
                    presentation: preview(status: previewStatus),
                    flagStyle: settings.countryFlagStyle,
                    previewScheme: effectivePreviewScheme
                )
                .padding(8)

                SettingsDivider()

                previewToolbar
            }
            .background(SettingsCardBackground(cornerRadius: 12))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private var previewToolbar: some View {
        HStack(spacing: 8) {
            Picker(String(localized: "Preview state"), selection: $previewState.animation(reveal)) {
                ForEach(PreviewState.allCases) { state in
                    Text(state.label).tag(state)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.small)
            .fixedSize()

            Spacer(minLength: 6)

            HStack(spacing: 4) {
                ForEach(sampleCountryOptions, id: \.self) { code in
                    let isActive = code == sampleCountryCode
                    Button {
                        withAnimation(reveal) {
                            selectedSampleCountry = (code == liveCountryCode) ? nil : code
                        }
                    } label: {
                        Text(code)
                            .font(.caption.monospaced().weight(isActive ? .semibold : .medium))
                            .foregroundStyle(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                isActive ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.05),
                                in: Capsule()
                            )
                            .overlay(
                                Capsule().strokeBorder(isActive ? Color.accentColor.opacity(0.5) : .clear, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider()
                .frame(height: 14)

            Button {
                withAnimation(reveal) {
                    previewColorScheme = effectivePreviewScheme == .dark ? .light : .dark
                }
            } label: {
                Image(systemName: effectivePreviewScheme == .dark ? "moon.fill" : "sun.max.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(effectivePreviewScheme == .dark ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 24, height: 22)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(String(localized: "Toggle light/dark menu bar preview"))
            .accessibilityLabel(String(localized: "Toggle light/dark menu bar preview"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
    }

    // MARK: 自定义内容

    private var composition: MenuBarTemplateComposition {
        MenuBarTemplateComposition(template: settings.customMenuTemplate)
    }

    private func updateComposition(_ change: (inout MenuBarTemplateComposition) -> Void) {
        var next = composition
        change(&next)
        guard !next.isEmpty else { return }
        withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.3)) {
            settings.customMenuTemplate = next.template
        }
    }

    private var customComposer: some View {
        @Bindable var settings = settings
        let current = composition
        let available = MenuBarTemplateElement.allCases.filter { !current.elements.contains($0) }

        return VStack(spacing: 0) {
            SettingsDivider()
            SettingsRow(title: String(localized: "Show flag")) {
                SettingsSwitch(title: String(localized: "Show flag"), isOn: Binding(
                    get: { current.showsFlag },
                    set: { newValue in updateComposition { $0.showsFlag = newValue } }
                ))
                .disabled(current.showsFlag && current.elements.isEmpty)
                .accessibilityIdentifier("settings.menuBar.custom.flag")
            }
            SettingsDivider()
            SettingsRow(title: String(localized: "Text"), subtitle: String(localized: "Drag to reorder")) {
                FlowLayout(spacing: 6, alignment: .trailing) {
                    if current.elements.isEmpty {
                        Text(String(localized: "None"))
                            .foregroundStyle(.tertiary)
                    }
                    ForEach(Array(current.elements.enumerated()), id: \.element) { index, element in
                        selectedChip(element, index: index, in: current)
                            .transition(.scale(scale: 0.7).combined(with: .opacity))
                    }
                }
            }
            if !available.isEmpty {
                SettingsDivider()
                SettingsRow(title: String(localized: "Add")) {
                    FlowLayout(spacing: 6, alignment: .trailing) {
                        ForEach(available) { element in
                            addChip(element)
                                .transition(.scale(scale: 0.7).combined(with: .opacity))
                        }
                    }
                }
            }
            SettingsDivider()
            SettingsRow(title: String(localized: "Edit as text")) {
                Button {
                    withAnimation(reveal) { showsTemplateText.toggle() }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(showsTemplateText ? 90 : 0))
                        .foregroundStyle(showsTemplateText ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Edit as text"))
            }
            if showsTemplateText {
                VStack(alignment: .leading, spacing: 6) {
                    TextField(String(localized: "Custom template"), text: $settings.customMenuTemplate)
                        .textFieldStyle(.roundedBorder)
                        .font(.body.monospaced())
                    Text(String(localized: "Available placeholders: {flag} {code} {country} {city} {status}. The flag always appears first."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if !MenuBarTemplateComposition.isRepresentable(settings.customMenuTemplate) {
                        Text(String(localized: "The template contains custom text. Editing the items above will replace it."))
                            .font(.caption)
                            .foregroundStyle(StatusPalette.confirming)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
                .transition(.settingsReveal)
            }
        }
    }

    private func selectedChip(
        _ element: MenuBarTemplateElement,
        index: Int,
        in current: MenuBarTemplateComposition
    ) -> some View {
        let canRemove = current.showsFlag || current.elements.count > 1
        return HStack(spacing: 4) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(.tertiary)
            Text(element.label)
                .font(.callout)
            Button {
                updateComposition { $0.elements.remove(at: index) }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 14, height: 14)
                    .background(Color.primary.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canRemove)
            .opacity(canRemove ? 1 : 0.35)
            .help(String(localized: "Remove"))
            .accessibilityIdentifier("settings.menuBar.custom.remove.\(element.rawValue)")
        }
        .padding(.leading, 7)
        .padding(.trailing, 4)
        .padding(.vertical, 3)
        .background(.tint.opacity(0.14), in: Capsule())
        .contentShape(Capsule())
        .draggable(element.rawValue)
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first,
                  let dragged = MenuBarTemplateElement(rawValue: raw),
                  dragged != element else { return false }
            updateComposition { $0.move(dragged, before: element) }
            return true
        }
        .help(String(localized: "Drag to reorder"))
    }

    private func addChip(_ element: MenuBarTemplateElement) -> some View {
        Button {
            updateComposition { $0.elements.append(element) }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "plus")
                    .font(.system(size: 9, weight: .bold))
                Text(element.label)
                    .font(.callout)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(.secondary)
            .overlay(
                Capsule().strokeBorder(
                    Color.secondary.opacity(0.45),
                    style: StrokeStyle(lineWidth: 1, dash: [3, 2])
                )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings.menuBar.custom.add.\(element.rawValue)")
    }

    // MARK: 预览

    private var liveCountryCode: String {
        let code = environment.networkViewModel.status.retainedInfo?.location.countryCode ?? ""
        return CountryFlag.normalizedCode(code) ?? "JP"
    }

    /// 预览用的国家：默认跟随当前出口，也可在预览条切换样本国家。
    private var sampleCountryCode: String {
        selectedSampleCountry ?? liveCountryCode
    }

    private var sampleCountryOptions: [String] {
        var options: [String] = []
        for code in [liveCountryCode, "JP", "US", "CN"] {
            if !options.contains(code) { options.append(code) }
        }
        return options
    }

    private var previewInfo: NetworkInfo {
        if let retained = environment.networkViewModel.status.retainedInfo,
           CountryFlag.normalizedCode(retained.location.countryCode) == sampleCountryCode {
            return retained
        }
        let location: LocationInfo = switch sampleCountryCode {
        case "JP":
            LocationInfo(
                countryCode: "JP", region: "Tokyo", city: "Tokyo",
                timezone: "Asia/Tokyo", latitude: 35.6762, longitude: 139.6503
            )
        case "US":
            LocationInfo(
                countryCode: "US", region: "California", city: "San Jose",
                timezone: "America/Los_Angeles", latitude: 37.3382, longitude: -121.8863
            )
        case "CN":
            NetworkInfo.preview.location
        default:
            LocationInfo(
                countryCode: sampleCountryCode, region: nil, city: nil,
                timezone: nil, latitude: nil, longitude: nil
            )
        }
        return NetworkInfo(
            addresses: NetworkInfo.preview.addresses,
            location: location,
            network: NetworkInfo.preview.network,
            privacy: NetworkInfo.preview.privacy,
            providerIdentifier: "preview",
            routeMode: NetworkInfo.preview.routeMode,
            exitSource: NetworkInfo.preview.exitSource,
            checkedAt: .now
        )
    }

    private var previewStatus: NetworkStatus {
        switch previewState {
        case .online: .online(previewInfo)
        case .confirming: .verifying(previous: previewInfo, candidateAddress: "198.51.100.8")
        case .offline: .offline(previous: previewInfo)
        }
    }

    private func preview(status: NetworkStatus) -> MenuBarPresentation {
        MenuBarLabelRenderer.presentation(
            status: status,
            mode: settings.menuBarDisplayMode,
            flagStyle: settings.countryFlagStyle,
            customTemplate: settings.customMenuTemplate,
            cityOverride: status.info.flatMap { environment.cityLocalizer.displayCity(for: $0) }
        )
    }

    enum PreviewState: String, CaseIterable, Identifiable {
        case online
        case confirming
        case offline

        var id: String { rawValue }

        var label: String {
            switch self {
            case .online: String(localized: "Online")
            case .confirming: String(localized: "Confirming")
            case .offline: String(localized: "Offline")
            }
        }
    }
}

// MARK: - 显示方式直选

private struct DisplayModeSelector: View {
    @Binding var selection: MenuBarDisplayMode
    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            ForEach(MenuBarDisplayMode.allCases) { mode in
                let isSelected = selection == mode
                Button {
                    guard selection != mode else { return }
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.22)) {
                        selection = mode
                    }
                } label: {
                    Text(mode.shortLabel)
                        .font(.callout.weight(isSelected ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 6)
                        .background {
                            let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                            if isSelected {
                                shape
                                    .fill(.tint.opacity(0.12))
                                    .overlay(shape.strokeBorder(.tint.opacity(0.7), lineWidth: 1))
                                    .matchedGeometryEffect(id: "display-mode-selection", in: namespace)
                            } else {
                                shape.fill(Color.primary.opacity(0.035))
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(mode.label)
                .accessibilityLabel(mode.label)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Menu bar shows"))
        .accessibilityIdentifier("settings.menuBar.displayMode")
    }
}

// MARK: - 菜单栏仿真

/// 一小块“桌面 + 菜单栏”：Prism 图标使用与真实菜单栏同一套绘制，样式与外观切换即时生效。
private struct MenuBarMockup: View {
    let presentation: MenuBarPresentation
    let flagStyle: CountryFlagStyle
    let previewScheme: ColorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Spacer(minLength: 0)
                prismItem
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Image(systemName: "switch.2")
                Text(Date.now.formatted(.dateTime.weekday(.abbreviated).hour().minute()))
                    .monospacedDigit()
            }
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(previewScheme == .dark ? Color.white : Color.black.opacity(0.85))
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(previewScheme == .dark ? Color.black.opacity(0.36) : Color.white.opacity(0.58))
            Spacer(minLength: 0)
        }
        .frame(height: 62)
        .background(wallpaper)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        .environment(\.colorScheme, previewScheme)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Menu Bar Preview"))
        .accessibilityValue(presentation.title)
    }

    private var wallpaper: some View {
        ZStack {
            LinearGradient(
                colors: previewScheme == .dark
                    ? [Color(red: 0.12, green: 0.14, blue: 0.24), Color(red: 0.24, green: 0.16, blue: 0.32)]
                    : [Color(red: 0.62, green: 0.76, blue: 0.96), Color(red: 0.93, green: 0.78, blue: 0.86)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [Color.accentColor.opacity(0.42), .clear],
                center: UnitPoint(x: 0.82, y: 1.1),
                startRadius: 4,
                endRadius: 160
            )
        }
    }

    private var prismItem: some View {
        HStack(spacing: 4) {
            indicator
            if !presentation.title.isEmpty {
                Text(presentation.title)
                    .contentTransition(.opacity)
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 22)
        .background(Color.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: presentation)
        .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.3), value: flagStyle)
        .accessibilityIdentifier("settings.menuBar.preview")
    }

    @ViewBuilder
    private var indicator: some View {
        switch presentation.indicator {
        case .none:
            EmptyView()
        case .flag(let countryCode):
            ZStack(alignment: .bottomTrailing) {
                if let image = MenuBarFlagImageFactory.flagImage(
                    for: countryCode,
                    style: flagStyle,
                    appearance: NSAppearance(named: previewScheme == .dark ? .darkAqua : .aqua)
                ) {
                    Image(nsImage: image)
                        .interpolation(flagStyle == .pixel ? .none : .high)
                }
                if let badge = presentation.badge {
                    Circle()
                        .fill(badgeColor(badge))
                        .frame(width: 6, height: 6)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 1))
                        .offset(x: 1, y: 0)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .id("\(flagStyle.rawValue)/\(countryCode)/\(previewScheme == .dark)")
            .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
        case .systemSymbol(let name):
            Image(systemName: name)
        }
    }

    private func badgeColor(_ badge: MenuBarStatusBadge) -> Color {
        switch badge {
        case .confirming: StatusPalette.confirming
        case .stale: StatusPalette.stale
        case .guardAlert: StatusPalette.offline
        }
    }
}

// MARK: - 国旗风格浏览

/// 上方展示当前风格的大图、简介与菜单栏实际尺寸；下方按分组标签切换，避免 18 种风格挤在一屏。
private struct FlagStyleBrowser: View {
    @Binding var selection: CountryFlagStyle
    let sampleCountryCode: String
    @State private var browsingFamily: CountryFlagStyleFamily?
    @State private var bounce = 0
    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var family: CountryFlagStyleFamily { browsingFamily ?? selection.family }

    var body: some View {
        VStack(spacing: 0) {
            SelectedFlagStyleHero(style: selection, sampleCountryCode: sampleCountryCode)
                .padding(12)

            SettingsDivider()

            FlagStyleFamilyTabs(
                selection: family,
                activeFamily: selection.family,
                namespace: namespace
            ) { next in
                withAnimation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.18)) {
                    browsingFamily = next
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)

            let styles = family.styles
            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.flexible(), spacing: 8),
                    count: styles.count <= 5 ? styles.count : 3
                ),
                spacing: 8
            ) {
                ForEach(styles) { style in
                    FlagStyleTile(
                        style: style,
                        sampleCountryCode: sampleCountryCode,
                        isSelected: selection == style,
                        namespace: namespace,
                        bounce: bounce
                    ) {
                        guard selection != style else { return }
                        withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.25)) {
                            selection = style
                        }
                        bounce += 1
                    }
                }
            }
            .id(family)
            .transition(.opacity)
            .padding(10)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Country flag style"))
        .accessibilityIdentifier("settings.menuBar.flagStyle")
    }
}

/// 当前风格的大幅预览、名称、简介，以及浅色/深色菜单栏中的实际尺寸。
private struct SelectedFlagStyleHero: View {
    let style: CountryFlagStyle
    let sampleCountryCode: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            CountryFlagView(
                countryCode: sampleCountryCode,
                style: style,
                diameter: 76,
                containerSize: CGSize(width: 100, height: 74)
            )
            .frame(width: 116, height: 84)
            .background(
                Color.primary.opacity(0.04),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .id("hero/\(style.rawValue)/\(sampleCountryCode)")
            .transition(reduceMotion ? .opacity : .scale(scale: 0.85).combined(with: .opacity))

            VStack(alignment: .leading, spacing: 3) {
                Text(style.family.label)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(style.label)
                    .font(.title3.weight(.semibold))
                Text(style.summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .id("hero-text/\(style.rawValue)")
            .transition(.opacity)

            VStack(alignment: .center, spacing: 5) {
                Text(String(localized: "Actual size"))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                MenuBarSizeSample(style: style, countryCode: sampleCountryCode, dark: false)
                MenuBarSizeSample(style: style, countryCode: sampleCountryCode, dark: true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "Actual size"))
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: style)
        .accessibilityElement(children: .combine)
    }
}

/// 用真实菜单栏绘制，分别放在浅色与深色菜单栏底色上。
private struct MenuBarSizeSample: View {
    let style: CountryFlagStyle
    let countryCode: String
    let dark: Bool

    var body: some View {
        Group {
            if let image = MenuBarFlagImageFactory.flagImage(
                for: countryCode,
                style: style,
                appearance: NSAppearance(named: dark ? .darkAqua : .aqua)
            ) {
                Image(nsImage: image)
                    .interpolation(style == .pixel ? .none : .high)
            }
        }
        .frame(width: 52, height: 24)
        .background(
            dark ? Color(white: 0.16) : Color(white: 0.93),
            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
        .environment(\.colorScheme, dark ? .dark : .light)
    }
}

private struct FlagStyleFamilyTabs: View {
    let selection: CountryFlagStyleFamily
    let activeFamily: CountryFlagStyleFamily
    let namespace: Namespace.ID
    let select: (CountryFlagStyleFamily) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(CountryFlagStyleFamily.allCases) { family in
                let isSelected = family == selection
                Button {
                    select(family)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: family.systemImage)
                            .font(.system(size: 11, weight: .semibold))
                        Text(family.label)
                            .font(.callout.weight(isSelected ? .semibold : .regular))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Text("\(family.styles.count)")
                            .font(.caption2.monospacedDigit().weight(.medium))
                            .foregroundStyle(.tertiary)
                        if family == activeFamily {
                            Circle()
                                .fill(.tint)
                                .frame(width: 5, height: 5)
                                .accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 6)
                    .background {
                        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                        if isSelected {
                            shape
                                .fill(Color.primary.opacity(0.08))
                                .matchedGeometryEffect(id: "flag-style-family", in: namespace)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(family.label)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("settings.menuBar.flagFamily.\(family.rawValue)")
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct FlagStyleTile: View {
    let style: CountryFlagStyle
    let sampleCountryCode: String
    let isSelected: Bool
    let namespace: Namespace.ID
    let bounce: Int
    let action: () -> Void
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                CountryFlagView(
                    countryCode: sampleCountryCode,
                    style: style,
                    diameter: 38,
                    containerSize: CGSize(width: 56, height: 42)
                )
                .keyframeAnimator(initialValue: 1.0, trigger: bounce) { content, scale in
                    content.scaleEffect(isSelected ? scale : 1)
                } keyframes: { _ in
                    if reduceMotion {
                        LinearKeyframe(1.0, duration: 0.01)
                    } else {
                        SpringKeyframe(1.14, duration: 0.14)
                        SpringKeyframe(1.0, duration: 0.32, spring: .bouncy)
                    }
                }
                .offset(y: isHovered && !reduceMotion ? -1.5 : 0)
                .frame(height: 46)

                Text(style.label)
                    .font(.caption.weight(isSelected ? .semibold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .padding(.horizontal, 4)
            .background {
                let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                if isSelected {
                    shape
                        .fill(.tint.opacity(0.1))
                        .overlay(shape.strokeBorder(.tint, lineWidth: 1.5))
                        .matchedGeometryEffect(id: "flag-style-selection", in: namespace)
                } else {
                    shape
                        .fill(Color.primary.opacity(isHovered ? 0.06 : 0.03))
                        .overlay(shape.strokeBorder(Color.primary.opacity(isHovered ? 0.1 : 0), lineWidth: 0.5))
                }
            }
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tint)
                        .padding(5)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { isHovered = hovering }
        }
        .help(style.summary)
        .accessibilityLabel(style.label)
        .accessibilityHint(style.summary)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("settings.menuBar.flagStyle.\(style.rawValue)")
    }
}
