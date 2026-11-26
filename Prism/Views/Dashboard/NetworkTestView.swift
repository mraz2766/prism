import SwiftUI

/// 网络测试页：整页是一张「光学分光台」单卡。
/// 左侧准直入射光射入多切面晶核，色散成每个站点一条 S 型丝绸光轨；
/// 光轨抵达站点后沿采样轴延展，采样结果以光珠绽放、区间以光带铺开。
struct NetworkTestView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var expandedTargets: Set<String> = []
    @State private var hoveredTargetID: String?
    @State private var laneCenters: [String: CGFloat] = [:]
    @State private var viewportHeight: CGFloat = 0
    @State private var headerHeight: CGFloat = 0
    @State private var footerHeight: CGFloat = 0
    @State private var rowExtraHeights: [String: CGFloat] = [:]

    private var model: NetworkTestViewModel { environment.networkTestViewModel }
    private var accent: Color { environment.settings.accentColorChoice.color }
    private var summary: NetworkTestSummary { NetworkTestSummary(results: model.results) }
    private var upperBound: Double { max(300, (model.results.flatMap(\.successful).max() ?? 0) * 1.15) }

    private enum Layout {
        static let outerPadding: CGFloat = 20
        static let headerTop: CGFloat = 22
        static let benchTop: CGFloat = 6
        static let benchInsetTop: CGFloat = 18
        static let benchInsetBottom: CGFloat = 34
        static let footerBottom: CGFloat = 20
        static let rowSpacing: CGFloat = 2
    }

    /// 让分光台撑满窗口：除页头、页脚和展开详情外的高度平均分给每条光轨。
    private var lineHeight: CGFloat {
        let count = CGFloat(max(model.results.count, 1))
        let fixed = Layout.outerPadding * 2 + Layout.headerTop + headerHeight + Layout.benchTop
            + Layout.benchInsetTop + Layout.benchInsetBottom + footerHeight + Layout.footerBottom
            + Layout.rowSpacing * (count - 1) + rowExtraHeights.values.reduce(0, +)
        let available = ((viewportHeight - fixed) / count).rounded(.down)
        return min(OpticalBenchMetrics.maximumLineHeight, max(OpticalBenchMetrics.minimumLineHeight, available))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    header
                    if model.phase == .invalidated {
                        invalidatedNote
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .padding(.horizontal, OpticalBenchMetrics.horizontalPadding)
                .padding(.top, Layout.headerTop)
                .onGeometryChange(for: CGFloat.self) { $0.size.height - Layout.headerTop } action: { headerHeight = $0 }
                bench
                    .padding(.top, Layout.benchTop)
                footer
                    .padding(.horizontal, OpticalBenchMetrics.horizontalPadding)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footerHeight = $0 }
                    .padding(.bottom, Layout.footerBottom)
            }
            .background(cardBackground)
            .padding(Layout.outerPadding)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
        .background(Color(nsColor: .windowBackgroundColor))
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: model.phase)
        .accessibilityIdentifier("network-test.page")
    }

    /// 唯一一张卡：极淡的底色与发丝描边，不再叠加内部碎卡片。
    private var cardBackground: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return shape
            .fill(Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.022))
            .overlay(shape.strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.06), lineWidth: 0.5))
    }

    // MARK: 页头

    private var header: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Text(String(localized: "Network Test"))
                        .font(.title2.bold())
                    webRTCStatus
                }
                Text("\(String(localized: "Response time · stability")) · \(String(localized: "Three samples per site. No bandwidth test."))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            readout
            startButton
        }
    }

    /// 页头右侧的读数：测试中显示进度，完成后显示整体中位数与结论。
    private var readout: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if model.phase == .completed, let quality = summary.quality {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(LatencyFormat.seconds(summary.overallMedian))
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    if summary.overallMedian != nil {
                        Text(verbatim: "s").font(.callout.weight(.medium)).foregroundStyle(.secondary)
                    }
                }
                Text(quality.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(quality.color)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text("\(model.completedSamples)")
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(model.completedSamples)))
                        .foregroundStyle(model.isRunning ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    Text(verbatim: "/\(model.totalSamples)")
                        .font(.callout.weight(.medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Text(phaseLabel)
                    .font(.caption)
                    .foregroundStyle(model.isRunning ? accent : .secondary)
            }
        }
        .frame(minWidth: 86, alignment: .trailing)
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: model.completedSamples)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(phaseLabel) · \(model.completedSamples)/\(model.totalSamples)")
        .accessibilityIdentifier("network-test.phase.\(model.phase.rawValue)")
    }

    private var startButton: some View {
        Button {
            if model.isRunning {
                model.stop()
            } else {
                let addresses: IPAddressSet
                if case .online(let info) = environment.networkViewModel.status {
                    addresses = info.addresses
                } else {
                    addresses = .init(ipv4: nil, ipv6: nil)
                }
                model.start(httpAddresses: addresses)
            }
        } label: {
            Label {
                Text(startButtonTitle)
                    .contentTransition(.opacity)
            } icon: {
                Image(systemName: model.isRunning ? "stop.fill" : (model.startedAt == nil ? "play.fill" : "arrow.clockwise"))
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
            }
            .frame(minWidth: 96)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .tint(model.isRunning ? StatusPalette.stale : accent)
        .keyboardShortcut(.return, modifiers: .command)
        .help(model.isRunning ? String(localized: "Stop test") : String(localized: "Start test"))
        .accessibilityIdentifier("network-test.start")
    }

    private var startButtonTitle: String {
        if model.isRunning { return String(localized: "Stop test") }
        return model.startedAt == nil ? String(localized: "Start test") : String(localized: "Run again")
    }

    private var invalidatedNote: some View {
        Label(
            String(localized: "Network changed. These results are outdated; run a new test."),
            systemImage: "exclamationmark.triangle.fill"
        )
        .font(.callout.weight(.medium))
        .foregroundStyle(StatusPalette.confirming)
        .accessibilityIdentifier("network-test.invalidated")
    }

    // MARK: 分光台

    private var bench: some View {
        VStack(alignment: .leading, spacing: Layout.rowSpacing) {
            ForEach(model.results) { result in
                OpticalSiteRow(
                    result: result,
                    lineHeight: lineHeight,
                    name: displayName(result.target),
                    isSelected: model.selectedTargetID == result.id,
                    isActive: model.activeTargets.contains(result.id),
                    isExpanded: expandedTargets.contains(result.id),
                    accent: accent,
                    onSelect: {
                        withAnimation(reduceMotion ? nil : .smooth(duration: 0.2)) {
                            model.selectedTargetID = result.id
                        }
                    },
                    onToggleDetails: {
                        withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) {
                            if expandedTargets.contains(result.id) {
                                expandedTargets.remove(result.id)
                            } else {
                                expandedTargets.insert(result.id)
                            }
                        }
                    },
                    onHover: { hovering in
                        if hovering {
                            hoveredTargetID = result.id
                        } else if hoveredTargetID == result.id {
                            hoveredTargetID = nil
                        }
                    },
                    onCenterChange: { laneCenters[result.id] = $0 },
                    onExtraHeightChange: { rowExtraHeights[result.id] = $0 }
                )
            }
        }
        .padding(.horizontal, OpticalBenchMetrics.horizontalPadding)
        .padding(.top, Layout.benchInsetTop)
        .padding(.bottom, Layout.benchInsetBottom)
        .frame(maxWidth: .infinity, alignment: .leading)
        .coordinateSpace(name: OpticalSiteRow.space)
        .background {
            OpticalBenchCanvas(
                input: benchInput,
                palette: .init(
                    isDark: colorScheme == .dark,
                    accent: accent,
                    verdict: summary.quality?.color ?? accent,
                    failure: StatusPalette.offline
                )
            )
            .accessibilityHidden(true)
        }
    }

    private var benchInput: OpticalBenchInput {
        OpticalBenchInput(
            lanes: model.results.map { result in
                .init(
                    id: result.id,
                    centerY: laneCenters[result.id],
                    samples: result.samples,
                    low: result.successful.min(),
                    high: result.successful.max(),
                    median: result.median,
                    isActive: model.activeTargets.contains(result.id),
                    isSelected: model.selectedTargetID == result.id,
                    isHovered: hoveredTargetID == result.id
                )
            },
            phase: model.phase,
            upperBound: upperBound,
            reduceMotion: reduceMotion
        )
    }

    // MARK: 页脚

    private var footer: some View {
        let hasData = model.results.contains { !$0.successful.isEmpty }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 28) {
                stat(
                    String(localized: "Overall median"),
                    value: LatencyFormat.seconds(summary.overallMedian),
                    unit: summary.overallMedian == nil ? nil : "s",
                    tint: summary.quality?.color
                )
                stat(
                    String(localized: "Success rate"),
                    value: summary.successRate.map { "\(Int(($0 * 100).rounded()))" } ?? "—",
                    unit: summary.successRate == nil ? nil : "%",
                    tint: nil
                )
                stat(
                    String(localized: "Fastest"),
                    value: summary.fastest.map { displayName($0.target) } ?? "—",
                    unit: summary.fastest.map { "\(LatencyFormat.seconds($0.median)) s" },
                    tint: nil
                )
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Text(
                    hasData || model.isRunning
                        ? String(localized: "Bars span the lowest to highest response; dots mark the median.")
                        : String(localized: "Run a test to compare sites.")
                )
                if let date = model.startedAt {
                    Text(verbatim: "·")
                    Text("\(String(localized: "Test started")) · \(date.formatted(date: .omitted, time: .standard))")
                        .transition(.opacity)
                }
            }
            .font(.caption)
            .foregroundStyle(.tertiary)
        }
    }

    /// 纯文字统计：不加底板，靠字重与留白区分层级。
    private func stat(_ title: String, value: String, unit: String?, tint: Color?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .foregroundStyle(tint ?? .primary)
                    .contentTransition(reduceMotion ? .opacity : .numericText())
                if let unit {
                    Text(unit)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .transition(.opacity)
                }
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: value)
        .accessibilityElement(children: .combine)
    }

    // MARK: WebRTC

    private var webRTCStatus: some View {
        Label {
            Text("WebRTC · \(webRTCLabel)")
                .contentTransition(reduceMotion ? .identity : .opacity)
        } icon: {
            Image(systemName: webRTCSymbol)
                .symbolEffect(.pulse, isActive: model.webRTCRunning && !reduceMotion)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace, options: .nonRepeating))
                .accessibilityHidden(true)
        }
        .tagCapsule(webRTCColor)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: webRTCLabel)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("network-test.webrtc-status")
        .help(String(localized: "WebRTC compares this app's observed exits only. Matching exits do not guarantee privacy in other browsers; missing public candidates or a comparable exit means the result is unknown."))
    }

    private var webRTCLabel: String {
        if model.phase == .invalidated { return String(localized: "Test again") }
        if model.webRTCRunning { return String(localized: "Checking…") }
        guard let report = model.webRTC else { return String(localized: "Not tested") }
        switch report.outcome {
        case .cancelled: return String(localized: "Stopped")
        case .unavailable: return String(localized: "Check unavailable")
        case .timedOut: return String(localized: "Check timed out")
        case .complete:
            switch report.assessment(httpAddresses: model.httpAddresses) {
            case .differentPath: return String(localized: "Exits differ")
            case .matchesObservedExit: return String(localized: "Exits match")
            case .inconclusive: return String(localized: "Unable to determine")
            }
        }
    }

    private var webRTCColor: Color {
        if model.webRTCRunning { return accent }
        guard let report = model.webRTC, model.phase != .invalidated else { return .secondary }
        switch report.assessment(httpAddresses: model.httpAddresses) {
        case .differentPath: return StatusPalette.confirming
        case .matchesObservedExit: return StatusPalette.online
        case .inconclusive: return .secondary
        }
    }

    private var webRTCSymbol: String {
        if model.webRTCRunning { return "dot.radiowaves.left.and.right" }
        if model.phase == .invalidated { return "arrow.clockwise" }
        guard let report = model.webRTC else { return "minus.circle" }
        switch report.assessment(httpAddresses: model.httpAddresses) {
        case .matchesObservedExit: return "checkmark.circle.fill"
        case .differentPath: return "exclamationmark.circle.fill"
        case .inconclusive: return "questionmark.circle"
        }
    }

    private var phaseLabel: String {
        switch model.phase {
        case .idle: String(localized: "Ready")
        case .running: model.progress == 1 ? String(localized: "Checking WebRTC") : String(localized: "Testing…")
        case .completed: String(localized: "Completed")
        case .cancelled: String(localized: "Stopped")
        case .invalidated: String(localized: "Outdated result")
        }
    }

    private func displayName(_ target: NetworkTestTarget) -> String {
        target.id == "baidu" ? String(localized: "Baidu") : target.name
    }
}

