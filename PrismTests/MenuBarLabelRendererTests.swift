import XCTest
@testable import Prism

final class MenuBarLabelRendererTests: XCTestCase {
    func testConfirmedExitWithoutLocationNeverRendersAFlagOrEmptyCountryCode() {
        let info = NetworkInfo(
            addresses: IPAddressSet(ipv4: "198.51.100.99", ipv6: nil),
            location: .unavailable,
            network: .unavailable,
            privacy: .unavailable,
            providerIdentifier: "",
            checkedAt: .now
        )
        for status in [NetworkStatus.locating(info), .locationUnavailable(info, reason: .timeout)] {
            for mode in MenuBarDisplayMode.allCases {
                let value = MenuBarLabelRenderer.presentation(
                    status: status,
                    mode: mode,
                    flagStyle: .gradient,
                    customTemplate: "{flag} {code} {city}"
                )
                XCTAssertEqual(value.indicator, .systemSymbol(name: "globe"))
                XCTAssertFalse(value.title.contains("CN"))
                if mode != .flagOnly { XCTAssertFalse(value.title.isEmpty) }
                XCTAssertNil(value.badge)
            }
        }
    }

    func testSameExitRetainedLocationStaysNormalWhileLookupIsUnavailable() {
        let value = MenuBarLabelRenderer.presentation(
            status: .locationUnavailable(.preview, reason: .timeout),
            mode: .flagAndCity,
            flagStyle: .gradient,
            customTemplate: ""
        )
        XCTAssertEqual(value.title, "SH")
        XCTAssertEqual(value.indicator, .flag(countryCode: "CN"))
        XCTAssertNil(value.badge)
    }

    func testOfflineCountryAndHistoryRenderNormallyDuringBackgroundRefresh() {
        for source in [LocationSource.offline, .history] {
            let info = NetworkInfo(
                addresses: IPAddressSet(ipv4: "3.113.21.153", ipv6: nil),
                location: LocationInfo(countryCode: "JP", region: nil, city: nil, timezone: nil, latitude: nil, longitude: nil),
                network: .unavailable,
                privacy: .unavailable,
                providerIdentifier: "fixture",
                checkedAt: .now,
                locationSource: source
            )
            for status in [NetworkStatus.locating(info), .locationUnavailable(info, reason: .timeout)] {
                let value = MenuBarLabelRenderer.presentation(
                    status: status, mode: .flagAndCity, flagStyle: .gradient, customTemplate: ""
                )
                XCTAssertEqual(value.title, "JP")
                XCTAssertEqual(value.indicator, .flag(countryCode: "JP"))
                XCTAssertNil(value.badge)
                XCTAssertEqual(MenuBarLabelRenderer.glyph(for: status), "●")
            }
        }
    }

    func testAllDisplayModesStayCompactAndVisible() {
        for mode in MenuBarDisplayMode.allCases {
            let value = MenuBarLabelRenderer.presentation(
                status: .online(.preview),
                mode: mode,
                flagStyle: .gradient,
                customTemplate: "{status} {flag} {country} {city}"
            )
            XCTAssertLessThanOrEqual(value.title.count, 20)
            XCTAssertTrue(!value.title.isEmpty || value.indicator != .none)
        }
    }

    func testStickerFlagAndCodeUsesImageIndicator() {
        let value = MenuBarLabelRenderer.presentation(
            status: .online(.preview),
            mode: .flagAndCode,
            flagStyle: .gradient,
            customTemplate: ""
        )

        XCTAssertEqual(value, MenuBarPresentation(title: "CN", indicator: .flag(countryCode: "CN")))
    }

    func testArtworkFlagStylesUseTheFlagIndicator() {
        for style in [
            CountryFlagStyle.pixel, .foldedSticker, .filmFrame,
            .boardingTag, .vinylRecord, .retroTV, .polaroid,
            .liquidGlass, .cloisonneEnamel, .risograph, .frostedAcrylic, .impastoOil
        ] {
            let value = MenuBarLabelRenderer.presentation(
                status: .online(.preview),
                mode: .flagAndCode,
                flagStyle: style,
                customTemplate: ""
            )
            XCTAssertEqual(value, MenuBarPresentation(title: "CN", indicator: .flag(countryCode: "CN")))
        }
    }

