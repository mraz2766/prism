import AppKit
import SwiftUI

enum CountryCodeBadgeStyle: Sendable {
    case colorBand
    case stamp

    var size: NSSize {
        switch self {
        case .colorBand, .stamp: NSSize(width: 24, height: 18)
        }
    }

    /// 在界面视图中按原生宽度与 28pt 基准等比显示。
    var displayWidthScale: CGFloat {
        size.width / 28
    }
}

/// 托盘、设置预览和详情共用一份矢量绘制，尺寸变化只做等比缩放。
struct CountryCodeBadgeView: View {
    let countryCode: String
    let style: CountryCodeBadgeStyle
    var width: CGFloat = 28
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let displayWidth = width * style.displayWidthScale
        let height = displayWidth * style.size.height / style.size.width
        if let image = CountryCodeBadgeImageFactory.image(
            for: countryCode, style: style, dark: colorScheme == .dark
        ) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: displayWidth, height: height)
        } else {
            Text("◎")
                .frame(width: displayWidth, height: height)
        }
    }
}

@MainActor
enum CountryCodeBadgeImageFactory {
    private static var paletteCache: [String: [NSColor]] = [:]

    static func image(for countryCode: String, style: CountryCodeBadgeStyle, dark: Bool) -> NSImage? {
        image(for: countryCode, style: style, appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
    }

    static func image(for countryCode: String, style: CountryCodeBadgeStyle, appearance: NSAppearance?) -> NSImage? {
        guard let code = CountryFlag.normalizedCode(countryCode) else { return nil }
        let colors = style == .colorBand ? palette(for: code) : []
        let canvasSize = style.size
        let image = NSImage(size: canvasSize, flipped: false) { _ in
            let resolvedAppearance = appearance ?? NSAppearance.currentDrawing()
            let dark = resolvedAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let ink = style == .stamp && dark ? NSColor.white : NSColor(calibratedWhite: 0.12, alpha: 1)
            // 印章端正放置，只为粗描边留出半个线宽，避免在 18pt 高的托盘里切边。
            let rect = style == .stamp
                ? NSRect(x: 1.5, y: 2.75, width: 21.0, height: 12.5)
                : NSRect(x: 1.0, y: 2.5, width: 22.0, height: 13.0)
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            let radius: CGFloat = style == .stamp ? 2.2 : 3.5
            let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
            if style == .colorBand {
                // 固定采用浅色预览的浅灰底，避免半透明填充在菜单栏壁纸上变色。
                NSColor(calibratedWhite: 0.95, alpha: 1).setFill()
                path.fill()
                NSColor(calibratedWhite: 0.78, alpha: 1).setStroke()
                path.lineWidth = 0.5
                path.stroke()
                NSGraphicsContext.saveGraphicsState()
                path.addClip()
                for (index, color) in colors.enumerated() {
                    color.setFill()
                    NSRect(
                        x: rect.minX + CGFloat(index) * rect.width / 3,
                        y: rect.minY, width: rect.width / 3, height: 1.8
                    ).fill()
                }
                NSGraphicsContext.restoreGraphicsState()
            } else {
                ink.setStroke()
                path.lineWidth = 1.35
                path.stroke()
            }
            let label = NSAttributedString(string: code, attributes: [
                .font: NSFont.monospacedSystemFont(
                    ofSize: 9.5,
                    weight: style == .stamp ? .heavy : .bold
                ),
                .foregroundColor: ink,
                .kern: style == .stamp ? 0.35 : 0.25
            ])
            let size = label.size()
            label.draw(at: NSPoint(
                x: (canvasSize.width - size.width) / 2,
                y: (canvasSize.height - size.height) / 2 + (style == .colorBand ? 0.75 : 0.15)
            ))
            return true
        }
        // 保留固定底色与国旗色带；印章的字色仍跟随外观。
        image.isTemplate = false
        return image
    }

    /// 提取用于单色点缀（如黑胶唱片中心标）的国家主色，跳过纯白底色。
    static func primaryAccentColor(for countryCode: String) -> NSColor {
        guard let code = CountryFlag.normalizedCode(countryCode) else {
            return NSColor(calibratedWhite: 0.45, alpha: 1)
        }
        let colors = palette(for: code)
        if let vibrant = colors.first(where: { color in
            guard let rgb = color.usingColorSpace(.deviceRGB) else { return false }
            let channels = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent]
            return (channels.max() ?? 0) - (channels.min() ?? 0) > 0.15
        }) {
            return vibrant
        }
        return colors[0]
    }

    private static func palette(for code: String) -> [NSColor] {
        if let cached = paletteCache[code] { return cached }
        let red = NSColor(calibratedRed: 0.87, green: 0.12, blue: 0.22, alpha: 1)
        let colors: [NSColor]
        switch code {
        case "JP": colors = [.white, red, .white]
        case "US": colors = [NSColor(calibratedRed: 0.18, green: 0.32, blue: 0.66, alpha: 1), .white, red]
        case "CN": colors = [red, NSColor(calibratedRed: 1, green: 0.8, blue: 0, alpha: 1), red]
        default: colors = dominantColors(for: code)
        }
        paletteCache[code] = colors
        return colors
    }

    /// 从内置旗面提取代表色，覆盖其它国家和地区；缺少素材时使用中性色。
    private static func dominantColors(for code: String) -> [NSColor] {
        guard let image = CountryFlag.squareImage(for: code) ?? CountryFlag.image(for: code),
              let bitmap = image.representations.compactMap({ $0 as? NSBitmapImageRep }).first else {
            return Array(repeating: NSColor(calibratedWhite: 0.55, alpha: 1), count: 3)
        }
        var counts: [Int: Int] = [:]
        for y in stride(from: 0, to: bitmap.pixelsHigh, by: max(1, bitmap.pixelsHigh / 32)) {
            for x in stride(from: 0, to: bitmap.pixelsWide, by: max(1, bitmap.pixelsWide / 32)) {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                      color.alphaComponent > 0.9 else { continue }
                let r = Int((color.redComponent * 7).rounded())
                let g = Int((color.greenComponent * 7).rounded())
                let b = Int((color.blueComponent * 7).rounded())
                counts[(r << 6) | (g << 3) | b, default: 0] += 1
            }
        }
        let ranked = counts.keys.sorted {
            let lhs = counts[$0, default: 0], rhs = counts[$1, default: 0]
            return lhs == rhs ? $0 < $1 : lhs > rhs
        }
        var colors: [NSColor] = []
        for key in ranked {
            let color = NSColor(
                calibratedRed: CGFloat((key >> 6) & 7) / 7,
                green: CGFloat((key >> 3) & 7) / 7,
                blue: CGFloat(key & 7) / 7, alpha: 1
            )
            let differs = colors.allSatisfy {
                abs($0.redComponent - color.redComponent)
                    + abs($0.greenComponent - color.greenComponent)
                    + abs($0.blueComponent - color.blueComponent) > 0.5
            }
            if differs { colors.append(color) }
            if colors.count == 3 { break }
        }
        if colors.isEmpty { colors.append(NSColor(calibratedWhite: 0.55, alpha: 1)) }
        while colors.count < 3 { colors.append(colors[0]) }
        return colors
    }
}
