import SwiftUI

// MARK: - 布局度量

/// 分光台的横向度量。站点行与 Canvas 共用这组常量，光轨、标签与采样轴在每一行都对齐。
enum OpticalBenchMetrics {
    static let horizontalPadding: CGFloat = 24
    /// 左侧留给入射光与晶核的区域宽度。
    static let prismZone: CGFloat = 196
    static let spacing: CGFloat = 10
    static let icon: CGFloat = 24
    static let name: CGFloat = 72
    static let value: CGFloat = 58
    static let quality: CGFloat = 66
    static let chevron: CGFloat = 20

    static let minimumLineHeight: CGFloat = 44
    static let maximumLineHeight: CGFloat = 116
    /// 采样光子从晶核飞到落点所需时间。
    static let flightDuration: TimeInterval = 0.62

    /// 晶核随分光台高度缩放，窗口越高，晶体越大。
    static func crystalRadius(benchHeight: CGFloat) -> CGFloat {
        min(46, max(27, benchHeight * 0.085))
    }
    static var crystalX: CGFloat { horizontalPadding + 66 }
    /// 丝绸光轨的终点：站点图标左缘。
    static var laneStartX: CGFloat { horizontalPadding + prismZone + spacing - 3 }
    /// 采样轴起点：站点名称之后。
    static var trackStartX: CGFloat { horizontalPadding + prismZone + spacing + icon + spacing + name + spacing }
    /// 采样轴到卡片右缘保留的宽度：数值、等级与展开按钮。
    static var trailingReserve: CGFloat {
        horizontalPadding + spacing + value + spacing + quality + spacing + chevron
    }
    /// 详情与失败提示的左缩进，与站点名称对齐。
    static var detailLeading: CGFloat { prismZone + spacing + icon + spacing }
}

// MARK: - 输入

/// 每帧由视图层提供的静态事实；运动学只负责把它们平滑地“演”出来。
struct OpticalBenchInput {
    struct Lane {
        let id: String
        let centerY: CGFloat?
        let samples: [NetworkTestSample]
        let low: Double?
        let high: Double?
        let median: Double?
        let isActive: Bool
        let isSelected: Bool
        let isHovered: Bool
    }

    let lanes: [Lane]
    let phase: NetworkTestViewModel.Phase
    let upperBound: Double
    let reduceMotion: Bool
}

// MARK: - 二阶弹簧

/// 单位质量的阻尼弹簧：a = −k(x − target) − c·v，半隐式欧拉积分。
struct SpringValue {
    var value: Double
    var velocity: Double = 0
    var target: Double

    init(_ value: Double) {
        self.value = value
        self.target = value
    }

    mutating func step(_ dt: Double, _ tuning: SpringTuning) {
        let acceleration = -tuning.stiffness * (value - target) - tuning.damping * velocity
        velocity += acceleration * dt
        value += velocity * dt
    }

    mutating func snap() {
        value = target
        velocity = 0
    }
}

struct SpringTuning {
    let stiffness: Double
    let damping: Double

    /// 近临界阻尼：光带、光轨位移，几乎不过冲。
    static let glide = SpringTuning(stiffness: 140, damping: 22)
    /// 明显欠阻尼：采样光珠绽放时轻微回弹。
    static let bloom = SpringTuning(stiffness: 320, damping: 13)
    /// 慢速柔和：亮度、色彩与刻度上限。
    static let ambient = SpringTuning(stiffness: 46, damping: 13)
    /// 能量脉冲：被冲量激发后较快回落。
    static let energy = SpringTuning(stiffness: 90, damping: 11)
    /// 紧随布局：行展开时光轨几乎同步跟上，只保留一点惯性。
    static let follow = SpringTuning(stiffness: 420, damping: 40)
}

// MARK: - 运动学

/// 持有所有弹簧状态。它不是可观察对象：由 `TimelineView` 每帧推进，不触发 SwiftUI 重新布局。
final class OpticalBenchKinematics {
    struct Bead {
        let round: Int
        let milliseconds: Double?
        let born: TimeInterval
        var scale = SpringValue(0)
        var isDying = false
        var hasLanded = false
    }

    struct Lane {
        var y: SpringValue
        var energy = SpringValue(0.35)
        var low = SpringValue(0)
        var high = SpringValue(0)
        var median = SpringValue(0)
        var bandAlpha = SpringValue(0)
        var medianAlpha = SpringValue(0)
        var beads: [Int: Bead] = [:]
        var hasRange = false
        var hasMedian = false

        mutating func step(_ h: Double) {
            y.step(h, .follow)
            energy.step(h, .energy)
            low.step(h, .glide)
            high.step(h, .glide)
            median.step(h, .glide)
            bandAlpha.step(h, .ambient)
            medianAlpha.step(h, .glide)
            for round in Array(beads.keys) { beads[round]?.scale.step(h, .bloom) }
        }

        mutating func snapAll() {
            y.snap(); energy.snap(); low.snap(); high.snap(); median.snap()
            bandAlpha.snap(); medianAlpha.snap()
            for round in Array(beads.keys) { beads[round]?.scale.snap() }
            beads = beads.filter { !$0.value.isDying }
        }
    }

    private var lastTime: TimeInterval?
    private var lanes: [String: Lane] = [:]
    private var beam = SpringValue(0.5)
    private var completion = SpringValue(0)
    private var spin = SpringValue(0.22)
    private var flash = SpringValue(0)
    private var upper = SpringValue(300)
    private var angle: Double = 0
    /// 每次发射采样光子时晶核向外扩散的波前：(时间, 光轨序号)。
    private var wavefronts: [(time: TimeInterval, lane: Int)] = []
    private var completedAt: TimeInterval?
    private var lastPhase: NetworkTestViewModel.Phase?

