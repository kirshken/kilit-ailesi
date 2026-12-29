import XCTest
@testable import KilitCore

final class MethodsTests: XCTestCase {
    private let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private let mecca = PrayerLocation(name: "Mekke", latitude: 21.4225, longitude: 39.8262, countryCode: "SA")
    private let london = PrayerLocation(name: "Londra", latitude: 51.5074, longitude: -0.1278, countryCode: "GB")
    private let karachi = PrayerLocation(name: "Karaçi", latitude: 24.8607, longitude: 67.0011, countryCode: "PK")

    private func minutes(_ a: Date, _ b: Date) -> Double { b.timeIntervalSince(a) / 60 }

    func testAutomaticDefaultsByCountry() {
        let s = CalculationSettings()
        XCTAssertEqual(s.effectiveMethod(for: TurkeyProvinces.istanbul), .diyanet)
        XCTAssertEqual(s.effectiveMethod(for: mecca), .ummAlQura)
        XCTAssertEqual(s.effectiveMethod(for: london), .mwl)
        XCTAssertEqual(s.effectiveMethod(for: PrayerLocation(name: "Cakarta", latitude: -6.2, longitude: 106.8, countryCode: "ID")), .kemenag)
        XCTAssertEqual(s.effectiveAsr(for: karachi), .hanafi)
        XCTAssertEqual(s.effectiveAsr(for: TurkeyProvinces.istanbul), .standard)
        // Eski kayıt: ülke kodu yok, İstanbul koordinatı.
        let old = PrayerLocation(name: "İstanbul · konumum", latitude: 41.0, longitude: 29.0)
        XCTAssertEqual(s.effectiveMethod(for: old), .diyanet)
        // Elle seçim her ülkede geçerli.
        let manual = CalculationSettings(automatic: false, method: .isna)
        XCTAssertEqual(manual.effectiveMethod(for: TurkeyProvinces.istanbul), .isna)
    }

    func testUmmAlQuraIshaIsNinetyMinutesAfterMaghribAndMoreInRamadan() {
        let calc = PrayerCalculator(method: .ummAlQura)
        let normal = calc.times(for: DayKey(year: 2026, month: 12, day: 28), at: mecca)!
        XCTAssertEqual(minutes(normal.aksam, normal.yatsi), 90, accuracy: 1)
        let ramadan = calc.times(for: DayKey(year: 2027, month: 2, day: 15), at: mecca)!
        XCTAssertEqual(minutes(ramadan.aksam, ramadan.yatsi), 120, accuracy: 1)
    }

    func testHanafiAsrIsLater() {
        let day = DayKey(year: 2026, month: 12, day: 28)
        let standard = PrayerCalculator(method: .karachi, asr: .standard).times(for: day, at: karachi)!
        let hanafi = PrayerCalculator(method: .karachi, asr: .hanafi).times(for: day, at: karachi)!
        XCTAssertGreaterThan(minutes(standard.ikindi, hanafi.ikindi), 30)
    }

    func testSmallerAngleMeansLaterFajrEarlierIsha() {
        let day = DayKey(year: 2027, month: 3, day: 1)
        let mwl = PrayerCalculator(method: .mwl).times(for: day, at: london)!
        let isna = PrayerCalculator(method: .isna).times(for: day, at: london)!
        XCTAssertGreaterThan(isna.imsak, mwl.imsak)
        XCTAssertLessThan(isna.yatsi, mwl.yatsi)
    }

    func testHighLatitudeSummerStaysSane() {
        let day = DayKey(year: 2027, month: 6, day: 21)
        let t = CalculationSettings().calculator(for: london).times(for: day, at: london)!
        XCTAssertLessThan(t.imsak, t.gunes)
        XCTAssertGreaterThan(t.yatsi, t.aksam)
        // Açıya dayalı kural: gece süresinin 17/60'ından fazla sürmez.
        let night = 1440 - minutes(t.gunes, t.aksam)
        XCTAssertLessThanOrEqual(minutes(t.aksam, t.yatsi), night * 17 / 60 + 1)
        XCTAssertLessThan(minutes(t.imsak, t.gunes), 300)
    }

    func testUserAdjustments() {
        let day = DayKey(year: 2026, month: 12, day: 28)
        let base = PrayerCalculator(method: .diyanet).times(for: day, at: TurkeyProvinces.istanbul)!
        let moved = PrayerCalculator(method: .diyanet, adjustments: PrayerAdjustments(ogle: 5, yatsi: -3))
            .times(for: day, at: TurkeyProvinces.istanbul)!
        XCTAssertEqual(minutes(base.ogle, moved.ogle), 5, accuracy: 0.01)
        XCTAssertEqual(minutes(base.yatsi, moved.yatsi), -3, accuracy: 0.01)
        XCTAssertEqual(base.imsak, moved.imsak)
    }

    func testDiyanetMethodMatchesLegacyCalculator() {
        let day = DayKey(year: 2026, month: 12, day: 28)
        XCTAssertEqual(PrayerCalculator(method: .diyanet).times(for: day, at: TurkeyProvinces.istanbul),
                       DiyanetCalculator().times(for: day, at: TurkeyProvinces.istanbul))
    }

    func testUpdaterRecalculatesWhenSettingsChange() {
        let state = KilitState(store: InMemoryStore())
        let today = DayKey(year: 2026, month: 12, day: 28)
        let first = PrayerTimeUpdater(state: state).update(today: today, calendar: utc)
        state.calculation = CalculationSettings(automatic: false, method: .isna)
        let second = PrayerTimeUpdater(state: state).update(today: today, calendar: utc)
        XCTAssertNotEqual(first.first?.imsak, second.first?.imsak)
    }
}
