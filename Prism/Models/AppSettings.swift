import SwiftUI

enum RefreshInterval: Int, CaseIterable, Codable, Identifiable, Sendable {
    case networkChangesOnly = 0
    case seconds30 = 30
    case minute1 = 60
    case minutes5 = 300
    case minutes10 = 600

    var id: Int { rawValue }
    var seconds: TimeInterval? { rawValue == 0 ? nil : TimeInterval(rawValue) }

    var label: String {
        switch self {
        case .networkChangesOnly: String(localized: "Network changes only")
        case .seconds30: String(localized: "Every 30 seconds")
        case .minute1: String(localized: "Every minute")
        case .minutes5: String(localized: "Every 5 minutes")
        case .minutes10: String(localized: "Every 10 minutes")
        }
    }
}

enum DetectionSensitivity: Int, CaseIterable, Codable, Identifiable, Sendable {
    case energySaver
    case relaxed
    case balanced
    case responsive
    case maximum

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .energySaver: String(localized: "Energy Saver")
        case .relaxed: String(localized: "Relaxed")
        case .balanced: String(localized: "Balanced")
        case .responsive: String(localized: "Responsive")
        case .maximum: String(localized: "Maximum")
        }
    }

    var stableInterval: Duration {
        switch self {
        case .energySaver: .seconds(12)
        case .relaxed: .seconds(8)
        case .balanced: .seconds(5)
        case .responsive: .seconds(3)
        case .maximum: .seconds(2)
        }
    }

    var lowPowerInterval: Duration {
        switch self {
        case .energySaver: .seconds(30)
        case .relaxed: .seconds(20)
        case .balanced: .seconds(15)
        case .responsive: .seconds(8)
        case .maximum: .seconds(5)
        }
    }

    var confirmationInterval: Duration {
        switch self {
        case .energySaver: .milliseconds(500)
        case .relaxed: .milliseconds(350)
        case .balanced: .milliseconds(250)
        case .responsive: .milliseconds(150)
        case .maximum: .milliseconds(100)
        }
    }

    var unavailableFailureThreshold: Int {
        switch self {
        case .energySaver, .relaxed: 3
        case .balanced, .responsive: 2
        case .maximum: 1
        }
    }
}

enum MenuBarDisplayMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case flagAndCode
    case flagAndCity
    case countryCode
    case flagOnly
    case custom

    var id: String { rawValue }
    var label: String {
        switch self {
        case .flagAndCode: String(localized: "Flag and country code")
        case .flagAndCity: String(localized: "Flag and city")
        case .countryCode: String(localized: "Country code only")
        case .flagOnly: String(localized: "Flag only")
        case .custom: String(localized: "Custom")
        }
    }

    var shortLabel: String {
        switch self {
        case .flagAndCode: String(localized: "Flag + Code")
        case .flagAndCity: String(localized: "Flag + City")
        case .countryCode: String(localized: "Code only")
        case .flagOnly: String(localized: "Flag only")
        case .custom: String(localized: "Custom")
        }
    }
}