    func frame(at time: TimeInterval, input: OpticalBenchInput) -> OpticalBenchFrame {
        let dt = min(max(time - (lastTime ?? time), 0), 1.0 / 20.0)
        lastTime = time
        retarget(input, time: time)
        if input.reduceMotion {
            snapAll()
        } else {
            integrate(dt)
        }
        return makeFrame(time: time, input: input)
    }

    private func retarget(_ input: OpticalBenchInput, time: TimeInterval) {
        switch input.phase {
        case .running: beam.target = 1; spin.target = 1.15
        case .completed: beam.target = 0.78; spin.target = 0.26
        case .invalidated: beam.target = 0.22; spin.target = 0.08
        case .idle, .cancelled: beam.target = 0.5; spin.target = 0.22
        }
        completion.target = input.phase == .completed ? 1 : 0
        upper.target = input.upperBound
        if input.phase != lastPhase {
            completedAt = input.phase == .completed && lastPhase != nil ? time : nil
            lastPhase = input.phase
        }
        wavefronts.removeAll { time - $0.time > 1.6 }

        let liveIDs = Set(input.lanes.map(\.id))
        lanes = lanes.filter { liveIDs.contains($0.key) }

        for (laneIndex, lane) in input.lanes.enumerated() {
            var state = lanes[lane.id] ?? Lane(y: SpringValue(Double(lane.centerY ?? 0)))
            if let y = lane.centerY {
                if state.y.value == 0 { state.y = SpringValue(Double(y)) }
                state.y.target = Double(y)
            }

            var baseline: Double = lane.samples.isEmpty ? 0.32 : 0.55
            if lane.isActive { baseline = 1 }
            if lane.isSelected { baseline += 0.22 }
            if lane.isHovered { baseline += 0.14 }
            if input.phase == .invalidated { baseline *= 0.4 }
            state.energy.target = min(baseline, 1.25)

            // 新采样：绽放光珠，并给光轨与晶核一次冲量。
            let rounds = Set(lane.samples.map(\.round))
            for sample in lane.samples where state.beads[sample.round] == nil || state.beads[sample.round]?.isDying == true {
                var bead = Bead(
                    round: sample.round,
                    milliseconds: sample.succeeded ? sample.milliseconds : nil,
                    born: time
                )
                // 光子先从晶核出发，沿丝绸光轨飞向落点；落地后才绽放。
                if input.reduceMotion {
                    bead.hasLanded = true
                    bead.scale.target = 1
                }
                state.beads[sample.round] = bead
                state.energy.velocity += 3
                flash.velocity += 3.2
                if !input.reduceMotion { wavefronts.append((time, laneIndex)) }
            }
            for (round, var bead) in state.beads where !bead.hasLanded && !bead.isDying
                && time - bead.born >= (bead.milliseconds == nil ? 0.25 : OpticalBenchMetrics.flightDuration) {
                bead.hasLanded = true
                bead.scale.target = 1
                state.beads[round] = bead
                state.energy.velocity += 4
            }
            for (round, var bead) in state.beads where !rounds.contains(round) && !bead.isDying {
                bead.isDying = true
                bead.scale.target = 0
                state.beads[round] = bead
            }

            if let low = lane.low, let high = lane.high {
                if !state.hasRange {
                    // 第一颗光珠落下时光带从中位处展开。
                    let seed = lane.median ?? low
                    state.low = SpringValue(seed)
                    state.high = SpringValue(seed)
                    state.hasRange = true
                }
                state.low.target = low
                state.high.target = high
                state.bandAlpha.target = high - low > 1 ? 1 : 0.55
            } else {
                state.bandAlpha.target = 0
                if state.bandAlpha.value < 0.01 { state.hasRange = false }
            }

            if let median = lane.median {
                if !state.hasMedian {
                    state.median = SpringValue(median)
                    state.hasMedian = true
                }
                state.median.target = median
                state.medianAlpha.target = 1
            } else {
                state.medianAlpha.target = 0
                if state.medianAlpha.value < 0.01 { state.hasMedian = false }
            }
            lanes[lane.id] = state
        }
    }

    private func integrate(_ dt: Double) {
        guard dt > 0 else { return }
        let steps = max(1, Int((dt / (1.0 / 240.0)).rounded(.up)))
        let h = dt / Double(steps)
        for _ in 0..<steps {
            beam.step(h, .ambient)
            completion.step(h, .ambient)
            spin.step(h, .ambient)
            flash.step(h, .energy)
            upper.step(h, .ambient)
            angle += spin.value * h
            for key in Array(lanes.keys) { lanes[key]?.step(h) }
        }
        for key in Array(lanes.keys) {
            guard var lane = lanes[key] else { continue }
            lane.beads = lane.beads.filter { !$0.value.isDying || $0.value.scale.value > 0.02 }
            lanes[key] = lane
        }
        flash.value = max(flash.value, -0.2)
    }

    private func snapAll() {
        beam.snap(); completion.snap(); spin.snap(); flash.snap(); upper.snap()
        for key in Array(lanes.keys) { lanes[key]?.snapAll() }
    }

