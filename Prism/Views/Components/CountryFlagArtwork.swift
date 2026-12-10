import AppKit
import SwiftUI

/// 用代码绘制的特色国旗。
/// 菜单栏、弹窗、详情和设置预览共用同一份绘制，比例与细节完全一致。
enum CountryFlagArtworkStyle: Hashable, Sendable {
    /// 12×9 的像素马赛克，四角削去一格，形成像素画的阶梯边缘。
    case pixel
    /// 印在暖白哑光纸上的国旗贴纸，右下角折起，露出纸背与折痕。
    case foldedSticker
    /// 35mm 暗色胶片底托，上下带镂空齿孔，中间嵌正片国旗画幅。
    case filmFrame
    /// 单层暖白航空票签，保留两侧半圆缺口与票根虚线，直接印制完整国旗。
    case boardingTag
    /// 方形国旗封套搭配探出的黑胶唱片与国家代表色中心标。
    case vinylRecord
    /// 复古显像管电视外壳，内嵌微光扫描线屏幕与右侧旋钮。
    case retroTV
    /// 暖白竖向拍立得相纸，上部嵌微光泽方形旗面，宽底边印制微缩国家代码。
    case polaroid
    /// 逐像素渲染的材质国旗（液态玻璃、景泰蓝、孔版印刷、磨砂亚克力、厚涂油画）。
    case material(CountryFlagMaterial)

    /// 宽高比（宽 / 高）。
    var aspectRatio: CGFloat {
        switch self {
        case .pixel: CGFloat(PixelGrid.columns) / CGFloat(PixelGrid.rows)
        case .foldedSticker: 4.0 / 3.0
        case .filmFrame, .boardingTag: 24.0 / 18.0
        case .vinylRecord, .retroTV: 26.0 / 18.0
        case .polaroid: 16.0 / 18.0
        case .material: 24.0 / 18.0
        }
    }

    /// 在界面视图中保持与菜单栏一致的视觉尺寸比例。
    var displayWidthScale: CGFloat {
        switch self {
        case .boardingTag: 24.0 / 28.0
        case .filmFrame: 24.0 / 26.0
        case .polaroid: 16.0 / 22.0
        default: 1.0
        }
    }
}

enum PixelGrid {
    static let columns = 12
    static let rows = 9

    /// 四个角各削去一格。
    static func isCornerCell(column: Int, row: Int) -> Bool {
        (column == 0 || column == columns - 1) && (row == 0 || row == rows - 1)
    }
}

struct CountryFlagArtworkView: View {
    let countryCode: String
    let style: CountryFlagArtworkStyle
    /// 旗面宽度；高度按样式比例换算。
    let width: CGFloat