    func testFlagAndCityUsesSelectedFlagAndCompactCity() {
        let value = MenuBarLabelRenderer.presentation(
            status: .online(.preview),
            mode: .flagAndCity,
            flagStyle: .gradient,
            customTemplate: ""
        )

        XCTAssertEqual(value.title, "SH")
        XCTAssertEqual(value.indicator, .flag(countryCode: "CN"))
    }

    func testFlagOnlyUsesSelectedFlagWithoutTitle() {
        let value = MenuBarLabelRenderer.presentation(
            status: .online(.preview),
            mode: .flagOnly,
            flagStyle: .gradient,
            customTemplate: ""
        )

        XCTAssertEqual(value.title, "")
        XCTAssertEqual(value.indicator, .flag(countryCode: "CN"))
    }

    func testInvalidCustomTemplateFallsBackToDefault() {
        let value = MenuBarLabelRenderer.presentation(
            status: .online(.preview),
            mode: .custom,
            flagStyle: .gradient,
            customTemplate: "plain text without tokens",
            locale: Locale(identifier: "en_US")
        )

        XCTAssertEqual(value, MenuBarPresentation(title: "CN", indicator: .flag(countryCode: "CN")))
    }

    func testOfflineWithoutCacheIsExplicit() {
        let value = MenuBarLabelRenderer.presentation(
            status: .offline(previous: nil),
            mode: .flagAndCode,
            flagStyle: .gradient,
            customTemplate: ""
        )

        XCTAssertTrue(value.title.contains("—"))
    }

    func testOfflineWithRetainedInfoDoesNotRenderTheOldCountryFlag() {
        let value = MenuBarLabelRenderer.presentation(
            status: .offline(previous: .preview),
            mode: .flagOnly,
            flagStyle: .gradient,
            customTemplate: ""
        )

        XCTAssertEqual(value.title, "")
        XCTAssertEqual(value.indicator, .systemSymbol(name: "wifi.slash"))
    }

    func testEveryDisplayModeMakesVerificationVisible() {
        let status = NetworkStatus.verifying(previous: .preview, candidateAddress: "203.0.113.50")

        for mode in MenuBarDisplayMode.allCases {
            let value = MenuBarLabelRenderer.presentation(
                status: status,
                mode: mode,
                flagStyle: .gradient,
                customTemplate: "{flag} {country}"
            )
            let statusIsVisible = value.title.contains("◌")
                || value.badge == .confirming
                || value.indicator == .systemSymbol(name: status.symbolName)
            XCTAssertTrue(statusIsVisible, "Verification was hidden for \(mode)")
        }
    }

    func testCustomCityTokenUsesFullShortCity() {
        let value = MenuBarLabelRenderer.presentation(
            status: .online(.preview),
            mode: .custom,
            flagStyle: .gradient,
            customTemplate: "{city}"
        )

        XCTAssertEqual(value, MenuBarPresentation(title: "SH", indicator: .none))
    }

    func testCustomStickerFlagTokenUsesImageIndicator() {
        let value = MenuBarLabelRenderer.presentation(
            status: .online(.preview),
            mode: .custom,
            flagStyle: .gradient,
            customTemplate: "{flag} {code}"
        )

        XCTAssertEqual(value, MenuBarPresentation(title: "CN", indicator: .flag(countryCode: "CN")))
    }

    func testLongMultiwordCityUsesInitials() {
        XCTAssertEqual(MenuBarLabelRenderer.compactCityName("Hong Kong", fallback: "HK"), "HK")
    }

    func testHongKongWithoutSpaceUsesExpectedAbbreviation() {
        XCTAssertEqual(MenuBarLabelRenderer.compactCityName("hongkong", fallback: "HK"), "HK")
    }