enum CountryFlagStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case cartoon
    // 保留原始存储值，显示名称已统一为“圆角国旗”。
    case gradient
    case square
    case foldedSticker
    case pixel
    case filmFrame
    case boardingTag
    case vinylRecord
    case retroTV
    case polaroid
    case liquidGlass
    case cloisonneEnamel
    case risograph
    case frostedAcrylic
    case impastoOil
    case capsule
    case code
    case codeStamp

    var id: String { rawValue }

    var label: String {
        switch self {
        case .cartoon: String(localized: "Cartoon flag")
        case .gradient: String(localized: "Rounded flag")
        case .square: String(localized: "Square flag")
        case .foldedSticker: String(localized: "Folded sticker")
        case .pixel: String(localized: "Pixel flag")
        case .filmFrame: String(localized: "Film frame")
        case .boardingTag: String(localized: "Boarding tag")
        case .vinylRecord: String(localized: "Vinyl record")
        case .retroTV: String(localized: "Retro TV")
        case .polaroid: String(localized: "Polaroid")
        case .liquidGlass: String(localized: "Liquid glass")
        case .cloisonneEnamel: String(localized: "Cloisonné enamel")
        case .risograph: String(localized: "Risograph print")
        case .frostedAcrylic: String(localized: "Frosted acrylic")
        case .impastoOil: String(localized: "Impasto oil")
        case .capsule: String(localized: "Flag capsule")
        case .code: String(localized: "Flag color code")
        case .codeStamp: String(localized: "Code stamp")
        }
    }

    /// 设置页中展示的一句话简介。
    var summary: String {
        switch self {
        case .cartoon: String(localized: "Hand-drawn flag on a pole.")
        case .gradient: String(localized: "Rounded flag with a soft sheen.")
        case .square: String(localized: "Square flag with rounded corners.")
        case .pixel: String(localized: "12×9 pixel mosaic with stepped corners.")
        case .foldedSticker: String(localized: "Matte paper sticker with a peeled corner.")
        case .filmFrame: String(localized: "Slide mounted on a 35mm film strip.")
        case .boardingTag: String(localized: "Airline tag printed with the flag.")
        case .vinylRecord: String(localized: "Record sleeve with a vinyl disc peeking out.")
        case .retroTV: String(localized: "CRT television with glowing scanlines.")
        case .polaroid: String(localized: "Instant photo with the country code on its chin.")
        case .liquidGlass: String(localized: "Refractive glass with caustic light and a crescent highlight.")
        case .cloisonneEnamel: String(localized: "Enamel colors framed by gilded cloisonné wires.")
        case .risograph: String(localized: "Five spot inks overprinted slightly off register.")
        case .frostedAcrylic: String(localized: "Frosted block with a translucent edge in the flag's colors.")
        case .impastoOil: String(localized: "Thick oil brushstrokes on linen canvas.")
        case .capsule: String(localized: "Flag and country code in one capsule.")
        case .code: String(localized: "Country code with a flag-color band.")
        case .codeStamp: String(localized: "Country code pressed as an ink stamp.")
        }
    }

    /// 视觉占位偏大的样式统一缩小，与圆角、方形、像素、黑胶、显像管、拍立得、双联胶囊的观感对齐。
    /// 菜单栏与界面内的预览使用同一比例。
    var compactScale: CGFloat {
        switch self {
        case .cartoon, .foldedSticker, .filmFrame, .boardingTag,
             .liquidGlass, .cloisonneEnamel, .risograph, .frostedAcrylic, .impastoOil,
             .code, .codeStamp:
            0.82
        case .gradient, .square, .pixel, .vinylRecord, .retroTV, .polaroid, .capsule:
            1
        }
    }

    /// 设置页的风格分组。
    var family: CountryFlagStyleFamily {
        switch self {
        case .cartoon, .gradient, .square, .pixel: .classic
        case .foldedSticker, .filmFrame, .boardingTag, .vinylRecord, .retroTV, .polaroid: .objects
        case .liquidGlass, .cloisonneEnamel, .risograph, .frostedAcrylic, .impastoOil: .materials
        case .capsule, .code, .codeStamp: .badges
        }
    }

    /// 由代码绘制的特色样式。
    var artworkStyle: CountryFlagArtworkStyle? {
        switch self {
        case .pixel: .pixel
        case .foldedSticker: .foldedSticker
        case .filmFrame: .filmFrame
        case .boardingTag: .boardingTag
        case .vinylRecord: .vinylRecord
        case .retroTV: .retroTV
        case .polaroid: .polaroid
        case .liquidGlass: .material(.liquidGlass)
        case .cloisonneEnamel: .material(.cloisonneEnamel)
        case .risograph: .material(.risograph)
        case .frostedAcrylic: .material(.frostedAcrylic)
        case .impastoOil: .material(.impastoOil)
        default: nil
        }
    }
}

enum CountryFlagStyleFamily: String, CaseIterable, Identifiable, Sendable {
    case classic
    case objects
    case materials
    case badges

