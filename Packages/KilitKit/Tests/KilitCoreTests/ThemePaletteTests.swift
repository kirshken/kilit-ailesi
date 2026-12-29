import XCTest
@testable import KilitCore

final class ThemePaletteTests: XCTestCase {
    private let extremes = [RGB(1, 1, 1), RGB(0, 0, 0), RGB(1, 1, 0), RGB(0, 0, 1), RGB(1, 0, 0), RGB(0.5, 0.5, 0.5)]

    func testThereAreFivePresets() {
        XCTAssertEqual(ThemeChoice.Preset.allCases.count, 5)
    }

    func testEveryPaletteStaysReadable() {
        var palettes = ThemeChoice.Preset.allCases.map(\.palette)
        for accent in extremes { for tint in extremes { palettes.append(ThemePalette(accent: accent, tint: tint, sun: accent)) } }

        for palette in palettes {
            for dark in [false, true] {
                let s = palette.shades(dark: dark)
                let text = dark ? RGB(1, 1, 1) : RGB(0, 0, 0)
                XCTAssertGreaterThanOrEqual(s.accent.contrast(with: s.card), 4.5)
                XCTAssertGreaterThanOrEqual(text.contrast(with: s.background), 12)
                XCTAssertGreaterThanOrEqual(text.contrast(with: s.card), 12)
            }
        }
    }

    func testPresetAccentsAreNotAlteredInLightMode() {
        for preset in ThemeChoice.Preset.allCases {
            XCTAssertEqual(preset.palette.shades(dark: false).accent, preset.palette.accent, preset.rawValue)
        }
    }

    func testChoiceIsStoredAndCustomSurvivesPreset() {
        let state = KilitState(store: InMemoryStore())
        XCTAssertEqual(state.theme.preset, .yesil)
        let mine = ThemePalette(accent: RGB(0.1, 0.2, 0.3), tint: RGB(0.4, 0.5, 0.6), sun: RGB(0.7, 0.8, 0.9))
        state.theme = ThemeChoice(preset: nil, custom: mine)
        XCTAssertEqual(state.theme.palette, mine)
        state.theme.preset = .mor
        XCTAssertEqual(state.theme.palette, ThemeChoice.Preset.mor.palette)
        XCTAssertEqual(state.theme.custom, mine)
    }
}