    var body: some View {
        let displayWidth = width * style.displayWidthScale
        let height = displayWidth / style.aspectRatio
        if let image = CountryFlagArtworkFactory.image(
            for: countryCode,
            style: style,
            size: NSSize(width: displayWidth, height: height)
        ) {
            Image(nsImage: image)
                .resizable()
                .interpolation(style == .pixel ? .none : .high)
                .accessibilityHidden(true)
                .frame(width: displayWidth, height: height)
        } else {
            Text(CountryFlag.normalizedCode(countryCode) ?? "◎")
                .font(.system(size: height * 0.42, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .frame(width: displayWidth, height: height)
        }
    }
}

@MainActor
enum CountryFlagArtworkFactory {
    private static var paletteCache: [String: [[NSColor]]] = [:]
    private static let neutralPalette = Array(
        repeating: Array(repeating: NSColor(calibratedWhite: 0.62, alpha: 1), count: PixelGrid.columns),
        count: PixelGrid.rows
    )

    /// 生成指定点尺寸的国旗图像；绘制回调按实际显示尺寸重绘，任何尺寸都清晰。
    static func image(for countryCode: String, style: CountryFlagArtworkStyle, size: NSSize) -> NSImage? {
        guard let code = CountryFlag.normalizedCode(countryCode) else { return nil }
        switch style {
        case .pixel:
            // 没有对应素材的地区（如 ZZ）退回中性灰马赛克，仍保留像素轮廓。
            let palette = pixelPalette(for: code) ?? Self.neutralPalette
            let image = NSImage(size: size, flipped: true) { rect in
                drawPixel(palette: palette, in: rect)
                return true
            }
            image.isTemplate = false
            return image
        case .foldedSticker:
            let flag = CountryFlag.gradientImage(for: code) ?? CountryFlag.squareImage(for: code)
            let image = NSImage(size: size, flipped: false) { rect in
                drawFoldedSticker(flag: flag, code: code, in: rect)
                return true
            }
            image.isTemplate = false
            return image
        case .filmFrame, .boardingTag, .vinylRecord, .retroTV, .polaroid:
            let flag = (style == .vinylRecord || style == .polaroid)
                ? (CountryFlag.squareImage(for: code) ?? CountryFlag.gradientImage(for: code))
                : (CountryFlag.gradientImage(for: code) ?? CountryFlag.squareImage(for: code))
            let image = NSImage(size: size, flipped: false) { rect in
                switch style {
                case .filmFrame: drawFilmFrame(flag: flag, code: code, in: rect)
                case .boardingTag: drawBoardingTag(flag: flag, code: code, in: rect)
                case .vinylRecord: drawVinylRecord(flag: flag, code: code, in: rect)
                case .retroTV: drawRetroTV(flag: flag, code: code, in: rect)
                case .polaroid: drawPolaroid(flag: flag, code: code, in: rect)
                case .pixel, .foldedSticker, .material: break
                }
                return true
            }
            image.isTemplate = false
            return image
        case .material(let material):
            let flag = CountryFlag.gradientImage(for: code) ?? CountryFlag.squareImage(for: code)
            let image = NSImage(size: size, flipped: false) { rect in
                drawMaterial(material, flag: flag, code: code, in: rect)
                return true
            }
            image.isTemplate = false
            return image
        }
    }

    /// 菜单栏 18pt 高画布：像素国旗每格 1.5pt（Retina 下正好 3 像素）；拍立得 16×18pt；贴纸/胶片/票签 24×18pt；唱片/电视 26×18pt。
    static func menuBarImage(for countryCode: String, style: CountryFlagArtworkStyle) -> NSImage? {
        let canvas: NSSize = switch style {
        case .polaroid: NSSize(width: 16, height: 18)
        case .pixel: NSSize(width: 18, height: 18)
        case .foldedSticker, .filmFrame, .boardingTag, .material: NSSize(width: 24, height: 18)
        case .vinylRecord, .retroTV: NSSize(width: 26, height: 18)
        }
        let flagSize: NSSize = switch style {
        case .pixel: NSSize(width: 18, height: 13.5)
        case .foldedSticker, .filmFrame, .boardingTag, .vinylRecord, .retroTV, .polaroid, .material: canvas
        }
        guard let flag = image(for: countryCode, style: style, size: flagSize) else { return nil }
        let image = NSImage(size: canvas, flipped: false) { _ in
            NSGraphicsContext.current?.imageInterpolation = style == .pixel ? .none : .high
            flag.draw(
                in: NSRect(
                    x: (canvas.width - flagSize.width) / 2,
                    y: (canvas.height - flagSize.height) / 2,
                    width: flagSize.width,
                    height: flagSize.height
                ),
                from: .zero,
                operation: .sourceOver,
                fraction: 1
            )
            return true
        }
        image.isTemplate = false
        return image
    }

    // MARK: 材质国旗

    /// 按当前上下文的实际像素尺寸取缓存位图；首次出现的尺寸才逐像素渲染一次。
    private static func drawMaterial(_ material: CountryFlagMaterial, flag: NSImage?, code: String, in rect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let device = context.convertToDeviceSpace(rect).standardized
        let pixelWidth = max(1, Int(device.width.rounded()))
        let pixelHeight = max(1, Int(device.height.rounded()))
        guard let bitmap = CountryFlagMaterialCache.shared.image(
            material: material, code: code, pixelWidth: pixelWidth, pixelHeight: pixelHeight,
            render: {
                CountryFlagMaterialRenderer.render(
                    material, flag: flag, seed: code, pixelWidth: pixelWidth, pixelHeight: pixelHeight
                )
            }
        ) else { return }
        context.saveGState()
        context.interpolationQuality = .high
        context.draw(bitmap, in: rect)
        context.restoreGState()
    }

    // MARK: 像素国旗

    /// 把矩形国旗缩小到 12×9 取色；同一国家只取一次。
    static func pixelPalette(for code: String) -> [[NSColor]]? {
        if let cached = paletteCache[code] { return cached }
        guard let source = CountryFlag.gradientImage(for: code) ?? CountryFlag.squareImage(for: code),
              let bitmap = NSBitmapImageRep(
                  bitmapDataPlanes: nil,
                  pixelsWide: PixelGrid.columns,
                  pixelsHigh: PixelGrid.rows,
                  bitsPerSample: 8,
                  samplesPerPixel: 4,
                  hasAlpha: true,
                  isPlanar: false,
                  colorSpaceName: .deviceRGB,
                  bytesPerRow: 0,
                  bitsPerPixel: 0
              ),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        // 高质量缩小相当于对每格区域取平均色，细节（如星星、徽章）会自然融进色块。
        context.imageInterpolation = .high
        source.draw(
            in: NSRect(x: 0, y: 0, width: PixelGrid.columns, height: PixelGrid.rows),
            from: .zero,
            operation: .copy,
            fraction: 1
        )
        context.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()

        var palette: [[NSColor]] = []
        for row in 0..<PixelGrid.rows {
            var line: [NSColor] = []
            for column in 0..<PixelGrid.columns {
                // NSBitmapImageRep 的 y 从上往下，与 palette 的行序一致。
                line.append(bitmap.colorAt(x: column, y: row) ?? .gray)
            }
            palette.append(line)
        }
        paletteCache[code] = palette
        return palette
    }

    private static func drawPixel(palette: [[NSColor]], in rect: NSRect) {
        let cellWidth = rect.width / CGFloat(PixelGrid.columns)
        let cellHeight = rect.height / CGFloat(PixelGrid.rows)
        func cellRect(_ column: Int, _ row: Int) -> NSRect {
            NSRect(
                x: rect.minX + CGFloat(column) * cellWidth,
                y: rect.minY + CGFloat(row) * cellHeight,
                width: cellWidth,
                height: cellHeight
            )
        }
        func isFilled(_ column: Int, _ row: Int) -> Bool {
            column >= 0 && column < PixelGrid.columns && row >= 0 && row < PixelGrid.rows
                && !PixelGrid.isCornerCell(column: column, row: row)
        }

        // 每格边缘对齐到设备像素并关闭抗锯齿，色块之间不会出现发丝缝或格线。
        let context = NSGraphicsContext.current?.cgContext
        let scale = context.map { $0.userSpaceToDeviceSpaceTransform.a } ?? 2
        func snap(_ value: CGFloat) -> CGFloat { (value * abs(scale)).rounded() / abs(scale) }
        context?.saveGState()
        context?.setShouldAntialias(false)
        for row in 0..<PixelGrid.rows {
            let top = snap(rect.minY + CGFloat(row) * cellHeight)
            let bottom = snap(rect.minY + CGFloat(row + 1) * cellHeight)
            for column in 0..<PixelGrid.columns where isFilled(column, row) {
                let left = snap(rect.minX + CGFloat(column) * cellWidth)
                let right = snap(rect.minX + CGFloat(column + 1) * cellWidth)
                (palette[row][column].usingColorSpace(.deviceRGB) ?? .gray).withAlphaComponent(1).setFill()
                NSRect(x: left, y: top, width: right - left, height: bottom - top).fill()
            }
        }
        context?.restoreGState()

        // 沿阶梯外轮廓描一圈细边，白色旗面在浅色菜单栏上也有边界。
        let outline = NSBezierPath()
        for row in 0..<PixelGrid.rows {
            for column in 0..<PixelGrid.columns where isFilled(column, row) {
                let cell = cellRect(column, row)
                if !isFilled(column, row - 1) {
                    outline.move(to: NSPoint(x: cell.minX, y: cell.minY))
                    outline.line(to: NSPoint(x: cell.maxX, y: cell.minY))
                }
                if !isFilled(column, row + 1) {
                    outline.move(to: NSPoint(x: cell.minX, y: cell.maxY))
                    outline.line(to: NSPoint(x: cell.maxX, y: cell.maxY))
                }
                if !isFilled(column - 1, row) {
                    outline.move(to: NSPoint(x: cell.minX, y: cell.minY))
                    outline.line(to: NSPoint(x: cell.minX, y: cell.maxY))
                }
                if !isFilled(column + 1, row) {
                    outline.move(to: NSPoint(x: cell.maxX, y: cell.minY))
                    outline.line(to: NSPoint(x: cell.maxX, y: cell.maxY))
                }
            }
        }
        NSColor.black.withAlphaComponent(0.28).setStroke()
        outline.lineWidth = max(0.5, min(cellWidth, cellHeight) * 0.18)
        outline.stroke()
    }

    // MARK: 折角贴纸

    /// 纸张配色：正面是偏暖的米白，背面略深略黄，像普通铜版纸的反面。
    private enum Paper {
        static let face = NSColor(calibratedRed: 0.985, green: 0.968, blue: 0.93, alpha: 1)
        static let backLight = NSColor(calibratedRed: 0.95, green: 0.925, blue: 0.87, alpha: 1)
        static let backDark = NSColor(calibratedRed: 0.84, green: 0.80, blue: 0.72, alpha: 1)
        static let edge = NSColor(calibratedRed: 0.55, green: 0.49, blue: 0.40, alpha: 0.35)
    }

    /// 贴纸外形：右下角沿折痕剪掉一个三角。
    static func stickerOutline(_ rect: NSRect, radius: CGFloat, fold: CGFloat) -> NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: rect.minX + radius, y: rect.minY))
        path.line(to: NSPoint(x: rect.maxX - fold, y: rect.minY))
        path.line(to: NSPoint(x: rect.maxX, y: rect.minY + fold))
        path.line(to: NSPoint(x: rect.maxX, y: rect.maxY - radius))
        path.appendArc(withCenter: NSPoint(x: rect.maxX - radius, y: rect.maxY - radius), radius: radius, startAngle: 0, endAngle: 90)
        path.line(to: NSPoint(x: rect.minX + radius, y: rect.maxY))
        path.appendArc(withCenter: NSPoint(x: rect.minX + radius, y: rect.maxY - radius), radius: radius, startAngle: 90, endAngle: 180)
        path.line(to: NSPoint(x: rect.minX, y: rect.minY + radius))
        path.appendArc(withCenter: NSPoint(x: rect.minX + radius, y: rect.minY + radius), radius: radius, startAngle: 180, endAngle: 270)
        path.close()
        return path
    }

    private static func drawFoldedSticker(flag: NSImage?, code: String, in rect: NSRect) {
        let s = rect.height
        // 下方多留一点给投影，左右留出贴纸外缘。
        let body = NSRect(
            x: rect.minX + s * 0.05,
            y: rect.minY + s * 0.1,
            width: rect.width - s * 0.1,
            height: s * 0.82
        )
        let radius = s * 0.06
        let fold = min(body.width, body.height) * 0.36
        let paper = stickerOutline(body, radius: radius, fold: fold)

        // 1. 纸张投影：柔和、偏下，像贴在桌面上。
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(calibratedRed: 0.25, green: 0.2, blue: 0.12, alpha: 0.28)
        shadow.shadowBlurRadius = s * 0.05
        shadow.shadowOffset = NSSize(width: 0, height: -s * 0.03)
        shadow.set()
        Paper.face.setFill()
        paper.fill()
        NSGraphicsContext.restoreGraphicsState()

        // 2. 旗面：以正片叠底印在纸上，白色部分就是纸色，看起来是印刷而不是贴图。
        let margin = s * 0.075
        let printRect = body.insetBy(dx: margin, dy: margin)
        let printArea = stickerOutline(printRect, radius: radius * 0.5, fold: max(0, fold - margin * 1.4))
        NSGraphicsContext.saveGraphicsState()
        printArea.addClip()
        if let flag {
            NSGraphicsContext.current?.imageInterpolation = .high
            flag.draw(in: printRect, from: .zero, operation: .multiply, fraction: 0.94)
        } else {
            NSColor(calibratedWhite: 0.6, alpha: 1).setFill()
            printRect.fill(using: .multiply)
            let text = NSAttributedString(string: code, attributes: [
                .font: NSFont.systemFont(ofSize: s * 0.36, weight: .bold),
                .foregroundColor: Paper.face
            ])
            let size = text.size()
            text.draw(at: NSPoint(x: printRect.midX - size.width / 2, y: printRect.midY - size.height / 2))
        }
        NSGraphicsContext.restoreGraphicsState()

        // 3. 纸纹：固定种子的细小明暗点，同一国家每次都一样；尺寸较小时自动稀疏。
        NSGraphicsContext.saveGraphicsState()
        paper.addClip()
        drawGrain(in: body, seed: code, scale: s)
        // 纸面左上受光、右下略暗的哑光渐变，没有高光。
        NSGradient(colors: [
            NSColor.white.withAlphaComponent(0.10),
            NSColor(calibratedRed: 0.4, green: 0.32, blue: 0.2, alpha: 0.06)
        ])?.draw(in: body, angle: -35)
        NSGraphicsContext.restoreGraphicsState()

        // 4. 折痕附近的阴影：翻起的纸角在正面投下一道柔和的影子。
        let creaseStart = NSPoint(x: body.maxX - fold, y: body.minY)
        let creaseEnd = NSPoint(x: body.maxX, y: body.minY + fold)
        NSGraphicsContext.saveGraphicsState()
        paper.addClip()
        let shade = NSBezierPath()
        let depth = fold * 0.42
        shade.move(to: creaseStart)
        shade.line(to: creaseEnd)
        shade.line(to: NSPoint(x: creaseEnd.x - depth, y: creaseEnd.y))
        shade.line(to: NSPoint(x: creaseStart.x, y: creaseStart.y + depth))
        shade.close()
        shade.addClip()
        NSGradient(colors: [
            NSColor(calibratedRed: 0.3, green: 0.24, blue: 0.14, alpha: 0.26),
            NSColor(calibratedRed: 0.3, green: 0.24, blue: 0.14, alpha: 0)
        ])?.draw(
            from: NSPoint(x: (creaseStart.x + creaseEnd.x) / 2, y: (creaseStart.y + creaseEnd.y) / 2),
            to: NSPoint(x: (creaseStart.x + creaseEnd.x) / 2 - depth * 0.7, y: (creaseStart.y + creaseEnd.y) / 2 + depth * 0.7),
            options: []
        )
        NSGraphicsContext.restoreGraphicsState()

        // 5. 翻起的纸角：剪掉的那块沿折痕翻到正面，边缘略带弧度，露出纸背。
        let tip = NSPoint(x: body.maxX - fold * 0.86, y: body.minY + fold * 0.86)
        let flap = NSBezierPath()
        flap.move(to: creaseStart)
        flap.curve(
            to: tip,
            controlPoint1: NSPoint(x: creaseStart.x - fold * 0.04, y: creaseStart.y + fold * 0.42),
            controlPoint2: NSPoint(x: tip.x - fold * 0.02, y: tip.y - fold * 0.18)
        )
        flap.curve(
            to: creaseEnd,
            controlPoint1: NSPoint(x: tip.x + fold * 0.18, y: tip.y + fold * 0.02),
            controlPoint2: NSPoint(x: creaseEnd.x - fold * 0.42, y: creaseEnd.y + fold * 0.04)
        )
        flap.close()
        NSGraphicsContext.saveGraphicsState()
        let flapShadow = NSShadow()
        flapShadow.shadowColor = NSColor(calibratedRed: 0.25, green: 0.2, blue: 0.12, alpha: 0.3)
        flapShadow.shadowBlurRadius = s * 0.035
        flapShadow.shadowOffset = NSSize(width: -s * 0.015, height: s * 0.01)
        flapShadow.set()
        Paper.backLight.setFill()
        flap.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.saveGraphicsState()
        flap.addClip()
        // 纸背从折痕处较亮，往尖角方向逐渐变暗，模拟纸张的弯曲。
        NSGradient(colors: [Paper.backLight, Paper.backDark])?.draw(
            from: NSPoint(x: (creaseStart.x + creaseEnd.x) / 2, y: (creaseStart.y + creaseEnd.y) / 2),
            to: tip,
            options: []
        )
        drawGrain(in: flap.bounds, seed: code + "-back", scale: s)
        NSGraphicsContext.restoreGraphicsState()

        // 6. 折痕：一条很细的亮线，再加纸张外缘的暖灰细边。
        let crease = NSBezierPath()
        crease.move(to: creaseStart)
        crease.line(to: creaseEnd)
        NSColor.white.withAlphaComponent(0.7).setStroke()
        crease.lineWidth = max(0.4, s * 0.012)
        crease.stroke()

        Paper.edge.setStroke()
        paper.lineWidth = max(0.4, s * 0.012)
        paper.stroke()
        flap.lineWidth = max(0.4, s * 0.01)
        flap.stroke()
    }

    /// 细小的纸纹噪点：固定种子，保证菜单栏刷新时纹理不闪烁。
    private static func drawGrain(in rect: NSRect, seed: String, scale: CGFloat) {
        guard scale >= 14 else { return }
        var state = seed.unicodeScalars.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1.value)) &* 1099511628211 }
        func next() -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((state >> 33) & 0xFFFF) / CGFloat(0xFFFF)
        }
        let count = min(700, Int(rect.width * rect.height * 0.28))
        let dot = max(0.35, scale * 0.012)
        for _ in 0..<count {
            let x = rect.minX + next() * rect.width
            let y = rect.minY + next() * rect.height
            let dark = next() < 0.55
            (dark
                ? NSColor(calibratedRed: 0.35, green: 0.28, blue: 0.18, alpha: 0.035 + next() * 0.04)
                : NSColor.white.withAlphaComponent(0.05 + next() * 0.06)
            ).setFill()
            NSRect(x: x, y: y, width: dot, height: dot).fill()
        }
    }

    // MARK: 胶片画幅

    private static func drawFilmFrame(flag: NSImage?, code: String, in rect: NSRect) {
        let sx = rect.width / 24
        let sy = rect.height / 18
        let s = min(sx, sy)
        func ptRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
            NSRect(x: rect.minX + x * sx, y: rect.minY + y * sy, width: w * sx, height: h * sy)
        }

        let outerRect = ptRect(1.2, 1.9, 21.6, 14.2)
        let outerRadius = 1.3 * s
        let holeRadius = 0.35 * s
        let holeXs: [CGFloat] = [2.7, 6.875, 11.05, 15.225, 19.4]
        var sprocketPaths: [NSBezierPath] = []
        let bodyPath = NSBezierPath(roundedRect: outerRect, xRadius: outerRadius, yRadius: outerRadius)
        for hx in holeXs {
            for hy in [2.65, 14.15] as [CGFloat] {
                let hole = NSBezierPath(
                    roundedRect: ptRect(hx, hy, 1.9, 1.2),
                    xRadius: holeRadius,
                    yRadius: holeRadius
                )
                sprocketPaths.append(hole)
                bodyPath.append(hole)
            }
        }
        bodyPath.windingRule = .evenOdd

        // 1. 镂空齿孔的暗色哑光胶片底托。
        NSGraphicsContext.saveGraphicsState()
        bodyPath.addClip()
        NSGradient(colors: [
            NSColor(calibratedRed: 0.153, green: 0.161, blue: 0.188, alpha: 1),
            NSColor(calibratedRed: 0.086, green: 0.090, blue: 0.106, alpha: 1)
        ])?.draw(
            from: NSPoint(x: outerRect.midX, y: outerRect.maxY),
            to: NSPoint(x: outerRect.midX, y: outerRect.minY),
            options: []
        )
        NSGraphicsContext.restoreGraphicsState()

        // 2. 齿孔与片基外缘细描边，在深浅菜单栏上都保持清晰边界。
        NSColor.white.withAlphaComponent(0.22).setStroke()
        let holeStrokeWidth = max(0.3, 0.3 * s)
        for hole in sprocketPaths {
            hole.lineWidth = holeStrokeWidth
            hole.stroke()
        }
        let outerOutline = NSBezierPath(roundedRect: outerRect, xRadius: outerRadius, yRadius: outerRadius)
        NSColor.white.withAlphaComponent(0.18).setStroke()
        outerOutline.lineWidth = max(0.4, 0.4 * s)
        outerOutline.stroke()

        // 3. 中央正片画幅：等比裁切满铺（xMidYMid slice），保持圆形徽记不变形。
        let windowRect = ptRect(2.65, 4.55, 18.7, 8.9)
        let windowPath = NSBezierPath(roundedRect: windowRect, xRadius: 0.6 * s, yRadius: 0.6 * s)
        NSGraphicsContext.saveGraphicsState()
        windowPath.addClip()
        drawAspectFilledFlag(flag, code: code, in: windowRect)
        NSGradient(colors: [
            NSColor.white.withAlphaComponent(0.16),
            NSColor.white.withAlphaComponent(0)
        ])?.draw(
            from: NSPoint(x: windowRect.minX, y: windowRect.maxY),
            to: NSPoint(x: windowRect.maxX, y: windowRect.minY),
            options: []
        )
        NSGraphicsContext.restoreGraphicsState()

        NSColor.black.withAlphaComponent(0.45).setStroke()
        windowPath.lineWidth = max(0.35, 0.35 * s)
        windowPath.stroke()
    }

    // MARK: 通用等比裁切满铺与缺省回退

    private static func drawAspectFilledFlag(_ flag: NSImage?, code: String, in targetRect: NSRect) {
        if let flag, flag.size.width > 0, flag.size.height > 0 {
            let scale = max(targetRect.width / flag.size.width, targetRect.height / flag.size.height)
            let drawSize = NSSize(width: flag.size.width * scale, height: flag.size.height * scale)
            let drawRect = NSRect(
                x: targetRect.midX - drawSize.width / 2,
                y: targetRect.midY - drawSize.height / 2,
                width: drawSize.width,
                height: drawSize.height
            )
            NSGraphicsContext.current?.imageInterpolation = .high
            flag.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1)
        } else {
            NSColor(calibratedWhite: 0.42, alpha: 1).setFill()
            targetRect.fill()
            let text = NSAttributedString(string: code, attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: targetRect.height * 0.56, weight: .bold),
                .foregroundColor: NSColor.white
            ])
            let textSize = text.size()
            text.draw(at: NSPoint(
                x: targetRect.midX - textSize.width / 2,
                y: targetRect.midY - textSize.height / 2
            ))
        }
    }

    // MARK: 单层航空票签

    private static func drawBoardingTag(flag: NSImage?, code: String, in rect: NSRect) {
        let sx = rect.width / 24
        let sy = rect.height / 18
        let s = min(sx, sy)
        func pt(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
            NSPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        func ptRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
            NSRect(x: rect.minX + x * sx, y: rect.minY + y * sy, width: w * sx, height: h * sy)
        }

        // 外层票面：暖白底托 + 左右居中半圆齿孔缺口。
        let outerRect = ptRect(1.0, 2.5, 22.0, 13.0)
        let r = 2.2 * s
        let notchR = 1.3 * s
        let notchY = rect.minY + 9.0 * sy
        let outerPath = NSBezierPath()
        outerPath.move(to: NSPoint(x: outerRect.minX + r, y: outerRect.minY))
        outerPath.line(to: NSPoint(x: outerRect.maxX - r, y: outerRect.minY))
        outerPath.appendArc(
            withCenter: NSPoint(x: outerRect.maxX - r, y: outerRect.minY + r),
            radius: r, startAngle: 270, endAngle: 360, clockwise: false
        )
        outerPath.line(to: NSPoint(x: outerRect.maxX, y: notchY - notchR))
        outerPath.appendArc(
            withCenter: NSPoint(x: outerRect.maxX, y: notchY),
            radius: notchR, startAngle: 270, endAngle: 90, clockwise: true
        )
        outerPath.line(to: NSPoint(x: outerRect.maxX, y: outerRect.maxY - r))
        outerPath.appendArc(
            withCenter: NSPoint(x: outerRect.maxX - r, y: outerRect.maxY - r),
            radius: r, startAngle: 0, endAngle: 90, clockwise: false
        )
        outerPath.line(to: NSPoint(x: outerRect.minX + r, y: outerRect.maxY))
        outerPath.appendArc(
            withCenter: NSPoint(x: outerRect.minX + r, y: outerRect.maxY - r),
            radius: r, startAngle: 90, endAngle: 180, clockwise: false
        )
        outerPath.line(to: NSPoint(x: outerRect.minX, y: notchY + notchR))
        outerPath.appendArc(
            withCenter: NSPoint(x: outerRect.minX, y: notchY),
            radius: notchR, startAngle: 90, endAngle: 270, clockwise: true
        )
        outerPath.line(to: NSPoint(x: outerRect.minX, y: outerRect.minY + r))
        outerPath.appendArc(
            withCenter: NSPoint(x: outerRect.minX + r, y: outerRect.minY + r),
            radius: r, startAngle: 180, endAngle: 270, clockwise: false
        )
        outerPath.close()

        NSColor(calibratedRed: 0.973, green: 0.965, blue: 0.941, alpha: 1).setFill()
        outerPath.fill()

        // 内层单层旗面：沿齿孔保持等距纸边，右侧压一条轻盈票根虚线。
        let innerRect = ptRect(1.75, 3.25, 20.5, 11.5)
        let innerR = 1.5 * s
        let innerNotchR = 2.05 * s
        let theta = acos(0.75 / 2.05) * 180 / .pi
        let innerPath = NSBezierPath()
        innerPath.move(to: NSPoint(x: innerRect.minX + innerR, y: innerRect.minY))
        innerPath.line(to: NSPoint(x: innerRect.maxX - innerR, y: innerRect.minY))
        innerPath.appendArc(
            withCenter: NSPoint(x: innerRect.maxX - innerR, y: innerRect.minY + innerR),
            radius: innerR, startAngle: 270, endAngle: 360, clockwise: false
        )
        innerPath.appendArc(
            withCenter: NSPoint(x: outerRect.maxX, y: notchY),
            radius: innerNotchR, startAngle: 180 + theta, endAngle: 180 - theta, clockwise: true
        )
        innerPath.line(to: NSPoint(x: innerRect.maxX, y: innerRect.maxY - innerR))
        innerPath.appendArc(
            withCenter: NSPoint(x: innerRect.maxX - innerR, y: innerRect.maxY - innerR),
            radius: innerR, startAngle: 0, endAngle: 90, clockwise: false
        )
        innerPath.line(to: NSPoint(x: innerRect.minX + innerR, y: innerRect.maxY))
        innerPath.appendArc(
            withCenter: NSPoint(x: innerRect.minX + innerR, y: innerRect.maxY - innerR),
            radius: innerR, startAngle: 90, endAngle: 180, clockwise: false
        )
        innerPath.appendArc(
            withCenter: NSPoint(x: outerRect.minX, y: notchY),
            radius: innerNotchR, startAngle: theta, endAngle: -theta, clockwise: true
        )
        innerPath.line(to: NSPoint(x: innerRect.minX, y: innerRect.minY + innerR))
        innerPath.appendArc(
            withCenter: NSPoint(x: innerRect.minX + innerR, y: innerRect.minY + innerR),
            radius: innerR, startAngle: 180, endAngle: 270, clockwise: false
        )
        innerPath.close()

        NSGraphicsContext.saveGraphicsState()
        innerPath.addClip()
        drawAspectFilledFlag(flag, code: code, in: innerRect)
        let stubPattern: [CGFloat] = [0.8 * s, 0.8 * s]
        let stubLine = NSBezierPath()
        stubLine.move(to: pt(18.25, 3.3))
        stubLine.line(to: pt(18.25, 14.7))
        stubLine.setLineDash(stubPattern, count: 2, phase: 0)
        NSColor.white.withAlphaComponent(0.50).setStroke()
        stubLine.lineWidth = max(0.4, 0.45 * s)
        stubLine.stroke()
        NSColor.black.withAlphaComponent(0.24).setStroke()
        stubLine.lineWidth = max(0.3, 0.35 * s)
        stubLine.stroke()
        NSGraphicsContext.restoreGraphicsState()

        NSColor.black.withAlphaComponent(0.12).setStroke()
        innerPath.lineWidth = max(0.3, 0.3 * s)
        innerPath.stroke()

        NSColor(calibratedRed: 0.698, green: 0.714, blue: 0.686, alpha: 1).setStroke()
        outerPath.lineWidth = max(0.45, 0.5 * s)
        outerPath.stroke()
    }

    // MARK: 黑胶唱片

    private static func drawVinylRecord(flag: NSImage?, code: String, in rect: NSRect) {
        let sx = rect.width / 26
        let sy = rect.height / 18
        let s = min(sx, sy)
        func pt(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
            NSPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        func ptRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
            NSRect(x: rect.minX + x * sx, y: rect.minY + y * sy, width: w * sx, height: h * sy)
        }

        // 1. 右侧探出的黑胶唱片与中心镂空轴孔。
        let discCenter = pt(16.8, 9.0)
        let outerR = 7.0 * s
        let spindleR = 0.58 * s
        let discRect = NSRect(x: discCenter.x - outerR, y: discCenter.y - outerR, width: outerR * 2, height: outerR * 2)
        let spindleRect = NSRect(x: discCenter.x - spindleR, y: discCenter.y - spindleR, width: spindleR * 2, height: spindleR * 2)
        let discPath = NSBezierPath(ovalIn: discRect)
        discPath.append(NSBezierPath(ovalIn: spindleRect))
        discPath.windingRule = .evenOdd

        NSGraphicsContext.saveGraphicsState()
        discPath.addClip()
        NSColor(calibratedRed: 0.090, green: 0.094, blue: 0.110, alpha: 1).setFill()
        discRect.fill()

        // 两条对称的斜向唱片反光带。
        NSColor.white.withAlphaComponent(0.14).setFill()
        for points in [
            [discCenter, pt(21.8, 14.0), pt(23.2, 11.9)],
            [discCenter, pt(11.8, 4.0), pt(10.4, 6.1)]
        ] {
            let wedge = NSBezierPath()
            wedge.move(to: points[0])
            wedge.line(to: points[1])
            wedge.line(to: points[2])
            wedge.close()
            wedge.fill()
        }

        // 同心音轨细纹。
        NSColor.white.withAlphaComponent(0.11).setStroke()
        for grooveR in [5.9, 4.9, 3.9] as [CGFloat] {
            let r = grooveR * s
            let groove = NSBezierPath(ovalIn: NSRect(x: discCenter.x - r, y: discCenter.y - r, width: r * 2, height: r * 2))
            groove.lineWidth = max(0.28, 0.3 * s)
            groove.stroke()
        }

        // 封套投影压在黑胶左侧。
        NSColor.black.withAlphaComponent(0.28).setFill()
        ptRect(14.8, 2.3, 2.2, 13.4).fill()
        NSGraphicsContext.restoreGraphicsState()

        let outerDiscRing = NSBezierPath(ovalIn: discRect)
        NSColor.white.withAlphaComponent(0.20).setStroke()
        outerDiscRing.lineWidth = max(0.35, 0.38 * s)
        outerDiscRing.stroke()

        // 唱片中心国旗主色标签。
        let labelR = 2.45 * s
        let labelRect = NSRect(x: discCenter.x - labelR, y: discCenter.y - labelR, width: labelR * 2, height: labelR * 2)
        let labelPath = NSBezierPath(ovalIn: labelRect)
        labelPath.append(NSBezierPath(ovalIn: spindleRect))
        labelPath.windingRule = .evenOdd
        CountryCodeBadgeImageFactory.primaryAccentColor(for: code).setFill()
        labelPath.fill()

        let labelRing = NSBezierPath(ovalIn: labelRect)
        NSColor.white.withAlphaComponent(0.35).setStroke()
        labelRing.lineWidth = max(0.28, 0.3 * s)
        labelRing.stroke()

        let spindleRing = NSBezierPath(ovalIn: spindleRect)
        NSColor.white.withAlphaComponent(0.40).setStroke()
        spindleRing.lineWidth = max(0.25, 0.25 * s)
        spindleRing.stroke()

        // 2. 左侧 1:1 专辑封套印制国旗。
        let sleeveRect = ptRect(1.8, 2.0, 14.0, 14.0)
        let sleevePath = NSBezierPath(roundedRect: sleeveRect, xRadius: 1.2 * s, yRadius: 1.2 * s)
        NSGraphicsContext.saveGraphicsState()
        sleevePath.addClip()
        drawAspectFilledFlag(flag, code: code, in: sleeveRect)
        NSGradient(colors: [
            NSColor.white.withAlphaComponent(0.18),
            NSColor.white.withAlphaComponent(0)
        ])?.draw(
            from: NSPoint(x: sleeveRect.minX, y: sleeveRect.maxY),
            to: NSPoint(x: sleeveRect.maxX, y: sleeveRect.minY),
            options: []
        )
        NSGraphicsContext.restoreGraphicsState()

        let insetPath = NSBezierPath(
            roundedRect: sleeveRect.insetBy(dx: 0.3 * s, dy: 0.3 * s),
            xRadius: 0.95 * s,
            yRadius: 0.95 * s
        )
        NSColor.white.withAlphaComponent(0.25).setStroke()
        insetPath.lineWidth = max(0.28, 0.3 * s)
        insetPath.stroke()

        NSColor.black.withAlphaComponent(0.35).setStroke()
        sleevePath.lineWidth = max(0.4, 0.45 * s)
        sleevePath.stroke()
    }

    // MARK: 显像管电视

    private static func drawRetroTV(flag: NSImage?, code: String, in rect: NSRect) {
        let sx = rect.width / 26
        let sy = rect.height / 18
        let s = min(sx, sy)
        func pt(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
            NSPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        func ptRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
            NSRect(x: rect.minX + x * sx, y: rect.minY + y * sy, width: w * sx, height: h * sy)
        }

        // 1. 底座支脚与米灰外壳。
        NSColor(calibratedRed: 0.227, green: 0.243, blue: 0.278, alpha: 1).setFill()
        for footX in [5.0, 18.6] as [CGFloat] {
            NSBezierPath(roundedRect: ptRect(footX, 1.3, 2.4, 1.1), xRadius: 0.4 * s, yRadius: 0.4 * s).fill()
        }

        let cabinetRect = ptRect(2.0, 2.1, 22.0, 14.5)
        let cabinetPath = NSBezierPath(roundedRect: cabinetRect, xRadius: 2.3 * s, yRadius: 2.3 * s)
        NSGraphicsContext.saveGraphicsState()
        cabinetPath.addClip()
        NSGradient(colors: [
            NSColor(calibratedRed: 0.937, green: 0.925, blue: 0.894, alpha: 1),
            NSColor(calibratedRed: 0.831, green: 0.812, blue: 0.761, alpha: 1)
        ])?.draw(
            from: NSPoint(x: cabinetRect.midX, y: cabinetRect.maxY),
            to: NSPoint(x: cabinetRect.midX, y: cabinetRect.minY),
            options: []
        )
        NSGraphicsContext.restoreGraphicsState()
        NSColor(calibratedRed: 0.216, green: 0.196, blue: 0.165, alpha: 0.48).setStroke()
        cabinetPath.lineWidth = max(0.45, 0.5 * s)
        cabinetPath.stroke()

        // 2. 深色显像管边框与 CRT 屏幕。
        let bezelPath = NSBezierPath(roundedRect: ptRect(3.2, 3.3, 15.3, 12.1), xRadius: 1.8 * s, yRadius: 1.8 * s)
        NSColor(calibratedRed: 0.137, green: 0.149, blue: 0.180, alpha: 1).setFill()
        bezelPath.fill()

        let screenRect = ptRect(3.85, 3.95, 14.0, 10.8)
        let screenPath = NSBezierPath(roundedRect: screenRect, xRadius: 1.35 * s, yRadius: 1.35 * s)
        NSGraphicsContext.saveGraphicsState()
        screenPath.addClip()
        drawAspectFilledFlag(flag, code: code, in: screenRect)

        NSColor.black.withAlphaComponent(0.12).setFill()
        let scanStep = 1.2 * sy
        var scanY = screenRect.minY + 0.4 * sy
        while scanY < screenRect.maxY {
            NSRect(x: screenRect.minX, y: scanY, width: screenRect.width, height: 0.4 * sy).fill()
            scanY += scanStep
        }

        NSGradient(colors: [
            NSColor.white.withAlphaComponent(0.22),
            NSColor.white.withAlphaComponent(0)
        ])?.draw(
            from: NSPoint(x: screenRect.minX, y: screenRect.maxY),
            to: NSPoint(x: screenRect.maxX, y: screenRect.minY),
            options: []
        )
        NSGraphicsContext.restoreGraphicsState()

        NSColor.black.withAlphaComponent(0.35).setStroke()
        screenPath.lineWidth = max(0.32, 0.35 * s)
        screenPath.stroke()

        // 3. 右侧旋钮、扬声器栅格与电源指示灯。
        let dialR = 1.2 * s
        let dials: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (21.1, 12.9, 21.85, 13.6),
            (21.1, 9.7, 20.4, 10.4)
        ]
        for (cx, cy, tx, ty) in dials {
            let center = pt(cx, cy)
            let dial = NSBezierPath(ovalIn: NSRect(x: center.x - dialR, y: center.y - dialR, width: dialR * 2, height: dialR * 2))
            NSColor(calibratedRed: 0.294, green: 0.314, blue: 0.357, alpha: 1).setFill()
            dial.fill()
            NSColor.black.withAlphaComponent(0.35).setStroke()
            dial.lineWidth = max(0.28, 0.3 * s)
            dial.stroke()

            let tick = NSBezierPath()
            tick.move(to: center)
            tick.line(to: pt(tx, ty))
            tick.lineCapStyle = .round
            NSColor.white.withAlphaComponent(0.75).setStroke()
            tick.lineWidth = max(0.3, 0.35 * s)
            tick.stroke()
        }

        NSColor(calibratedRed: 0.235, green: 0.216, blue: 0.188, alpha: 0.45).setStroke()
        for slitY in [6.8, 5.8, 4.8] as [CGFloat] {
            let slit = NSBezierPath()
            slit.move(to: pt(19.9, slitY))
            slit.line(to: pt(22.3, slitY))
            slit.lineCapStyle = .round
            slit.lineWidth = max(0.4, 0.45 * s)
            slit.stroke()
        }

        let ledCenter = pt(21.1, 3.6)
        let ledR = 0.45 * s
        NSColor(calibratedRed: 0.204, green: 0.780, blue: 0.349, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: ledCenter.x - ledR, y: ledCenter.y - ledR, width: ledR * 2, height: ledR * 2)).fill()
    }

    // MARK: 拍立得相纸

    private static func drawPolaroid(flag: NSImage?, code: String, in rect: NSRect) {
        let sx = rect.width / 16
        let sy = rect.height / 18
        let s = min(sx, sy)
        func ptRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
            NSRect(x: rect.minX + x * sx, y: rect.minY + y * sy, width: w * sx, height: h * sy)
        }

        // 1. 暖白哑光相纸卡片与柔和底影。
        let cardRect = ptRect(1.0, 1.0, 14.0, 16.0)
        let cardRadius = 1.15 * s
        let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: cardRadius, yRadius: cardRadius)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(calibratedRed: 0.16, green: 0.13, blue: 0.09, alpha: 0.24)
        shadow.shadowBlurRadius = 0.55 * s
        shadow.shadowOffset = NSSize(width: 0, height: -0.35 * s)
        shadow.set()
        NSColor(calibratedRed: 0.980, green: 0.973, blue: 0.953, alpha: 1).setFill()
        cardPath.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        cardPath.addClip()
        NSGradient(colors: [
            NSColor(calibratedRed: 0.990, green: 0.985, blue: 0.968, alpha: 1),
            NSColor(calibratedRed: 0.945, green: 0.929, blue: 0.894, alpha: 1)
        ])?.draw(
            from: NSPoint(x: cardRect.midX, y: cardRect.maxY),
            to: NSPoint(x: cardRect.midX, y: cardRect.minY),
            options: []
        )
        NSGraphicsContext.restoreGraphicsState()

        // 2. 上部微光泽方形国旗相片窗。
        let photoRect = ptRect(2.2, 6.2, 11.6, 9.6)
        let photoPath = NSBezierPath(roundedRect: photoRect, xRadius: 0.65 * s, yRadius: 0.65 * s)
        NSGraphicsContext.saveGraphicsState()
        photoPath.addClip()
        drawAspectFilledFlag(flag, code: code, in: photoRect)
        NSGradient(colors: [
            NSColor.white.withAlphaComponent(0.18),
            NSColor.white.withAlphaComponent(0)
        ])?.draw(
            from: NSPoint(x: photoRect.minX, y: photoRect.maxY),
            to: NSPoint(x: photoRect.maxX, y: photoRect.minY),
            options: []
        )
        NSGraphicsContext.restoreGraphicsState()

        NSColor.black.withAlphaComponent(0.24).setStroke()
        photoPath.lineWidth = max(0.35, 0.38 * s)
        photoPath.stroke()

        // 3. 经典宽下巴留白上的微缩国家代码。
        let label = NSAttributedString(string: code, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 4.2 * s, weight: .heavy),
            .foregroundColor: NSColor(calibratedRed: 0.20, green: 0.19, blue: 0.17, alpha: 0.96),
            .kern: 0.35 * s
        ])
        let textSize = label.size()
        label.draw(at: NSPoint(
            x: cardRect.midX - textSize.width / 2,
            y: rect.minY + 3.6 * sy - textSize.height / 2
        ))

        // 4. 外缘暖灰细描边，保证在浅色菜单栏上仍有清晰轮廓。
        NSColor(calibratedRed: 0.35, green: 0.31, blue: 0.26, alpha: 0.44).setStroke()
        cardPath.lineWidth = max(0.45, 0.5 * s)
        cardPath.stroke()
    }
}

/// 材质国旗的位图缓存：键为材质、国家与像素尺寸，超过上限时整体清空。
final class CountryFlagMaterialCache: @unchecked Sendable {
    static let shared = CountryFlagMaterialCache()

    private let lock = NSLock()
    private var images: [String: CGImage] = [:]
    private let limit = 160

    func image(
        material: CountryFlagMaterial,
        code: String,
        pixelWidth: Int,
        pixelHeight: Int,
        render: () -> CGImage?
    ) -> CGImage? {
        let key = "\(material.rawValue)/\(code)/\(pixelWidth)x\(pixelHeight)"
        lock.lock()
        if let cached = images[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()
        guard let rendered = render() else { return nil }
        lock.lock()
        if images.count >= limit { images.removeAll(keepingCapacity: true) }
        images[key] = rendered
        lock.unlock()
        return rendered
    }
}
