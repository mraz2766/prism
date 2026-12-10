import AppKit
import SwiftUI
import XCTest
@testable import Prism

/// 每种国旗样式在菜单栏与界面中都必须真正画出内容，防止资源或渲染改动悄悄失效。
@MainActor
final class FlagStyleRenderingTests: XCTestCase {
    private let countryCodes = ["JP", "CN", "US", "BR", "SV"]

    func testEveryStyleDrawsMenuBarImage() throws {
        for style in CountryFlagStyle.allCases {
            for code in countryCodes {
                let source = try XCTUnwrap(
                    MenuBarFlagImageFactory.flagImage(for: code, style: style),
                    "\(style) \(code)"
                )
                let image = MenuBarIconLayout.alignedImage(source)
                XCTAssertEqual(image.isTemplate, source.isTemplate)
                XCTAssertEqual(image.size.height, 18, "\(style) \(code) height")
                XCTAssertGreaterThan(Self.opaqueCoverage(of: image), 0.05, "\(style) \(code) is blank")
            }
        }
    }

    func testCodeBadgeColorBandsAndMonochromeStampSurviveBothAppearances() throws {
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = try XCTUnwrap(NSAppearance(named: name))
            for code in ["JP", "US", "CN", "BR"] {
                for style in [CountryFlagStyle.code, .codeStamp] {
                    let image = try XCTUnwrap(MenuBarFlagImageFactory.nativeImage(
                        for: code, style: style, appearance: appearance
                    ))
                    XCTAssertEqual(image.size, NSSize(width: 24, height: 18))
                    XCTAssertFalse(image.isTemplate, "Preserve explicit colors when a status badge is added")
                    let bitmap = try XCTUnwrap(Self.bitmap(of: image))
                    if style == .code {
                        let background = try XCTUnwrap(bitmap.colorAt(x: 6, y: 10)?.usingColorSpace(.deviceRGB))
                        XCTAssertGreaterThan(background.alphaComponent, 0.99, "Menu bar background must not show through")
                        for channel in [background.redComponent, background.greenComponent, background.blueComponent] {
                            XCTAssertGreaterThan(channel, 0.9)
                            XCTAssertLessThan(channel, 0.99)
                        }
                    }
                    let usesLightLetters = style == .codeStamp && name == .darkAqua
                    var coloredBandPixels = 0
                    var contrastingLetterPixels = 0
                    for y in 0..<bitmap.pixelsHigh {
                        for x in 0..<bitmap.pixelsWide {
                            let pixel = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                            guard pixel.alphaComponent > 0.8 else { continue }
                            let channels = [pixel.redComponent, pixel.greenComponent, pixel.blueComponent]
                            let saturation = (channels.max() ?? 0) - (channels.min() ?? 0)
                            if saturation > 0.3, y >= 26 { coloredBandPixels += 1 }
                            if (8..<40).contains(x), (8..<26).contains(y), saturation < 0.1,
                               usesLightLetters ? pixel.redComponent > 0.8 : pixel.redComponent < 0.2 {
                                contrastingLetterPixels += 1
                            }
                        }
                    }
                    if style == .code {
                        XCTAssertGreaterThan(coloredBandPixels, 10, "\(code) lost its national colors")
                    } else {
                        XCTAssertEqual(coloredBandPixels, 0, "Stamp should remain monochrome")
                    }
                    XCTAssertGreaterThan(contrastingLetterPixels, 25, "\(style) \(code) lost readable letters")
                }
            }
        }
    }

    func testCartoonPoleRemainsVisibleBelowFlagOnLightAndDarkMenuBars() throws {
        for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = try XCTUnwrap(NSAppearance(named: appearanceName))
            for code in ["JP", "CN", "US"] {
                let source = try XCTUnwrap(MenuBarFlagImageFactory.nativeImage(
                    for: code, style: .cartoon, appearance: appearance
                ))
                let image = MenuBarIconLayout.alignedImage(source)
                let bitmap = try XCTUnwrap(Self.bitmap(of: image))
                // 2x 图像中，旗面下方必须留下连续、清晰的旗杆，而非仅有顶部一小点。
                for y in 31...33 {
                    let pole = try XCTUnwrap(bitmap.colorAt(x: 10, y: y)?.usingColorSpace(.deviceRGB))
                    XCTAssertGreaterThan(pole.alphaComponent, 0.8, "\(code) pole at \(y)")
                    if appearanceName == .darkAqua {
                        XCTAssertGreaterThan(pole.redComponent, 0.8, "Pole must contrast with a dark menu bar")
                    } else {
                        XCTAssertLessThan(pole.redComponent, 0.2, "Pole must contrast with a light menu bar")
                    }
                    XCTAssertLessThan(bitmap.colorAt(x: 20, y: y)?.alphaComponent ?? 1, 0.1)
                }
            }
        }
    }

    func testMenuBarAlignmentPreservesEdgesAndTemplateBehavior() throws {
        for isTemplate in [false, true] {
            let source = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
                NSColor.black.setFill()
                rect.fill()
                return true
            }
            source.isTemplate = isTemplate
            let image = MenuBarIconLayout.alignedImage(source)
            XCTAssertEqual(image.size, NSSize(width: 20, height: 18))
            XCTAssertEqual(image.isTemplate, isTemplate)
            let bitmap = try XCTUnwrap(Self.bitmap(of: image))
            // 满幅原图必须完整保留，左侧新增留白，右边缘不得被截掉。
            for y in 0..<bitmap.pixelsHigh {
                for x in 0..<bitmap.pixelsWide {
                    let alpha = bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0
                    if x < 4 {
                        XCTAssertLessThan(alpha, 0.01)
                    } else {
                        XCTAssertGreaterThan(alpha, 0.99)
                    }
                }
            }
        }
    }

    func testCompactEmblemsPreserveFlagProportionsAndNativeSizes() throws {
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = try XCTUnwrap(NSAppearance(named: name))
            for style in [CountryFlagStyle.capsule] {
                let image = try XCTUnwrap(MenuBarFlagImageFactory.flagImage(
                    for: "JP", style: style, appearance: appearance
                ))
                XCTAssertEqual(image.size, NSSize(width: 26, height: 18))
                let bitmap = try XCTUnwrap(Self.bitmap(of: image))
                var minX = bitmap.pixelsWide, minY = bitmap.pixelsHigh, maxX = -1, maxY = -1
                for y in 0..<bitmap.pixelsHigh {
                    for x in 0..<bitmap.pixelsWide {
                        let color = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                        if color.alphaComponent > 0.8, color.redComponent > 0.5,
                           color.greenComponent < 0.35, color.blueComponent < 0.45 {
                            minX = min(minX, x); maxX = max(maxX, x)
                            minY = min(minY, y); maxY = max(maxY, y)
                        }
                    }
                }
                XCTAssertGreaterThan(maxX - minX, 3, "Japanese disc must remain visible")
                XCTAssertLessThanOrEqual(abs((maxX - minX) - (maxY - minY)), 1, "Flag disc must not become an ellipse")
            }
        }
    }

    func testPixelFlagUsesSteppedCornersAndCrispCells() throws {
        let image = try XCTUnwrap(MenuBarFlagImageFactory.flagImage(for: "JP", style: .pixel))
        XCTAssertEqual(image.size, NSSize(width: 18, height: 18))
        let bitmap = try XCTUnwrap(Self.bitmap(of: image))
        // 旗面 18×13.5pt 居中：上下各留 2.25pt；左上角那一格被削去，应透明。
        // 削去的角格只剩相邻描边的抗锯齿，远低于实色格。
        XCTAssertLessThan(try XCTUnwrap(bitmap.colorAt(x: 1, y: 6)).alphaComponent, 0.3)
        XCTAssertGreaterThan(try XCTUnwrap(bitmap.colorAt(x: 5, y: 6)).alphaComponent, 0.9)
        XCTAssertLessThan(try XCTUnwrap(bitmap.colorAt(x: 17, y: 1)).alphaComponent, 0.01)

        let palette = try XCTUnwrap(CountryFlagArtworkFactory.pixelPalette(for: "JP"))
        XCTAssertEqual(palette.count, PixelGrid.rows)
        XCTAssertEqual(palette[0].count, PixelGrid.columns)
        let center = try XCTUnwrap(palette[4][6].usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(center.redComponent, 0.6, "Japanese disc must survive pixelation")
        XCTAssertLessThan(center.greenComponent, 0.4)
        let edge = try XCTUnwrap(palette[1][1].usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(min(edge.redComponent, edge.greenComponent, edge.blueComponent), 0.85)
    }

    func testFoldedStickerPrintsOnPaperWithAFoldedCorner() throws {
        let image = try XCTUnwrap(MenuBarFlagImageFactory.nativeImage(for: "JP", style: .foldedSticker))
        XCTAssertEqual(image.size, NSSize(width: 24, height: 18))
        let bitmap = try XCTUnwrap(Self.bitmap(of: image))
        // 旗面中心是印上去的红圆。
        let disc = try XCTUnwrap(bitmap.colorAt(x: 20, y: 17)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(disc.redComponent, 0.6)
        XCTAssertLessThan(disc.greenComponent, 0.35)
        // 白色部分是偏暖的纸色，而不是纯白。
        let paper = try XCTUnwrap(bitmap.colorAt(x: 6, y: 9)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(paper.alphaComponent, 0.99)
        XCTAssertGreaterThan(paper.redComponent, paper.blueComponent + 0.02, "Paper should be warm, not pure white")
        // 右下角被折起：最角落的位置没有纸。
        XCTAssertLessThan(try XCTUnwrap(bitmap.colorAt(x: 46, y: 31)).alphaComponent, 0.3)
        // 相同国家两次绘制完全一致，纸纹不会在菜单栏刷新时闪烁。
        let again = try XCTUnwrap(MenuBarFlagImageFactory.nativeImage(for: "JP", style: .foldedSticker))
        XCTAssertEqual(Self.bitmap(of: again)?.tiffRepresentation, bitmap.tiffRepresentation)
    }

    func testFilmFrameDrawsSprocketHolesAndFlagWindow() throws {
        let image = try XCTUnwrap(MenuBarFlagImageFactory.nativeImage(for: "JP", style: .filmFrame))
        XCTAssertEqual(image.size, NSSize(width: 24, height: 18))
        XCTAssertFalse(image.isTemplate)
        let bitmap = try XCTUnwrap(Self.bitmap(of: image))
        // 上下齿孔均真实镂空，齿孔之间保持深色哑光片基。
        XCTAssertLessThan(try XCTUnwrap(bitmap.colorAt(x: 7, y: 6)).alphaComponent, 0.15)
        XCTAssertLessThan(try XCTUnwrap(bitmap.colorAt(x: 7, y: 29)).alphaComponent, 0.15)
        let filmBody = try XCTUnwrap(bitmap.colorAt(x: 11, y: 6)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(filmBody.alphaComponent, 0.9)
        XCTAssertLessThan(filmBody.redComponent, 0.25)
        // 中央正片画幅保留日本国旗的红日，且等比裁切不变形。
        let disc = try XCTUnwrap(bitmap.colorAt(x: 24, y: 18)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(disc.redComponent, 0.6)
        XCTAssertLessThan(disc.greenComponent, 0.35)
    }

    func testBoardingTagDrawsSingleLayerFlagWithSideNotches() throws {
        let image = try XCTUnwrap(MenuBarFlagImageFactory.nativeImage(for: "JP", style: .boardingTag))
        XCTAssertEqual(image.size, NSSize(width: 24, height: 18))
        XCTAssertFalse(image.isTemplate)
        let bitmap = try XCTUnwrap(Self.bitmap(of: image))
        // 左右两侧齿孔缺口透明。
        XCTAssertLessThan(try XCTUnwrap(bitmap.colorAt(x: 2, y: 18)).alphaComponent, 0.15)
        XCTAssertLessThan(try XCTUnwrap(bitmap.colorAt(x: 45, y: 18)).alphaComponent, 0.15)
        // 单层满铺日本国旗：中央为红日，左侧为白底。
        let disc = try XCTUnwrap(bitmap.colorAt(x: 24, y: 18)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(disc.redComponent, 0.6)
        XCTAssertLessThan(disc.greenComponent, 0.35)
        let field = try XCTUnwrap(bitmap.colorAt(x: 12, y: 18)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(field.alphaComponent, 0.99)
        XCTAssertGreaterThan(min(field.redComponent, field.greenComponent, field.blueComponent), 0.92)
    }

    func testCartoonFlagRendersUprightWithoutTilt() throws {
        let appearance = try XCTUnwrap(NSAppearance(named: .aqua))
        let source = try XCTUnwrap(MenuBarFlagImageFactory.nativeImage(
            for: "JP", style: .cartoon, appearance: appearance
        ))
        let image = MenuBarIconLayout.alignedImage(source)
        let bitmap = try XCTUnwrap(Self.bitmap(of: image))
        func topBorderY(at x: Int) throws -> Int {
            for y in 0..<12 {
                let pixel = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                if pixel.alphaComponent > 0.7, pixel.redComponent < 0.25 {
                    return y
                }
            }
            XCTFail("Missing top border at x=\(x)")
            return -1
        }
        let leftTopY = try topBorderY(at: 16)
        let rightTopY = try topBorderY(at: 40)
        XCTAssertLessThanOrEqual(abs(leftTopY - rightTopY), 1)
    }

    func testDynamicMenuBarFlagImagesAdaptToCurrentDrawingAppearance() throws {
        let lightAppearance = try XCTUnwrap(NSAppearance(named: .aqua))
        let darkAppearance = try XCTUnwrap(NSAppearance(named: .darkAqua))

        func render(_ image: NSImage, under appearance: NSAppearance) -> NSBitmapImageRep? {
            var bitmap: NSBitmapImageRep?
            appearance.performAsCurrentDrawingAppearance {
                bitmap = Self.bitmap(of: image)
            }
            return bitmap
        }

        // 同一个动态 NSImage 实例在浅色与深色绘制外观下应实时改变印章墨色。
        let stamp = MenuBarIconLayout.alignedImage(
            try XCTUnwrap(MenuBarFlagImageFactory.nativeImage(for: "JP", style: .codeStamp, appearance: nil))
        )
        let lightStamp = try XCTUnwrap(render(stamp, under: lightAppearance))
        let darkStamp = try XCTUnwrap(render(stamp, under: darkAppearance))
        let lightLetter = try XCTUnwrap(lightStamp.colorAt(x: 20, y: 18)?.usingColorSpace(.deviceRGB))
        let darkLetter = try XCTUnwrap(darkStamp.colorAt(x: 20, y: 18)?.usingColorSpace(.deviceRGB))
        if lightLetter.alphaComponent > 0.5 {
            XCTAssertLessThan(lightLetter.redComponent, 0.25)
        }
        if darkLetter.alphaComponent > 0.5 {
            XCTAssertGreaterThan(darkLetter.redComponent, 0.75)
        }
        var lightDarkPixels = 0
        var darkLightPixels = 0
        for y in 10..<26 {
            for x in 12..<44 {
                if let p = lightStamp.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                   p.alphaComponent > 0.8, p.redComponent < 0.25 {
                    lightDarkPixels += 1
                }
                if let p = darkStamp.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                   p.alphaComponent > 0.8, p.redComponent > 0.8 {
                    darkLightPixels += 1
                }
            }
        }
        XCTAssertGreaterThan(lightDarkPixels, 25)
        XCTAssertGreaterThan(darkLightPixels, 25)

        // 同一个卡通国旗动态 NSImage 实例在浅色与深色绘制外观下应实时改变旗杆颜色。
        let cartoon = MenuBarIconLayout.alignedImage(
            try XCTUnwrap(MenuBarFlagImageFactory.nativeImage(for: "JP", style: .cartoon, appearance: nil))
        )
        let lightCartoon = try XCTUnwrap(render(cartoon, under: lightAppearance))
        let darkCartoon = try XCTUnwrap(render(cartoon, under: darkAppearance))
        for y in 31...33 {
            let lightPole = try XCTUnwrap(lightCartoon.colorAt(x: 10, y: y)?.usingColorSpace(.deviceRGB))
            XCTAssertGreaterThan(lightPole.alphaComponent, 0.8)
            XCTAssertLessThan(lightPole.redComponent, 0.2)

            let darkPole = try XCTUnwrap(darkCartoon.colorAt(x: 10, y: y)?.usingColorSpace(.deviceRGB))
            XCTAssertGreaterThan(darkPole.alphaComponent, 0.8)
            XCTAssertGreaterThan(darkPole.redComponent, 0.8)
        }
    }

    func testVinylRecordAndRetroTVDrawDistinctSilhouettes() throws {
        XCTAssertEqual(CountryFlagStyle.allCases.count, 18)

        let vinyl = try XCTUnwrap(MenuBarFlagImageFactory.flagImage(for: "JP", style: .vinylRecord))
        XCTAssertEqual(vinyl.size, NSSize(width: 26, height: 18))
        let vinylBitmap = try XCTUnwrap(Self.bitmap(of: vinyl))
        let sleeveDisc = try XCTUnwrap(vinylBitmap.colorAt(x: 18, y: 18)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(sleeveDisc.redComponent, 0.6)
        XCTAssertLessThan(sleeveDisc.greenComponent, 0.35)
        let recordGroove = try XCTUnwrap(vinylBitmap.colorAt(x: 44, y: 18)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(recordGroove.alphaComponent, 0.9)
        XCTAssertLessThan(recordGroove.redComponent, 0.25)
        XCTAssertLessThan(try XCTUnwrap(vinylBitmap.colorAt(x: 49, y: 3)).alphaComponent, 0.15)

        let tv = try XCTUnwrap(MenuBarFlagImageFactory.flagImage(for: "JP", style: .retroTV))
        XCTAssertEqual(tv.size, NSSize(width: 26, height: 18))
        let tvBitmap = try XCTUnwrap(Self.bitmap(of: tv))
        let screenDisc = try XCTUnwrap(tvBitmap.colorAt(x: 22, y: 17)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(screenDisc.redComponent, 0.55)
        XCTAssertLessThan(screenDisc.greenComponent, 0.4)
        let powerLED = try XCTUnwrap(tvBitmap.colorAt(x: 42, y: 29)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(powerLED.greenComponent, 0.6)
        XCTAssertLessThan(try XCTUnwrap(tvBitmap.colorAt(x: 26, y: 35)).alphaComponent, 0.15)
    }

    func testPolaroidDrawsPaperFrameFlagWindowAndBottomCode() throws {
        let image = try XCTUnwrap(MenuBarFlagImageFactory.flagImage(for: "JP", style: .polaroid))
        XCTAssertEqual(image.size, NSSize(width: 16, height: 18))
        XCTAssertFalse(image.isTemplate)
        let bitmap = try XCTUnwrap(Self.bitmap(of: image))

        // 左侧暖白相纸边框。
        let paper = try XCTUnwrap(bitmap.colorAt(x: 3, y: 18)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(paper.alphaComponent, 0.95)
        XCTAssertGreaterThan(min(paper.redComponent, paper.greenComponent, paper.blueComponent), 0.88)
        XCTAssertGreaterThanOrEqual(paper.redComponent, paper.blueComponent)

        // 上部方形相片窗内的日本红日。
        let disc = try XCTUnwrap(bitmap.colorAt(x: 16, y: 14)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(disc.redComponent, 0.6)
        XCTAssertLessThan(disc.greenComponent, 0.35)

        // 宽底边留白上的炭灰微缩国家代码。
        var codePixels = 0
        for y in 24..<34 {
            for x in 6..<26 {
                let pixel = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                if pixel.alphaComponent > 0.7, pixel.redComponent < 0.72 {
                    codePixels += 1
                }
            }
        }
        XCTAssertGreaterThan(codePixels, 8, "Polaroid chin lost readable country code")
    }

    func testMaterialStylesRenderFlagColorsAtMenuBarSize() throws {
        let materials: [CountryFlagStyle] = [.liquidGlass, .cloisonneEnamel, .risograph, .frostedAcrylic, .impastoOil]
        XCTAssertEqual(CountryFlagStyleFamily.materials.styles, materials)
        for style in materials {
            let image = try XCTUnwrap(MenuBarFlagImageFactory.nativeImage(for: "JP", style: style), "\(style)")
            XCTAssertEqual(image.size, NSSize(width: 24, height: 18))
            XCTAssertFalse(image.isTemplate)
            let bitmap = try XCTUnwrap(Self.bitmap(of: image))
            // 日本红日位于旗面中心偏上（亚克力正面略上抬）。
            var redPixels = 0
            for y in 10..<22 {
                for x in 18..<30 {
                    let pixel = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                    if pixel.alphaComponent > 0.9, pixel.redComponent > 0.55, pixel.greenComponent < 0.4 {
                        redPixels += 1
                    }
                }
            }
            XCTAssertGreaterThan(redPixels, 12, "\(style) lost the red disc")
            // 四角留给投影与圆角，保持透明。
            XCTAssertLessThan(try XCTUnwrap(bitmap.colorAt(x: 0, y: 0)).alphaComponent, 0.2, "\(style)")
            XCTAssertGreaterThan(Self.opaqueCoverage(of: image), 0.5, "\(style)")
        }
    }

    func testOversizedStylesAreCompactedWhileReferenceStylesKeepTheirSize() throws {
        let compact: [CountryFlagStyle] = [
            .cartoon, .foldedSticker, .filmFrame, .boardingTag,
            .liquidGlass, .cloisonneEnamel, .risograph, .frostedAcrylic, .impastoOil,
            .code, .codeStamp
        ]
        for style in CountryFlagStyle.allCases {
            let native = try XCTUnwrap(MenuBarFlagImageFactory.nativeImage(for: "JP", style: style), "\(style)")
            let image = try XCTUnwrap(MenuBarFlagImageFactory.flagImage(for: "JP", style: style), "\(style)")
            XCTAssertEqual(image.size.height, 18, "\(style)")
            if compact.contains(style) {
                XCTAssertEqual(style.compactScale, 0.82, "\(style)")
                XCTAssertLessThan(image.size.width, native.size.width, "\(style)")
                XCTAssertLessThan(Self.opaqueBounds(of: image).height, Self.opaqueBounds(of: native).height, "\(style)")
            } else {
                XCTAssertEqual(style.compactScale, 1, "\(style)")
                XCTAssertEqual(image.size, native.size, "\(style)")
            }
        }
    }

    func testCompactedStampStillFollowsDrawingAppearance() throws {
        let stamp = try XCTUnwrap(MenuBarFlagImageFactory.flagImage(for: "JP", style: .codeStamp, appearance: nil))
        func inkPixels(under name: NSAppearance.Name, light: Bool) throws -> Int {
            var bitmap: NSBitmapImageRep?
            try XCTUnwrap(NSAppearance(named: name)).performAsCurrentDrawingAppearance {
                bitmap = Self.bitmap(of: stamp)
            }
            let rep = try XCTUnwrap(bitmap)
            var count = 0
            for y in 0..<rep.pixelsHigh {
                for x in 0..<rep.pixelsWide {
                    guard let p = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), p.alphaComponent > 0.8 else { continue }
                    if light ? p.redComponent > 0.8 : p.redComponent < 0.25 { count += 1 }
                }
            }
            return count
        }
        XCTAssertGreaterThan(try inkPixels(under: .aqua, light: false), 20)
        XCTAssertGreaterThan(try inkPixels(under: .darkAqua, light: true), 20)
    }

    func testMaterialBitmapsAreCachedPerPixelSize() {
        var renders = 0
        let cache = CountryFlagMaterialCache()
        for _ in 0..<3 {
            _ = cache.image(material: .risograph, code: "US", pixelWidth: 48, pixelHeight: 36) {
                renders += 1
                return CountryFlagMaterialRenderer.render(.risograph, flag: nil, seed: "US", pixelWidth: 48, pixelHeight: 36)
            }
        }
        XCTAssertEqual(renders, 1)
        let image = CountryFlagMaterialRenderer.render(.cloisonneEnamel, flag: nil, seed: "ZZ", pixelWidth: 52, pixelHeight: 39)
        XCTAssertEqual(image?.width, 52)
        XCTAssertEqual(image?.height, 39)
    }

    func testEveryStyleBelongsToExactlyOneFamily() {
        let grouped = CountryFlagStyleFamily.allCases.flatMap(\.styles)
        XCTAssertEqual(grouped.count, CountryFlagStyle.allCases.count)
        XCTAssertEqual(Set(grouped), Set(CountryFlagStyle.allCases))
        for style in CountryFlagStyle.allCases {
            XCTAssertFalse(style.summary.isEmpty, "\(style)")
        }
    }

    func testRemovedStylesMigrateToTheDefaultFlag() throws {
        for legacy in ["waved", "postage", "emoji", "orb", "foldingFan"] {
            let suite = "prism.tests.flag-migration.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            defaults.set(legacy, forKey: "menuBar.flagStyle")
            XCTAssertEqual(SettingsStore(defaults: defaults).countryFlagStyle, .gradient, legacy)
        }
    }

    func testCapsuleLettersStayReadableAndMissingFlagsHaveFallbacks() throws {
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            for code in ["JP", "US", "CN", "WW", "ZZ"] {
                let image = try XCTUnwrap(MenuBarFlagImageFactory.flagImage(
                    for: code, style: .capsule, appearance: NSAppearance(named: name)
                ))
                let bitmap = try XCTUnwrap(Self.bitmap(of: image))
                let body = try XCTUnwrap(bitmap.colorAt(x: 32, y: 8)?.usingColorSpace(.deviceRGB))
                XCTAssertGreaterThan(body.alphaComponent, 0.99)
                XCTAssertGreaterThan(min(body.redComponent, body.greenComponent, body.blueComponent), 0.98)
                var letterPixels = 0
                for y in 10..<26 {
                    for x in 26..<47 {
                        let color = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                        if color.alphaComponent > 0.9, color.redComponent < 0.3 {
                            letterPixels += 1
                        }
                    }
                }
                XCTAssertGreaterThan(letterPixels, 18, "\(code) capsule letters lost their contrast")
            }
        }
        for style in [
            CountryFlagStyle.capsule, .pixel, .foldedSticker, .filmFrame,
            .boardingTag, .vinylRecord, .retroTV, .polaroid,
            .liquidGlass, .cloisonneEnamel, .risograph, .frostedAcrylic, .impastoOil
        ] {
            XCTAssertNil(MenuBarFlagImageFactory.flagImage(for: "invalid", style: style))
            let fallback = try XCTUnwrap(MenuBarFlagImageFactory.flagImage(for: "ZZ", style: style))
            XCTAssertGreaterThan(Self.opaqueCoverage(of: fallback), 0.1)
        }
    }

    func testEveryStyleDrawsFlagView() throws {
        for style in CountryFlagStyle.allCases {
            for code in countryCodes {
                let renderer = ImageRenderer(
                    content: CountryFlagView(countryCode: code, style: style)
                        .environment(\.colorScheme, .light)
                )
                renderer.scale = 2
                let image = try XCTUnwrap(renderer.nsImage, "\(style) \(code)")
                // 缩小样式按 compactScale² 减少覆盖面积，阈值取 0.05 仍足以识别空白图。
                XCTAssertGreaterThan(Self.opaqueCoverage(of: image), 0.05, "\(style) \(code) is blank")
            }
        }
    }

    func testPrerenderedFlagSetsLoadAsBitmaps() throws {
        let images = [
            CountryFlag.squareImage(for: "SV"),
        ]
        for image in images {
            let image = try XCTUnwrap(image)
            XCTAssertTrue(image.representations.first is NSBitmapImageRep)
            XCTAssertGreaterThan(image.size.width, 0)
        }
    }

    /// 固定以 2x 绘制，避免惰性 NSImage 的 TIFF 默认分辨率影响像素断言。
    private static func bitmap(of image: NSImage) -> NSBitmapImageRep? {
        let pixelsWide = max(1, Int(image.size.width * 2))
        let pixelsHigh = max(1, Int(image.size.height * 2))
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelsWide,
            pixelsHigh: pixelsHigh,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: NSRect(x: 0, y: 0, width: pixelsWide, height: pixelsHigh))
        NSGraphicsContext.restoreGraphicsState()
        return bitmap
    }

    /// 不透明像素的包围框（2x 像素）。
    private static func opaqueBounds(of image: NSImage) -> CGRect {
        guard let bitmap = bitmap(of: image) else { return .zero }
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5 {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= 0 else { return .zero }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    private static func opaqueCoverage(of image: NSImage) -> CGFloat {
        guard let bitmap = bitmap(of: image) else { return 0 }
        var opaque = 0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.1 {
                opaque += 1
            }
        }
        return CGFloat(opaque) / CGFloat(bitmap.pixelsWide * bitmap.pixelsHigh)
    }
}
