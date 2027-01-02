import XCTest
@testable import KilitCore

final class LocalizationTests: XCTestCase {
    func testKeyAndFill() {
        let city = "Bursa", minutes = 5
        let text: LocalizedText = "\(city) için \(minutes) dk"
        XCTAssertEqual(text.key, "%@ için %@ dk")
        XCTAssertEqual(LocalizedText.fill("%@: %@", text.arguments), "Bursa: 5")
        XCTAssertEqual(LocalizedText.fill("%2$@ → %1$@ %", text.arguments), "5 → Bursa %")
    }

    func testPluralForms() {
        XCTAssertEqual(AppLanguage.pluralForm("1", code: "en"), "one")
        XCTAssertNil(AppLanguage.pluralForm("6", code: "en"))
        XCTAssertEqual(AppLanguage.pluralForm("2", code: "ar"), "two")
        XCTAssertEqual(AppLanguage.pluralForm("110", code: "ar"), "few")
        XCTAssertNil(AppLanguage.pluralForm("41", code: "ar"))
        XCTAssertNil(AppLanguage.pluralForm("Ayşe", code: "ar"))
    }
}