    private func makeFrame(time: TimeInterval, input: OpticalBenchInput) -> OpticalBenchFrame {
        let laneFrames: [OpticalBenchFrame.Lane] = input.lanes.enumerated().compactMap { index, lane in
            guard lane.centerY != nil, let state = lanes[lane.id] else { return nil }
            let reach = state.hasMedian ? state.median.value : nil
            return .init(
                index: index,
                count: input.lanes.count,
                y: CGFloat(state.y.value),
                energy: state.energy.value,
                low: state.low.value,
                high: state.high.value,
                bandAlpha: state.bandAlpha.value,
                median: state.median.value,
                medianAlpha: state.medianAlpha.value,
                reach: reach,
                isActive: lane.isActive,
                isSelected: lane.isSelected,
                beads: state.beads.values
                    .sorted { $0.round < $1.round }
                    .map { .init(milliseconds: $0.milliseconds, scale: $0.scale.value, age: time - $0.born, hasLanded: $0.hasLanded) }
            )
        }
        return OpticalBenchFrame(
            time: input.reduceMotion ? 0 : time,
            animates: !input.reduceMotion,
            beam: beam.value,
            completion: completion.value,
            angle: input.reduceMotion ? 0.35 : angle,
            flash: flash.value,
            upperBound: max(upper.value, 1),
            lanes: laneFrames,
            wavefronts: input.reduceMotion ? [] : wavefronts.map { .init(age: time - $0.time, lane: $0.lane) },
            completionAge: input.reduceMotion ? nil : completedAt.map { time - $0 }
        )
    }
}

// MARK: - 帧

struct OpticalBenchFrame: Sendable {
    struct Bead: Sendable {
        let milliseconds: Double?
        let scale: Double
        /// 自发射起经过的时间（含飞行）。
        let age: TimeInterval
        let hasLanded: Bool
    }

    struct Wavefront: Sendable {
        let age: TimeInterval
        let lane: Int
    }

    struct Lane: Sendable {
        let index: Int
        let count: Int
        let y: CGFloat
        let energy: Double
        let low: Double
        let high: Double
        let bandAlpha: Double
        let median: Double
        let medianAlpha: Double
        let reach: Double?
        let isActive: Bool
        let isSelected: Bool
        let beads: [Bead]
    }

    let time: TimeInterval
    let animates: Bool
    let beam: Double
    let completion: Double
    let angle: Double
    let flash: Double
    let upperBound: Double
    let lanes: [Lane]
    let wavefronts: [Wavefront]
    let completionAge: TimeInterval?
}

// MARK: - 渲染

/// 把一帧光学状态画进 Canvas：准直入射光 → 多切面晶核 → S 型丝绸光轨 → 采样光珠 → 区间光带。
enum OpticalBenchRenderer {
    struct Palette: Sendable {
        let isDark: Bool
        let accent: Color
        let verdict: Color
        let failure: Color

        func lane(_ index: Int, of count: Int) -> Color {
            // 色散顺序：红 → 金 → 青 → 紫。
            let hue = count <= 1 ? 0.55 : 0.02 + 0.72 * Double(index) / Double(count - 1)
            return isDark
                ? Color(hue: hue, saturation: 0.58, brightness: 1.0)
                : Color(hue: hue, saturation: 0.78, brightness: 0.80)
        }

        var glowBlend: GraphicsContext.BlendMode { isDark ? .plusLighter : .normal }
        var core: Color { isDark ? .white : Color(white: 0.16) }
        /// 浅色背景上白色光点不可见，改用强调色。
        var spark: Color { isDark ? .white : accent }
    }

    /// 一帧内不变的几何：晶核位置、采样轴范围与光轨路径。
    struct Geometry {
        let size: CGSize
        let crystal: CGPoint
        let radius: CGFloat
        let trackStart: CGFloat
        let trackEnd: CGFloat
        let laneSpacing: CGFloat
        let upperBound: Double
        let time: TimeInterval

        init(frame: OpticalBenchFrame, size: CGSize) {
            self.size = size
            let ys = frame.lanes.map(\.y)
            let centerY = ys.isEmpty ? size.height / 2 : ys.reduce(0, +) / CGFloat(ys.count)
            let crystalRadius = OpticalBenchMetrics.crystalRadius(benchHeight: size.height)
            crystal = CGPoint(x: OpticalBenchMetrics.crystalX, y: centerY)
            radius = crystalRadius * CGFloat(1 + 0.05 * max(frame.flash, 0))
            trackStart = OpticalBenchMetrics.trackStartX
            trackEnd = max(trackStart + 40, size.width - OpticalBenchMetrics.trailingReserve)
            if let low = ys.min(), let high = ys.max(), ys.count > 1 {
                laneSpacing = (high - low) / CGFloat(ys.count - 1)
            } else {
                laneSpacing = OpticalBenchMetrics.minimumLineHeight
            }
            upperBound = frame.upperBound
            time = frame.time
        }

        func x(_ milliseconds: Double) -> CGFloat {
            trackStart + CGFloat(min(1, max(0, milliseconds / upperBound))) * (trackEnd - trackStart)
        }

        func silk(_ lane: OpticalBenchFrame.Lane, strand: Double = 0) -> (CGPoint, CGPoint, CGPoint, CGPoint) {
            let fan = (CGFloat(lane.index) - CGFloat(lane.count - 1) / 2) * radius * 0.12
            let start = CGPoint(x: crystal.x + radius * 0.78, y: crystal.y + fan)
            let end = CGPoint(x: OpticalBenchMetrics.laneStartX, y: lane.y)
            let dx = end.x - start.x
            let sway = 2.2 + 2.8 * min(lane.energy, 1.2)
            let phase = Double(lane.index) * 0.9 + strand * 0.7
            let c1 = CGPoint(
                x: start.x + dx * 0.52,
                y: start.y + CGFloat(strand) * sway + CGFloat(sin(time * 1.3 + phase)) * sway
            )
            let c2 = CGPoint(
                x: end.x - dx * 0.52,
                y: end.y - CGFloat(strand) * sway + CGFloat(cos(time * 1.05 + phase)) * sway
            )
            return (start, c1, c2, end)
        }

