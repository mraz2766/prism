import AppKit
import SwiftUI

enum CountryCodeBadgeStyle: Sendable {
    case colorBand
    case boardingTag
    case stamp
}

/// 托盘、设置预览和详情共用一份矢量绘制，尺寸变化只做等比缩放。
struct CountryCodeBadgeView: View {
    let countryCode: String
    let style: CountryCodeBadgeStyle
    var width: CGFloat = 28
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let image = CountryCodeBadgeImageFactory.image(
            for: countryCode, style: style, dark: colorScheme == .dark
        ) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: width, height: width * 18 / 28)
        } else {
            Text("◎")
                .frame(width: width, height: width * 18 / 28)
        }
    }
}

@MainActor
enum CountryCodeBadgeImageFactory {
    private static var paletteCache: [String: [NSColor]] = [:]

    static func image(for countryCode: String, style: CountryCodeBadgeStyle, dark: Bool) -> NSImage? {
        guard let code = CountryFlag.normalizedCode(countryCode) else { return nil }
        let colors = (style == .colorBand || style == .boardingTag) ? palette(for: code) : []
        let image = NSImage(size: NSSize(width: 28, height: 18), flipped: false) { _ in
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            switch style {
            case .boardingTag:
                drawBoardingTag(code: code, colors: colors)
            case .colorBand, .stamp:
                let ink = style == .stamp && dark ? NSColor.white : NSColor(calibratedWhite: 0.12, alpha: 1)
                // 印章端正放置，只为粗描边留出半个线宽，避免在 18pt 高的托盘里切边。
                let rect = style == .stamp
                    ? NSRect(x: 1, y: 1.75, width: 26, height: 14.5)
                    : NSRect(x: 0.75, y: 1.5, width: 26.5, height: 15)
                let radius: CGFloat = style == .stamp ? 2.5 : 4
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
                            y: rect.minY, width: rect.width / 3, height: 2
                        ).fill()
                    }
                    NSGraphicsContext.restoreGraphicsState()
                } else {
                    ink.setStroke()
                    path.lineWidth = 1.55
                    path.stroke()
                }
                let label = NSAttributedString(string: code, attributes: [
                    .font: NSFont.monospacedSystemFont(
                        ofSize: style == .stamp ? 11 : 10.5,
                        weight: style == .stamp ? .heavy : .bold
                    ),
                    .foregroundColor: ink,
                    .kern: style == .stamp ? 0.5 : 0.3
                ])
                let size = label.size()
                label.draw(at: NSPoint(
                    x: (28 - size.width) / 2,
                    y: (18 - size.height) / 2 + (style == .colorBand ? 0.8 : 0.2)
                ))
            }
            return true
        }
        // 保留固定底色与国旗色带；印章的字色仍跟随外观。
        image.isTemplate = false
        return image
    }

    private static func drawBoardingTag(code: String, colors: [NSColor]) {
        let rect = NSRect(x: 0.75, y: 1.5, width: 26.5, height: 15)
        let r: CGFloat = 2.6
        let notchR: CGFloat = 1.5
        let notchY: CGFloat = 8.4

        let path = NSBezierPath()
        path.move(to: NSPoint(x: rect.minX + r, y: rect.minY))
        path.line(to: NSPoint(x: rect.maxX - r, y: rect.minY))
        path.appendArc(
            withCenter: NSPoint(x: rect.maxX - r, y: rect.minY + r),
            radius: r, startAngle: 270, endAngle: 360, clockwise: false
        )
        path.line(to: NSPoint(x: rect.maxX, y: notchY - notchR))
        path.appendArc(
            withCenter: NSPoint(x: rect.maxX, y: notchY),
            radius: notchR, startAngle: 270, endAngle: 90, clockwise: true
        )
        path.line(to: NSPoint(x: rect.maxX, y: rect.maxY - r))
        path.appendArc(
            withCenter: NSPoint(x: rect.maxX - r, y: rect.maxY - r),
            radius: r, startAngle: 0, endAngle: 90, clockwise: false
        )
        path.line(to: NSPoint(x: rect.minX + r, y: rect.maxY))
        path.appendArc(
            withCenter: NSPoint(x: rect.minX + r, y: rect.maxY - r),
            radius: r, startAngle: 90, endAngle: 180, clockwise: false
        )
        path.line(to: NSPoint(x: rect.minX, y: notchY + notchR))
        path.appendArc(
            withCenter: NSPoint(x: rect.minX, y: notchY),
            radius: notchR, startAngle: 90, endAngle: 270, clockwise: true
        )
        path.line(to: NSPoint(x: rect.minX, y: rect.minY + r))
        path.appendArc(
            withCenter: NSPoint(x: rect.minX + r, y: rect.minY + r),
            radius: r, startAngle: 180, endAngle: 270, clockwise: false
        )
        path.close()

        NSColor(calibratedRed: 0.984, green: 0.984, blue: 0.973, alpha: 1).setFill()
        path.fill()

        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        let bandY = rect.maxY - 2.7
        for (index, color) in colors.enumerated() {
            color.setFill()
            NSRect(
                x: rect.minX + CGFloat(index) * rect.width / 3,
                y: bandY, width: rect.width / 3, height: 2.7
            ).fill()
        }
        let divider = NSBezierPath()
        divider.move(to: NSPoint(x: rect.minX, y: bandY))
        divider.line(to: NSPoint(x: rect.maxX, y: bandY))
        NSColor.black.withAlphaComponent(0.10).setStroke()
        divider.lineWidth = 0.4
        divider.stroke()
        NSGraphicsContext.restoreGraphicsState()

        NSColor(calibratedRed: 0.76, green: 0.77, blue: 0.75, alpha: 1).setStroke()
        path.lineWidth = 0.55
        path.stroke()

        let label = NSAttributedString(string: code, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 9.6, weight: .heavy),
            .foregroundColor: NSColor(calibratedWhite: 0.12, alpha: 1),
            .kern: 0.6
        ])
        let size = label.size()
        label.draw(at: NSPoint(x: (28 - size.width) / 2, y: 7.4 - size.height / 2))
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
