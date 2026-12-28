import XCTest
@testable import KilitCore

/// Diyanet'in sitesinde (namazvakitleri.diyanet.gov.tr) yayımlanan vakitlerle karşılaştırma.
/// Hedef: her vakit en fazla 1 dakika farkla tutsun.
final class DiyanetCalculatorTests: XCTestCase {
    private let calculator = DiyanetCalculator()
    private let calendar = Fixtures.calendar

    /// "gg.aa.yyyy": "imsak güneş öğle ikindi akşam yatsı"
    private let istanbul: [String: String] = [
        "28.12.2026": "06:49 08:21 13:10 15:29 17:50 19:16",
        "29.12.2026": "06:49 08:21 13:11 15:30 17:50 19:17",
        "30.12.2026": "06:50 08:22 13:11 15:30 17:51 19:18",
        "31.12.2026": "06:50 08:22 13:12 15:31 17:52 19:18",
        "01.01.2027": "06:50 08:22 13:12 15:32 17:53 19:19",
        "02.01.2027": "06:50 08:22 13:13 15:33 17:54 19:20",
        "03.01.2027": "06:50 08:22 13:13 15:33 17:54 19:21",
        "10.01.2027": "06:51 08:22 13:16 15:40 18:01 19:27",
        "15.01.2027": "06:50 08:20 13:18 15:44 18:06 19:31",
        "20.01.2027": "06:48 08:18 13:20 15:49 18:12 19:36",
        "30.01.2027": "06:42 08:10 13:22 16:00 18:24 19:47",
        "01.06.2027": "03:32 05:28 13:07 17:05 20:36 22:23",
        "05.06.2027": "03:29 05:26 13:08 17:07 20:39 22:27",
        "08.06.2027": "03:27 05:25 13:08 17:07 20:41 22:30",
        "10.06.2027": "03:26 05:25 13:08 17:08 20:42 22:32",
    ]

    private let ankara: [String: String] = [
        "28.12.2026": "06:32 08:02 12:55 15:17 17:37 19:02",
        "29.12.2026": "06:32 08:03 12:55 15:17 17:38 19:03",
        "30.12.2026": "06:33 08:03 12:56 15:18 17:39 19:04",
        "31.12.2026": "06:33 08:03 12:56 15:19 17:40 19:05",
        "01.01.2027": "06:33 08:03 12:57 15:20 17:40 19:05",
        "02.01.2027": "06:33 08:03 12:57 15:20 17:41 19:06",
        "03.01.2027": "06:33 08:03 12:58 15:21 17:42 19:07",
    ]

    func testIstanbulMatchesDiyanet() {
        check(istanbul, at: TurkeyProvinces.istanbul)
    }

    func testAnkaraMatchesDiyanet() {
        let ankaraLocation = TurkeyProvinces.all.first { $0.plate == 6 }!
        check(ankara, at: ankaraLocation)
    }

    func testEightyOneProvinces() {
        XCTAssertEqual(TurkeyProvinces.all.count, 81)
        XCTAssertEqual(Set(TurkeyProvinces.all.compactMap(\.plate)), Set(1...81))
        XCTAssertEqual(TurkeyProvinces.nearest(latitude: 40.99, longitude: 29.03).name, "İstanbul")
        XCTAssertEqual(TurkeyProvinces.nearest(latitude: 38.50, longitude: 43.38).name, "Van")
    }

    func testUpdaterFillsAndRefreshesOnLocationChange() {
        let state = KilitState(store: InMemoryStore())
        let updater = PrayerTimeUpdater(state: state)
        let today = DayKey(year: 2026, month: 12, day: 28)

        let first = updater.update(today: today, calendar: calendar)
        XCTAssertEqual(first.count, 60)
        XCTAssertEqual(first.first?.day, today)
        XCTAssertEqual(hm(first[0].imsak), "06:49")

        state.location = TurkeyProvinces.all.first { $0.plate == 6 }!
        let second = updater.update(today: today, calendar: calendar)
        XCTAssertEqual(hm(second[0].imsak), "06:32")
        XCTAssertEqual(PrayerTimeCache(store: state.store).all().count, 60)

        // Ertesi gün: önbellek hâlâ yeterli, yeniden hesaplamadan eski günü atlar.
        let tomorrow = DayKey(year: 2026, month: 12, day: 29)
        XCTAssertEqual(updater.update(today: tomorrow, calendar: calendar).first?.day, tomorrow)
    }

    // MARK: - Yardımcılar

    private func check(_ table: [String: String], at location: PrayerLocation, file: StaticString = #filePath, line: UInt = #line) {
        var exact = 0, total = 0
        for (dateText, expected) in table {
            let d = dateText.split(separator: ".").compactMap { Int($0) }
            let day = DayKey(year: d[2], month: d[1], day: d[0])
            guard let t = calculator.times(for: day, at: location) else {
                return XCTFail("\(dateText) hesaplanamadı", file: file, line: line)
            }
            let computed = [t.imsak, t.gunes, t.ogle, t.ikindi, t.aksam, t.yatsi].map(minutes)
            let official = expected.split(separator: " ").map { part -> Int in
                let hm = part.split(separator: ":").compactMap { Int($0) }
                return hm[0] * 60 + hm[1]
            }
            for (c, o) in zip(computed, official) {
                total += 1
                if c == o { exact += 1 }
                XCTAssertLessThanOrEqual(abs(c - o), 1, "\(location.name) \(dateText): \(c) / \(o)", file: file, line: line)
            }
        }
        XCTAssertGreaterThanOrEqual(Double(exact) / Double(total), 0.8, "\(location.name): \(exact)/\(total) tam isabet", file: file, line: line)
    }

    private func minutes(_ date: Date) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return c.hour! * 60 + c.minute!
    }

    private func hm(_ date: Date) -> String {
        let m = minutes(date)
        return String(format: "%02d:%02d", m / 60, m % 60)
    }
}