        func silkPoint(_ lane: OpticalBenchFrame.Lane, _ t: Double) -> CGPoint {
            let (p0, c1, c2, p3) = silk(lane)
            let t = CGFloat(min(1, max(0, t)))
            let m = 1 - t
            return CGPoint(
                x: m * m * m * p0.x + 3 * m * m * t * c1.x + 3 * m * t * t * c2.x + t * t * t * p3.x,
                y: m * m * m * p0.y + 3 * m * m * t * c1.y + 3 * m * t * t * c2.y + t * t * t * p3.y
            )
        }

        /// 晶核 → 丝绸光轨 → 采样轴上的 `reachX`，u ∈ 0…1。
        func route(_ lane: OpticalBenchFrame.Lane, _ u: Double, reachX: CGFloat) -> CGPoint {
            let silkShare = 0.5
            if u <= silkShare { return silkPoint(lane, u / silkShare) }
            let t = CGFloat((u - silkShare) / (1 - silkShare))
            let startX = OpticalBenchMetrics.laneStartX
            return CGPoint(x: startX + (reachX - startX) * t, y: lane.y)
        }
    }

    static func draw(_ frame: OpticalBenchFrame, palette: Palette, in context: inout GraphicsContext, size: CGSize) {
        let geometry = Geometry(frame: frame, size: size)

        drawAmbient(frame, palette: palette, geometry: geometry, in: &context)
        drawAuras(frame, palette: palette, geometry: geometry, in: &context)
        drawBeam(frame, palette: palette, geometry: geometry, in: &context)
        for lane in frame.lanes {
            drawSilk(lane, frame: frame, palette: palette, geometry: geometry, in: &context)
            drawTrack(lane, palette: palette, geometry: geometry, in: &context)
        }
        drawWavefronts(frame, palette: palette, geometry: geometry, in: &context)
        let sweepX = drawCompletionSweep(frame, palette: palette, geometry: geometry, in: &context)
        for lane in frame.lanes {
            drawBand(lane, palette: palette, geometry: geometry, in: &context)
            drawBeads(lane, frame: frame, palette: palette, geometry: geometry, sweepX: sweepX, in: &context)
            if lane.isActive, frame.animates {
                drawPacket(lane, frame: frame, palette: palette, geometry: geometry, in: &context)
            }
        }
        drawCrystal(frame, palette: palette, geometry: geometry, in: &context)
        drawScale(frame, geometry: geometry, in: &context)
    }

    private static func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private static func easeInOut(_ t: Double) -> Double {
        let t = min(1, max(0, t))
        return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }

    // MARK: 环境光与光轨光晕

    private static func drawAmbient(_ frame: OpticalBenchFrame, palette: Palette, geometry: Geometry, in context: inout GraphicsContext) {
        guard palette.isDark else { return }
        let radius = geometry.radius * 5.5
        let strength = 0.16 * (0.55 + 0.45 * frame.beam)
        for (color, weight) in [(palette.accent, 1 - frame.completion), (palette.verdict, frame.completion)] where weight > 0.01 {
            context.fill(circle(geometry.crystal, radius), with: .radialGradient(
                Gradient(colors: [color.opacity(strength * weight), color.opacity(0)]),
                center: geometry.crystal,
                startRadius: 0,
                endRadius: radius
            ))
        }
    }

    /// 每条采样轴背后一抹极淡的色散余晖，随能量呼吸，填充行间留白而不增加线条。
    private static func drawAuras(_ frame: OpticalBenchFrame, palette: Palette, geometry: Geometry, in context: inout GraphicsContext) {
        let height = max(18, geometry.laneSpacing * 0.62)
        context.drawLayer { layer in
            layer.blendMode = palette.glowBlend
            layer.addFilter(.blur(radius: 14))
            for lane in frame.lanes {
                let color = palette.lane(lane.index, of: lane.count)
                let breathe = frame.animates ? 0.85 + 0.15 * sin(frame.time * 0.8 + Double(lane.index) * 1.3) : 1
                let alpha = (palette.isDark ? 0.10 : 0.07) * (0.35 + 0.65 * min(lane.energy, 1.2)) * breathe
                let rect = CGRect(
                    x: OpticalBenchMetrics.laneStartX,
                    y: lane.y - height / 2,
                    width: geometry.trackEnd - OpticalBenchMetrics.laneStartX,
                    height: height
                )
                layer.fill(Path(ellipseIn: rect), with: .linearGradient(
                    Gradient(colors: [color.opacity(alpha), color.opacity(alpha * 0.5), color.opacity(0)]),
                    startPoint: CGPoint(x: rect.minX, y: rect.midY),
                    endPoint: CGPoint(x: rect.maxX, y: rect.midY)
                ))
            }
        }
    }

    // MARK: 准直入射光