    func testCityWithFiveLettersUsesFullName() {
        XCTAssertEqual(MenuBarLabelRenderer.compactCityName("Tokyo", fallback: "JP"), "Tokyo")
    }

    func testLongSingleWordCityUsesFirstTwoLetters() {
        XCTAssertEqual(MenuBarLabelRenderer.compactCityName("Singapore", fallback: "SG"), "SI")
    }

    func testNonLatinCityFallsBackToCountryCode() {
        XCTAssertEqual(MenuBarLabelRenderer.compactCityName("东京", fallback: "JP"), "JP")
    }

    func testDomesticEnglishCitiesUseTheSameLengthRule() {
        XCTAssertEqual(MenuBarLabelRenderer.compactCityName("Shanghai", fallback: "CN"), "SH")
        XCTAssertEqual(MenuBarLabelRenderer.compactCityName("Hangzhou", fallback: "CN"), "HA")
        XCTAssertEqual(MenuBarLabelRenderer.compactCityName("Yiwu", fallback: "CN"), "Yiwu")
    }

    func testFlagModesKeepTitleWidthWhileConfirming() {
        let status = NetworkStatus.verifying(previous: .preview, candidateAddress: "203.0.113.50")
        let value = MenuBarLabelRenderer.presentation(
            status: status,
            mode: .flagAndCode,
            flagStyle: .gradient,
            customTemplate: ""
        )

        XCTAssertEqual(value, MenuBarPresentation(title: "CN", indicator: .flag(countryCode: "CN"), badge: .confirming))
    }

    func testProbeTimeoutMarksRetainedFlagUntilRecovery() {
        for mode in [MenuBarDisplayMode.flagOnly, .flagAndCode, .flagAndCity, .custom] {
            func render(_ status: NetworkStatus) -> MenuBarPresentation {
                MenuBarLabelRenderer.presentation(
                    status: status, mode: mode, flagStyle: .gradient, customTemplate: "{flag} {code}"
                )
            }
            let stale = render(.stale(.preview, reason: .timeout))
            XCTAssertEqual(stale.indicator, .flag(countryCode: "CN"))
            XCTAssertEqual(stale.badge, .stale)
            XCTAssertNil(render(.online(.preview)).badge)
        }
    }

    func testCodeOnlyModeStillPrefixesStatusGlyph() {
        let value = MenuBarLabelRenderer.presentation(
            status: .stale(.preview, reason: .timeout),
            mode: .countryCode,
            flagStyle: .gradient,
            customTemplate: ""
        )

        XCTAssertEqual(value.title, "◷ CN")
        XCTAssertNil(value.badge)
    }

    func testTemplateCompositionParsesFlagAndOrderedElements() {
        let composition = MenuBarTemplateComposition(template: "{city} {flag} {code}")

        XCTAssertTrue(composition.showsFlag)
        XCTAssertEqual(composition.elements, [.city, .code])
        XCTAssertEqual(composition.template, "{flag} {city} {code}")
    }

    func testTemplateCompositionRoundTripsWithoutFlag() {
        let composition = MenuBarTemplateComposition(showsFlag: false, elements: [.status, .country])

        XCTAssertEqual(composition.template, "{status} {country}")
        XCTAssertEqual(MenuBarTemplateComposition(template: composition.template), composition)
        XCTAssertTrue(MenuBarTemplateComposition.isRepresentable(composition.template))
    }

    func testTemplateCompositionDetectsFreeText() {
        XCTAssertTrue(MenuBarTemplateComposition.isRepresentable("{flag}  {code}"))
        XCTAssertFalse(MenuBarTemplateComposition.isRepresentable("IP: {code}"))
        XCTAssertFalse(MenuBarTemplateComposition.isRepresentable("{code} {flag}"))
        XCTAssertTrue(MenuBarTemplateComposition(template: "plain").isEmpty)
    }
}
