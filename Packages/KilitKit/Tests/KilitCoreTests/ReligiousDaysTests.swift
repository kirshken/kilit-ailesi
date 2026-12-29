import XCTest
@testable import KilitCore

/// Diyanet'in açıkladığı 2026–2027 dini gün tarihleriyle karşılaştırma.
final class ReligiousDaysTests: XCTestCase {
    private let calendar = Fixtures.calendar

    func testHijriDateMatchesDiyanetToday() {
        XCTAssertEqual(HijriDate(DayKey(year: 2026, month: 12, day: 28))?.text, "19 Recep 1448")
    }

    func testDiyanet2027Dates() {
        let days = ReligiousCalendar.upcoming(from: DayKey(year: 2026, month: 12, day: 1), days: 400, calendar: calendar)
        func first(_ name: String) -> String? { days.first { $0.name == name }?.day.description }
        XCTAssertEqual(first("Üç Ayların Başlangıcı"), "2026-12-10")
        XCTAssertEqual(first("Regaib Kandili"), "2026-12-10")
        XCTAssertEqual(first("Miraç Kandili"), "2027-01-04")
        XCTAssertEqual(first("Berat Kandili"), "2027-01-22")
        XCTAssertEqual(first("Ramazan Başlangıcı"), "2027-02-08")
        XCTAssertEqual(first("Kadir Gecesi"), "2027-03-05")
        XCTAssertEqual(first("Ramazan Bayramı Arefesi"), "2027-03-08")
        XCTAssertEqual(first("Ramazan Bayramı"), "2027-03-09")
        XCTAssertEqual(first("Kurban Bayramı Arefesi"), "2027-05-15")
        XCTAssertEqual(first("Kurban Bayramı"), "2027-05-16")
        XCTAssertEqual(first("Hicri Yılbaşı"), "2027-06-06")
        XCTAssertEqual(first("Aşure Günü"), "2027-06-15")
        XCTAssertEqual(first("Mevlid Kandili"), "2027-08-13")
        // 1449 Recep: Regaib 2 Aralık 2027 perşembe.
        XCTAssertTrue(days.contains { $0.name == "Regaib Kandili" && $0.day.description == "2027-12-02" })
    }

    func testQiblaFromIstanbul() {
        let b = Qibla.bearing(latitude: 41.0082, longitude: 28.9784)
        XCTAssertEqual(b, 151.6, accuracy: 0.5)
        XCTAssertEqual(Qibla.distanceKm(latitude: 41.0082, longitude: 28.9784), 2400, accuracy: 60)
    }
}