    private static func drawBeam(_ frame: OpticalBenchFrame, palette: Palette, geometry: Geometry, in context: inout GraphicsContext) {
        let crystal = geometry.crystal
        let start = CGPoint(x: 0, y: crystal.y)
        let end = CGPoint(x: crystal.x - geometry.radius * 0.86, y: crystal.y)
        var line = Path()
        line.move(to: start)
        line.addLine(to: end)
        let intensity = frame.beam

        context.drawLayer { layer in
            layer.blendMode = palette.glowBlend
            layer.addFilter(.blur(radius: 5))
            layer.stroke(line, with: .linearGradient(
                Gradient(colors: [palette.accent.opacity(0), palette.accent.opacity(0.55 * intensity)]),
                startPoint: start,
                endPoint: end
            ), lineWidth: 6)
        }
        context.stroke(line, with: .linearGradient(
            Gradient(colors: [palette.core.opacity(0), palette.core.opacity(0.75 * intensity)]),
            startPoint: start,
            endPoint: end
        ), lineWidth: 1.4)

        // 光束内一串流动的光子，表明光正在持续射入。
        guard frame.animates else { return }
        let length = Double(end.x - start.x)
        context.drawLayer { layer in
            layer.blendMode = palette.glowBlend
            layer.addFilter(.blur(radius: 1.2))
            for k in 0..<4 {
                let u = (frame.time * (0.35 + 0.65 * intensity) + Double(k) / 4).truncatingRemainder(dividingBy: 1)
                let x = start.x + CGFloat(u * length)
                let alpha = sin(.pi * u) * intensity
                let rect = CGRect(x: x - 8, y: crystal.y - 1.1, width: 16, height: 2.2)
                layer.fill(Capsule().path(in: rect), with: .color(palette.spark.opacity(0.75 * alpha)))
            }
        }
    }

    // MARK: 多切面晶核

    private static func drawCrystal(_ frame: OpticalBenchFrame, palette: Palette, geometry: Geometry, in context: inout GraphicsContext) {
        let center = geometry.crystal
        let radius = geometry.radius
        let glow = (palette.isDark ? 0.42 : 0.22) * (0.5 + 0.5 * frame.beam) + 0.25 * max(frame.flash, 0)
        context.drawLayer { layer in
            layer.blendMode = palette.glowBlend
            for (color, weight) in [(palette.accent, 1 - frame.completion), (palette.verdict, frame.completion)] where weight > 0.01 {
                layer.fill(circle(center, radius * 1.9), with: .radialGradient(
                    Gradient(colors: [color.opacity(glow * weight), color.opacity(0)]),
                    center: center,
                    startRadius: radius * 0.3,
                    endRadius: radius * 1.9
                ))
            }
        }

        let tint = frame.completion > 0.5 ? palette.verdict : palette.accent
        // 六棱晶体：纵向轻微压扁，营造立体透视；光源来自左侧入射光。
        let vertices = (0..<6).map { k -> CGPoint in
            let a = frame.angle + Double(k) * .pi / 3
            return CGPoint(x: center.x + radius * CGFloat(cos(a)), y: center.y + radius * 0.9 * CGFloat(sin(a)))
        }
        for k in 0..<6 {
            var facet = Path()
            facet.move(to: center)
            facet.addLine(to: vertices[k])
            facet.addLine(to: vertices[(k + 1) % 6])
            facet.closeSubpath()
            let normal = frame.angle + (Double(k) + 0.5) * .pi / 3
            let lit = 0.5 + 0.5 * cos(normal - .pi)
            let base = palette.isDark ? 0.10 + 0.22 * lit : 0.08 + 0.20 * lit
            context.fill(facet, with: .color(tint.opacity(base)))
            context.fill(facet, with: .color(palette.core.opacity((palette.isDark ? 0.05 : 0.02) + 0.22 * lit * frame.beam)))
        }

        // 晶体内部的折射：入射点到出射扇面的细光，按光轨颜色分开。
        if let first = frame.lanes.first {
            let entry = CGPoint(x: center.x - radius * 0.62, y: center.y)
            context.drawLayer { layer in
                layer.blendMode = palette.glowBlend
                for lane in frame.lanes {
                    let exit = geometry.silk(lane).0
                    var ray = Path()
                    ray.move(to: entry)
                    ray.addLine(to: exit)
                    let color = palette.lane(lane.index, of: first.count)
                    layer.stroke(ray, with: .linearGradient(
                        Gradient(colors: [palette.core.opacity(0.1), color.opacity(0.25 + 0.35 * min(lane.energy, 1))]),
                        startPoint: entry,
                        endPoint: exit
                    ), lineWidth: 0.8)
                }
            }
        }

        var outline = Path()
        outline.addLines(vertices)
        outline.closeSubpath()
        var spokes = Path()
        for vertex in vertices {
            spokes.move(to: center)
            spokes.addLine(to: vertex)
        }
        context.stroke(outline, with: .color(palette.core.opacity(palette.isDark ? 0.55 : 0.35)), lineWidth: 0.8)
        context.stroke(spokes, with: .color(palette.core.opacity(palette.isDark ? 0.16 : 0.12)), lineWidth: 0.5)

        // 反向旋转的内核，带一点视差。
        let inner = (0..<6).map { k -> CGPoint in
            let a = -frame.angle * 1.6 + Double(k) * .pi / 3
            return CGPoint(x: center.x + radius * 0.4 * CGFloat(cos(a)), y: center.y + radius * 0.36 * CGFloat(sin(a)))
        }
        var core = Path()
        core.addLines(inner)
        core.closeSubpath()
        context.fill(core, with: .color(palette.core.opacity(0.08 + 0.18 * frame.beam)))
        context.stroke(core, with: .color(palette.core.opacity(0.45)), lineWidth: 0.6)

        // 棱角闪光：转到迎光一侧的顶点会闪出一枚四芒星。
        context.drawLayer { layer in
            layer.blendMode = palette.glowBlend
            for (k, vertex) in vertices.enumerated() {
                let a = frame.angle + Double(k) * .pi / 3
                let facing = max(0, cos(a - .pi * 0.82))
                let glint = pow(facing, 14) * (0.4 + 0.6 * frame.beam) + 0.4 * max(frame.flash, 0) * facing
                guard glint > 0.04 else { continue }
                let s = CGFloat(palette.isDark ? 4 + 7 * glint : 3 + 4 * glint)
                var star = Path()
                star.move(to: CGPoint(x: vertex.x - s, y: vertex.y))
                star.addLine(to: CGPoint(x: vertex.x + s, y: vertex.y))
                star.move(to: CGPoint(x: vertex.x, y: vertex.y - s))
                star.addLine(to: CGPoint(x: vertex.x, y: vertex.y + s))
                layer.stroke(star, with: .color(palette.spark.opacity((palette.isDark ? 0.8 : 0.45) * min(glint, 1))), lineWidth: 0.8)
                layer.fill(circle(vertex, 1.6), with: .color(palette.spark.opacity(min(glint, 1))))
            }
        }
    }