extension NetworkTestQuality {
    var color: Color {
        switch self {
        case .excellent, .good: StatusPalette.online
        case .fair: StatusPalette.confirming
        case .poor: StatusPalette.stale
        case .failed: StatusPalette.offline
        }
    }
}

// MARK: - 画布

/// `TimelineView(.animation)` 驱动的分光台画布：每帧推进弹簧，再把结果画进 Canvas。
private struct OpticalBenchCanvas: View {
    let input: OpticalBenchInput
    let palette: OpticalBenchRenderer.Palette
    @State private var kinematics = OpticalBenchKinematics()

    var body: some View {
        TimelineView(.animation(paused: input.reduceMotion)) { context in
            let frame = kinematics.frame(at: context.date.timeIntervalSinceReferenceDate, input: input)
            Canvas { graphics, size in
                OpticalBenchRenderer.draw(frame, palette: palette, in: &graphics, size: size)
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 站点行

/// 一个站点的接收端：图标与名称承接丝绸光轨，中段留空给 Canvas 绘制采样轴，右侧是数值。
private struct OpticalSiteRow: View {
    static let space = "network-test.bench"

    let result: NetworkTestResult
    let lineHeight: CGFloat
    let name: String
    let isSelected: Bool
    let isActive: Bool
    let isExpanded: Bool
    let accent: Color
    let onSelect: () -> Void
    let onToggleDetails: () -> Void
    let onHover: (Bool) -> Void
    let onCenterChange: (CGFloat) -> Void
    let onExtraHeightChange: (CGFloat) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: OpticalBenchMetrics.spacing) {
                Color.clear.frame(width: OpticalBenchMetrics.prismZone, height: 1)
                icon
                Text(name)
                    .font(.callout.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .frame(width: OpticalBenchMetrics.name, alignment: .leading)
                Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                Text(result.median.map { "\(LatencyFormat.seconds($0)) s" } ?? "—")
                    .font(.callout.monospacedDigit().weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(result.median == nil ? .secondary : .primary)
                    .contentTransition(reduceMotion ? .opacity : .numericText())
                    .frame(width: OpticalBenchMetrics.value, alignment: .trailing)
                qualityLabel
                    .frame(width: OpticalBenchMetrics.quality, alignment: .leading)
                Button(action: onToggleDetails) {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isExpanded ? accent : .secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: OpticalBenchMetrics.chevron, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(String(localized: "Sample details"))
                .accessibilityLabel(String(localized: "Sample details"))
                .accessibilityIdentifier("network-test.details.\(result.id)")
            }
            .frame(height: lineHeight)
            .contentShape(Rectangle())
            .onTapGesture(perform: onSelect)
            .onHover(perform: onHover)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .named(Self.space)).midY
            } action: { midY in
                onCenterChange(midY)
            }

            if isExpanded {
                details
                    .padding(.leading, OpticalBenchMetrics.detailLeading)
                    .padding(.bottom, 6)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            } else if !result.samples.isEmpty, result.successful.isEmpty, let failure = result.samples.last?.failure {
                Text(failure)
                    .font(.caption)
                    .foregroundStyle(StatusPalette.confirming)
                    .lineLimit(1)
                    .padding(.leading, OpticalBenchMetrics.detailLeading)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: result)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            onExtraHeightChange(max(0, (height - lineHeight).rounded()))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
        .accessibilityValue(result.median.map { "\(LatencyFormat.seconds($0)) s" } ?? "")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: Text(String(localized: "Select"))) { onSelect() }
    }

    private var icon: some View {
        Image("NetworkTest-\(result.target.id)")
            .resizable()
            .renderingMode(.original)
            .scaledToFit()
            .frame(width: 16, height: 16)
            .frame(width: OpticalBenchMetrics.icon, height: OpticalBenchMetrics.icon)
            .background(.white, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.08), lineWidth: 0.5)
            )
            .shadow(color: isActive ? accent.opacity(0.45) : .clear, radius: 6)
            .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: isActive)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var qualityLabel: some View {
        if let quality = result.quality {
            Text(quality.label)
                .font(.caption.weight(.medium))
                .foregroundStyle(quality.color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .transition(.opacity)
        } else {
            Text(isActive ? String(localized: "Testing…") : String(localized: "Waiting"))
                .font(.caption)
                .foregroundStyle(isActive ? accent : .secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            if result.samples.isEmpty {
                Text(String(localized: "Waiting for samples"))
                    .foregroundStyle(.secondary)
            }
            ForEach(result.samples) { sample in
                HStack(spacing: 8) {
                    Text(verbatim: "#\(sample.round)")
                        .frame(width: 22, alignment: .leading)
                        .foregroundStyle(.tertiary)
                    Text("\(LatencyFormat.seconds(sample.milliseconds)) s")
                        .frame(width: 52, alignment: .trailing)
                    if let code = sample.statusCode {
                        Text(verbatim: "HTTP \(code)")
                            .foregroundStyle(.secondary)
                    }
                    Text(sample.failure ?? String(localized: "Response accepted"))
                        .foregroundStyle(sample.succeeded ? Color.secondary : StatusPalette.confirming)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
                }
            }
        }
        .font(.caption.monospacedDigit())
    }
}