    var id: String { rawValue }

    var label: String {
        switch self {
        case .classic: String(localized: "Classic flags")
        case .objects: String(localized: "Crafted objects")
        case .materials: String(localized: "Material textures")
        case .badges: String(localized: "Code badges")
        }
    }

    var systemImage: String {
        switch self {
        case .classic: "flag"
        case .objects: "shippingbox"
        case .materials: "paintbrush.pointed"
        case .badges: "textformat.abc"
        }
    }

    var styles: [CountryFlagStyle] {
        CountryFlagStyle.allCases.filter { $0.family == self }
    }
}

enum AppearanceMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: String(localized: "System")
        case .light: String(localized: "Light")
        case .dark: String(localized: "Dark")
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum AccentColorChoice: String, CaseIterable, Codable, Identifiable, Sendable {
    case prismBlue
    case oceanicTeal
    case sunsetOrange
    case emeraldGreen
    case auroraPurple
    case graphite

    var id: String { rawValue }

    var label: String {
        switch self {
        case .prismBlue: String(localized: "Spectrum Blue")
        case .oceanicTeal: String(localized: "Tidal Teal")
        case .sunsetOrange: String(localized: "Solar Orange")
        case .emeraldGreen: String(localized: "Tundra Green")
        case .auroraPurple: String(localized: "Aurora Purple")
        case .graphite: String(localized: "Graphite")
        }
    }

    var theme: AccentTheme {
        switch self {
        case .prismBlue:
            AccentTheme(
                light: RGBColor(red: 0.12, green: 0.42, blue: 0.88),
                dark: RGBColor(red: 0.37, green: 0.64, blue: 0.98)
            )
        case .oceanicTeal:
            AccentTheme(
                light: RGBColor(red: 0.03, green: 0.50, blue: 0.46),
                dark: RGBColor(red: 0.19, green: 0.78, blue: 0.72)
            )
        case .sunsetOrange:
            AccentTheme(
                light: RGBColor(red: 0.79, green: 0.31, blue: 0.05),
                dark: RGBColor(red: 1.00, green: 0.55, blue: 0.24)
            )
        case .emeraldGreen:
            AccentTheme(
                light: RGBColor(red: 0.07, green: 0.51, blue: 0.23),
                dark: RGBColor(red: 0.26, green: 0.85, blue: 0.47)
            )
        case .auroraPurple:
            AccentTheme(
                light: RGBColor(red: 0.44, green: 0.26, blue: 0.84),
                dark: RGBColor(red: 0.64, green: 0.51, blue: 1.00)
            )
        case .graphite:
            AccentTheme(
                light: RGBColor(red: 0.29, green: 0.33, blue: 0.39),
                dark: RGBColor(red: 0.67, green: 0.70, blue: 0.75)
            )
        }
    }

    var nsColor: NSColor {
        theme.nsColor
    }

    var color: Color {
        theme.primary
    }
}

struct AccentTheme: Sendable {
    let light: RGBColor
    let dark: RGBColor

    var nsColor: NSColor {
        NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return value.nsColor
        }
    }

    var primary: Color { Color(nsColor: nsColor) }
    var pressed: Color { primary.opacity(0.82) }
    var softBackground: Color { primary.opacity(0.12) }

    func foreground(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color.black.opacity(0.86) : .white
    }
}

struct RGBColor: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    var nsColor: NSColor {
        NSColor(red: red, green: green, blue: blue, alpha: 1)
    }
}

struct RefreshConfiguration: Equatable, Sendable {
    let interval: RefreshInterval
    let refreshOnNetworkChange: Bool
    let detectionSensitivity: DetectionSensitivity

    init(
        interval: RefreshInterval,
        refreshOnNetworkChange: Bool,
        detectionSensitivity: DetectionSensitivity = .responsive
    ) {
        self.interval = interval
        self.refreshOnNetworkChange = refreshOnNetworkChange
        self.detectionSensitivity = detectionSensitivity
    }
}