    // MARK: 波前与完成扫描

    /// 每发射一枚采样光子，晶核向外扩散一圈对应光轨颜色的波前。
    private static func drawWavefronts(_ frame: OpticalBenchFrame, palette: Palette, geometry: Geometry, in context: inout GraphicsContext) {
        guard let count = frame.lanes.first?.count else { return }
        for wave in frame.wavefronts where wave.age >= 0 && wave.age < 1.4 {
            let t = wave.age / 1.4
            let r = geometry.radius * CGFloat(1 + 2.8 * (1 - pow(1 - t, 3)))
            let alpha = pow(1 - t, 2) * (palette.isDark ? 0.55 : 0.45)
            var ring = Path()
            ring.addEllipse(in: CGRect(x: geometry.crystal.x - r, y: geometry.crystal.y - r * 0.9, width: r * 2, height: r * 1.8))
            context.stroke(ring, with: .color(palette.lane(wave.lane, of: count).opacity(alpha)), lineWidth: 1.4 * (1 - t) + 0.4)
        }
    }

    /// 测试完成时，一道结论色的光幕从左到右扫过所有采样轴，晶核同时放出一圈结论色光环。
    /// 返回光幕当前横坐标，用于让经过的光珠闪亮。
    private static func drawCompletionSweep(
        _ frame: OpticalBenchFrame,
        palette: Palette,
        geometry: Geometry,
        in context: inout GraphicsContext
    ) -> CGFloat? {
        guard let age = frame.completionAge, age < 1.6,
              let top = frame.lanes.map(\.y).min(), let bottom = frame.lanes.map(\.y).max() else { return nil }

        let ringT = min(age / 1.2, 1)
        if ringT < 1 {
            let r = geometry.radius * CGFloat(1 + 4 * (1 - pow(1 - ringT, 3)))
            context.stroke(
                circle(geometry.crystal, r),
                with: .color(palette.verdict.opacity(0.6 * pow(1 - ringT, 1.5))),
                lineWidth: 2 * (1 - ringT) + 0.5
            )
        }

        let sweepT = (age - 0.15) / 1.1
        guard sweepT > 0, sweepT < 1 else { return nil }
        let x = geometry.trackStart - 30 + (geometry.trackEnd - geometry.trackStart + 60) * CGFloat(easeInOut(sweepT))
        let fade = sin(.pi * sweepT)
        let rect = CGRect(
            x: x - 40,
            y: top - geometry.laneSpacing * 0.4,
            width: 80,
            height: bottom - top + geometry.laneSpacing * 0.8
        )
        context.drawLayer { layer in
            layer.blendMode = palette.glowBlend
            layer.addFilter(.blur(radius: 10))
            layer.fill(Path(roundedRect: rect, cornerRadius: 40), with: .linearGradient(
                Gradient(colors: [
                    palette.verdict.opacity(0),
                    palette.verdict.opacity((palette.isDark ? 0.28 : 0.16) * fade),
                    palette.verdict.opacity(0)
                ]),
                startPoint: CGPoint(x: rect.minX, y: rect.midY),
                endPoint: CGPoint(x: rect.maxX, y: rect.midY)
            ))
        }
        var line = Path()
        line.move(to: CGPoint(x: x, y: rect.minY + 10))
        line.addLine(to: CGPoint(x: x, y: rect.maxY - 10))
        context.stroke(line, with: .linearGradient(
            Gradient(colors: [palette.verdict.opacity(0), palette.verdict.opacity(0.5 * fade), palette.verdict.opacity(0)]),
            startPoint: CGPoint(x: x, y: rect.minY),
            endPoint: CGPoint(x: x, y: rect.maxY)
        ), lineWidth: 1)
        return x
    }

    // MARK: S 型丝绸光轨

