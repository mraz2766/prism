import AppKit
import SwiftUI

/// 左侧增加 2pt 透明留白，让图标相对画布中心右移 1pt，并完整保留图案与角标。
@MainActor
enum MenuBarIconLayout {
    static let leadingPadding: CGFloat = 2

    static func alignedImage(_ source: NSImage) -> NSImage {
        let size = NSSize(width: source.size.width + leadingPadding, height: source.size.height)
        let image = NSImage(size: size, flipped: false) { _ in
            source.draw(
                in: NSRect(x: leadingPadding, y: 0, width: source.size.width, height: source.size.height),
                from: .zero,
                operation: .sourceOver,
                fraction: 1
            )
            return true
        }
        image.isTemplate = source.isTemplate
        return image
    }
}

/// 菜单栏使用的 18pt 高国旗图像；每种样式都有专门的紧凑绘制方式。
@MainActor
enum MenuBarFlagImageFactory {
    static func flagImage(
        for countryCode: String,
        style: CountryFlagStyle,
        appearance: NSAppearance? = nil
    ) -> NSImage? {
        guard let image = nativeImage(for: countryCode, style: style, appearance: appearance) else { return nil }
        return compacted(image, scale: style.compactScale)
    }

    /// 各样式按原始设计尺寸绘制的图像，尚未应用 `compactScale`。
    static func nativeImage(
        for countryCode: String,
        style: CountryFlagStyle,
        appearance: NSAppearance? = nil
    ) -> NSImage? {
        switch style {
        case .cartoon:
            // 与设置预览共用放大的卡通布局，保留旗杆和手绘倾斜。
            if let appearance {
                let colorScheme: ColorScheme = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .dark : .light
                return renderCartoon(for: countryCode, colorScheme: colorScheme)
            }
            guard let lightImage = renderCartoon(for: countryCode, colorScheme: .light),
                  let darkImage = renderCartoon(for: countryCode, colorScheme: .dark) else {
                return nil
            }
            let image = NSImage(size: lightImage.size, flipped: false) { rect in
                let isDark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                (isDark ? darkImage : lightImage).draw(
                    in: rect, from: .zero, operation: .sourceOver, fraction: 1
                )
                return true
            }
            image.isTemplate = false
            return image
        case .gradient:
            guard let source = CountryFlag.gradientImage(for: countryCode) else { return nil }
            return roundedImage(
                source,
                targetRect: NSRect(x: 0, y: 2.5, width: 18, height: 13),
                cornerRadius: 2.5
            )
        case .square:
            guard let source = CountryFlag.squareImage(for: countryCode) else { return nil }
            return roundedImage(
                source,
                targetRect: NSRect(x: 2, y: 2, width: 14, height: 14),
                cornerRadius: 3
            )
        case .pixel, .foldedSticker, .filmFrame, .boardingTag, .vinylRecord, .retroTV, .polaroid,
             .liquidGlass, .cloisonneEnamel, .risograph, .frostedAcrylic, .impastoOil:
            return style.artworkStyle.flatMap {
                CountryFlagArtworkFactory.menuBarImage(for: countryCode, style: $0)
            }
        case .capsule:
            let dark = (appearance ?? NSApp.effectiveAppearance)
                .bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return CountryFlagEmblemImageFactory.image(for: countryCode, style: .capsule, dark: dark)
        case .code, .codeStamp:
            return CountryCodeBadgeImageFactory.image(
                for: countryCode, style: style == .code ? .colorBand : .stamp, appearance: appearance
            )
        }
    }

    /// 等比缩小图案并收窄画布，高度保持 18pt 以便与菜单栏文字对齐；绘制回调按实际分辨率重绘，缩小后依然清晰。
    private static func compacted(_ source: NSImage, scale: CGFloat) -> NSImage {
        guard scale < 1 else { return source }
        let size = NSSize(
            width: (source.size.width * scale * 2).rounded() / 2,
            height: source.size.height
        )
        let drawn = NSSize(width: source.size.width * scale, height: source.size.height * scale)
        let image = NSImage(size: size, flipped: false) { _ in
            NSGraphicsContext.current?.imageInterpolation = .high
            source.draw(
                in: NSRect(
                    x: (size.width - drawn.width) / 2,
                    y: (size.height - drawn.height) / 2,
                    width: drawn.width,
                    height: drawn.height
                ),
                from: .zero,
                operation: .sourceOver,
                fraction: 1
            )
            return true
        }
        image.isTemplate = source.isTemplate
        return image
    }

    private static func renderCartoon(for countryCode: String, colorScheme: ColorScheme) -> NSImage? {
        let renderer = ImageRenderer(
            content: CountryFlagView.menuBarCartoon(for: countryCode)
                .environment(\.colorScheme, colorScheme)
        )
        renderer.scale = 2
        guard let image = renderer.nsImage else { return nil }
        image.isTemplate = false
        return image
    }

    private static func roundedImage(
        _ source: NSImage,
        targetRect: NSRect,
        cornerRadius: CGFloat
    ) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSGraphicsContext.saveGraphicsState()
            let clipPath = NSBezierPath(
                roundedRect: targetRect,
                xRadius: cornerRadius,
                yRadius: cornerRadius
            )
            clipPath.addClip()
            source.draw(in: targetRect, from: .zero, operation: .sourceOver, fraction: 1)
            NSGraphicsContext.restoreGraphicsState()

            NSColor.separatorColor.withAlphaComponent(0.45).setStroke()
            clipPath.lineWidth = 0.5
            clipPath.stroke()
            return true
        }
        image.isTemplate = false
        return image
    }

    private static func pixelAligned(_ value: CGFloat) -> CGFloat {
        (value * 2).rounded() / 2
    }
}