    private static func drawSilk(
        _ lane: OpticalBenchFrame.Lane,
        frame: OpticalBenchFrame,
        palette: Palette,
        geometry: Geometry,
        in context: inout GraphicsContext
    ) {
        let color = palette.lane(lane.index, of: lane.count)
        let energy = min(max(lane.energy, 0), 1.4)
        let (p0, c1, c2, p3) = geometry.silk(lane)
        var spine = Path()
        spine.move(to: p0)
        spine.addCurve(to: p3, control1: c1, control2: c2)

        context.drawLayer { layer in
            layer.blendMode = palette.glowBlend
            layer.addFilter(.blur(radius: 4))
            layer.stroke(spine, with: .linearGradient(
                Gradient(colors: [color.opacity(0.05), color.opacity(0.32 * energy)]),
                startPoint: p0,
                endPoint: p3
            ), lineWidth: 5)
        }

        // 三股丝线在两端收拢、中段散开，随时间缓慢起伏。
        for strand in [-1.0, 0.0, 1.0] {
            let (s0, s1, s2, s3) = geometry.silk(lane, strand: strand)
            var path = Path()
            path.move(to: s0)
            path.addCurve(to: s3, control1: s1, control2: s2)
            let alpha = (strand == 0 ? 0.62 : 0.34) * (0.35 + 0.65 * energy)
            context.stroke(path, with: .linearGradient(
                Gradient(colors: [palette.core.opacity(alpha * 0.55), color.opacity(alpha)]),
                startPoint: s0,
                endPoint: s3
            ), lineWidth: strand == 0 ? 1.2 : 0.7)
        }

        // 沿丝线流动的光子：能量越高，数量越多、流速越快。
        guard frame.animates else { return }
        let count = 2 + Int((3 * min(energy, 1.2)).rounded())
        let speed = 0.12 + 0.32 * min(energy, 1.2)
        context.drawLayer { layer in
            layer.blendMode = palette.glowBlend
            for k in 0..<count {
                let u = (frame.time * speed + Double(k) / Double(count) + Double(lane.index) * 0.17)
                    .truncatingRemainder(dividingBy: 1)
                let point = geometry.silkPoint(lane, u)
                let alpha = sin(.pi * u) * (0.3 + 0.55 * min(energy, 1))
                let r = 1.3 + CGFloat(0.9 * min(energy, 1))
                layer.fill(circle(point, r * 3), with: .radialGradient(
                    Gradient(colors: [color.opacity(0.45 * alpha), color.opacity(0)]),
                    center: point, startRadius: 0, endRadius: r * 3
                ))
                layer.fill(circle(point, r), with: .color((palette.isDark ? Color.white : color).opacity(0.85 * alpha)))
            }
        }
    }

    private static func drawTrack(_ lane: OpticalBenchFrame.Lane, palette: Palette, geometry: Geometry, in context: inout GraphicsContext) {
        let color = palette.lane(lane.index, of: lane.count)
        let start = CGPoint(x: geometry.trackStart, y: lane.y)
        let end = CGPoint(x: geometry.trackEnd, y: lane.y)
        var line = Path()
        line.move(to: start)
        line.addLine(to: end)
        let alpha = (palette.isDark ? 0.14 : 0.18) + 0.12 * min(lane.energy, 1)
        context.stroke(line, with: .linearGradient(
            Gradient(colors: [color.opacity(alpha), color.opacity(alpha * 0.25)]),
            startPoint: start,
            endPoint: end
        ), lineWidth: 1)
    }

    // MARK: 区间光带

    private static func drawBand(_ lane: OpticalBenchFrame.Lane, palette: Palette, geometry: Geometry, in context: inout GraphicsContext) {
        guard lane.bandAlpha > 0.01 else { return }
        let color = palette.lane(lane.index, of: lane.count)
        let left = geometry.x(min(lane.low, lane.high)) - 5
        let right = geometry.x(max(lane.low, lane.high)) + 5
        let height: CGFloat = lane.isSelected ? 10 : 8
        let rect = CGRect(x: left, y: lane.y - height / 2, width: max(right - left, height), height: height)
        let alpha = lane.bandAlpha * (lane.isSelected ? 1 : 0.8)

        context.drawLayer { layer in
            layer.blendMode = palette.glowBlend
            layer.addFilter(.blur(radius: 6))
            layer.fill(Capsule().path(in: rect.insetBy(dx: -2, dy: -3)), with: .color(color.opacity(0.32 * alpha)))
        }
        context.fill(Capsule().path(in: rect), with: .linearGradient(
            Gradient(colors: [color.opacity(0.16 * alpha), color.opacity(0.42 * alpha), color.opacity(0.16 * alpha)]),
            startPoint: CGPoint(x: rect.minX, y: rect.midY),
            endPoint: CGPoint(x: rect.maxX, y: rect.midY)
        ))
    }

    // MARK: 采样光珠

    private static func drawBeads(
        _ lane: OpticalBenchFrame.Lane,
        frame: OpticalBenchFrame,
        palette: Palette,
        geometry: Geometry,
        sweepX: CGFloat?,
        in context: inout GraphicsContext
    ) {
        let color = palette.lane(lane.index, of: lane.count)
        let flight = OpticalBenchMetrics.flightDuration
        for (offset, bead) in lane.beads.enumerated() {
            if let value = bead.milliseconds {
                let target = CGPoint(x: geometry.x(value), y: lane.y)

                // 飞行中的采样光子：沿丝绸光轨与采样轴飞向落点，带渐隐拖尾。
                if !bead.hasLanded {
                    guard frame.animates, bead.age < flight else { continue }
                    context.drawLayer { layer in
                        layer.blendMode = palette.glowBlend
                        for k in stride(from: 5, through: 0, by: -1) {
                            let u = easeInOut(bead.age / flight - Double(k) * 0.025)
                            let p = geometry.route(lane, u, reachX: target.x)
                            let r: CGFloat = k == 0 ? 3.2 : 2.4 - CGFloat(k) * 0.3
                            layer.fill(circle(p, r), with: .color(color.opacity(k == 0 ? 1 : 0.5 * (1 - Double(k) / 6))))
                        }
                        let head = geometry.route(lane, easeInOut(bead.age / flight), reachX: target.x)
                        layer.fill(circle(head, 9), with: .radialGradient(
                            Gradient(colors: [color.opacity(0.5), color.opacity(0)]),
                            center: head, startRadius: 0, endRadius: 9
                        ))
                        layer.fill(circle(head, 1.3), with: .color(.white))
                    }
                    continue
                }

                let scale = CGFloat(max(bead.scale, 0))
                guard scale > 0.01 else { continue }
                // 落地涟漪：两圈先后扩散并淡出。
                let landed = bead.age - flight
                for (delay, reach) in [(0.0, 22.0), (0.14, 34.0)] {
                    let t = (landed - delay) / 0.9
                    guard frame.animates, t >= 0, t < 1 else { continue }
                    let r = 4 + CGFloat(t * reach)
                    context.stroke(circle(target, r), with: .color(color.opacity(0.55 * (1 - t))), lineWidth: 1)
                }
                // 完成扫描经过时，光珠短暂增亮。
                let swept = sweepX.map { exp(-pow(Double(target.x - $0) / 26, 2)) } ?? 0
                let halo = (7.5 + 6 * CGFloat(swept)) * scale
                context.drawLayer { layer in
                    layer.blendMode = palette.glowBlend
                    layer.fill(circle(target, halo), with: .radialGradient(
                        Gradient(colors: [color.opacity(0.5 + 0.4 * swept), color.opacity(0)]),
                        center: target, startRadius: 0, endRadius: halo
                    ))
                }
                context.fill(circle(target, 3.1 * scale), with: .color(color))
                context.fill(circle(target, 1.3 * scale), with: .color(.white.opacity(0.9)))
            } else {
                // 失败采样：轴末端一枚细小的叉，按出现顺序轻微错开。
                let scale = CGFloat(max(bead.scale, 0))
                guard scale > 0.01 else { continue }
                let center = CGPoint(x: geometry.trackEnd - CGFloat(offset) * 9, y: lane.y)
                let s = 3.2 * scale
                var cross = Path()
                cross.move(to: CGPoint(x: center.x - s, y: center.y - s))
                cross.addLine(to: CGPoint(x: center.x + s, y: center.y + s))
                cross.move(to: CGPoint(x: center.x + s, y: center.y - s))
                cross.addLine(to: CGPoint(x: center.x - s, y: center.y + s))
                context.stroke(cross, with: .color(palette.failure.opacity(0.85)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
        }

        guard lane.medianAlpha > 0.01 else { return }
        let point = CGPoint(x: geometry.x(lane.median), y: lane.y)
        let r: CGFloat = lane.isSelected ? 6.5 : 5.5
        context.fill(circle(point, r), with: .color(color.opacity(lane.medianAlpha)))
        context.stroke(circle(point, r), with: .color(.white.opacity(0.92 * lane.medianAlpha)), lineWidth: 1.6)
    }

    // MARK: 往返探测光包

    /// 1.3 秒一个往返：0 → 1 → 0，出发减速、返回加速。
    static func roundTrip(_ time: TimeInterval) -> Double {
        let period = 1.3
        let phase = (time.truncatingRemainder(dividingBy: period) + period).truncatingRemainder(dividingBy: period) / period
        if phase < 0.5 {
            let t = phase * 2
            return 1 - (1 - t) * (1 - t)
        }
        let t = (phase - 0.5) * 2
        return 1 - t * t
    }

    private static func drawPacket(
        _ lane: OpticalBenchFrame.Lane,
        frame: OpticalBenchFrame,
        palette: Palette,
        geometry: Geometry,
        in context: inout GraphicsContext
    ) {
        let color = palette.lane(lane.index, of: lane.count)
        let reachX = lane.reach.map(geometry.x) ?? (geometry.trackStart + 140)

        // 带拖尾的彗星光点，沿光轨飞出再返回晶核。
        context.drawLayer { layer in
            layer.blendMode = palette.glowBlend
            for k in stride(from: 6, through: 0, by: -1) {
                let p = geometry.route(lane, roundTrip(frame.time - Double(k) * 0.022), reachX: reachX)
                let r = k == 0 ? 3.6 : 2.6 - CGFloat(k) * 0.25
                let alpha = k == 0 ? 1 : 0.5 * (1 - Double(k) / 7)
                layer.fill(circle(p, r), with: .color(color.opacity(alpha)))
            }
            let head = geometry.route(lane, roundTrip(frame.time), reachX: reachX)
            layer.fill(circle(head, 10), with: .radialGradient(
                Gradient(colors: [color.opacity(0.55), color.opacity(0)]),
                center: head, startRadius: 0, endRadius: 10
            ))
            layer.fill(circle(head, 1.4), with: .color(.white))
        }
    }

    // MARK: 极简刻度

    private static func drawScale(_ frame: OpticalBenchFrame, geometry: Geometry, in context: inout GraphicsContext) {
        guard let last = frame.lanes.map(\.y).max() else { return }
        let y = min(geometry.size.height - 6, last + 24)
        let style = Color.secondary.opacity(0.7)
        context.draw(
            Text(verbatim: "0").font(.caption2.monospacedDigit()).foregroundStyle(style),
            at: CGPoint(x: geometry.trackStart, y: y),
            anchor: .leading
        )
        context.draw(
            Text(verbatim: String(format: "%.1f s", frame.upperBound / 1_000)).font(.caption2.monospacedDigit()).foregroundStyle(style),
            at: CGPoint(x: geometry.trackEnd, y: y),
            anchor: .trailing
        )
    }
}
