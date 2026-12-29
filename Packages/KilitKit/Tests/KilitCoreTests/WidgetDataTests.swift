import XCTest
@testable import KilitCore

final class WidgetDataTests: XCTestCase {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return c
    }()
    private func at(_ h: Int, _ m: Int, day: Int = 8, month: Int = 2) -> Date {
        cal.date(from: DateComponents(year: 2027, month: month, day: day, hour: h, minute: m))!
    }

    func testLockStatusMovesFromNextToLockedToNext() {
        let day = DayKey(year: 2027, month: 2, day: 8)
        let windows = [
            LockWindow(prayer: .ogle, day: day, start: at(13, 0), end: at(13, 45)),
            LockWindow(prayer: .ikindi, day: day, start: at(15, 30), end: at(16, 15)),
        ]
        let entries = LockStatusTimeline.entries(windows: windows, settings: LockSettings(), now: at(12, 0))
        XCTAssertEqual(entries.map { $0.status }, [
            .next(.ogle, at: at(13, 0)), .locked(.ogle, until: at(13, 45)),
            .next(.ikindi, at: at(15, 30)), .locked(.ikindi, until: at(16, 15)), .off,
        ])
        XCTAssertEqual(entries.map { $0.date }, [at(12, 0), at(13, 0), at(13, 45), at(15, 30), at(16, 15)])
    }

    func testLockStatusInsideWindowAndPaused() {
        let day = DayKey(year: 2027, month: 2, day: 8)
        let windows = [LockWindow(prayer: .ogle, day: day, start: at(13, 0), end: at(13, 45))]
        let inside = LockStatusTimeline.entries(windows: windows, settings: LockSettings(), now: at(13, 10))
        XCTAssertEqual(inside.first?.status, .locked(.ogle, until: at(13, 45)))

        let paused = LockSettings(pausedUntil: at(18, 0))
        XCTAssertEqual(LockStatusTimeline.entries(windows: [], settings: paused, now: at(12, 0)).map { $0.status },
                       [.paused(until: at(18, 0))])
        XCTAssertEqual(LockStatusTimeline.entries(windows: [], settings: LockSettings(), now: at(12, 0)).map { $0.status }, [.off])
    }

    func testRamadanCountdown() {
        let today = DayKey(year: 2027, month: 2, day: 8)
        let days = RamadanCalendar.days(around: today, calendar: cal)
        XCTAssertEqual(days.first, today)
        let times = DiyanetCalculator().times(from: today, days: 2, at: .fallback, calendar: cal)
        if case .sahur(_, let n) = RamadanCountdown.at(at(4, 0), today: today, ramadanDays: days, times: times, calendar: cal) {
            XCTAssertEqual(n, 1)
        } else { XCTFail("sahur bekleniyordu") }
        if case .iftar(let iftar, 1) = RamadanCountdown.at(at(12, 0), today: today, ramadanDays: days, times: times, calendar: cal) {
            XCTAssertEqual(iftar, times[0].aksam)
        } else { XCTFail("iftar bekleniyordu") }
        if case .sahur(let imsak, 2) = RamadanCountdown.at(at(22, 0), today: today, ramadanDays: days, times: times, calendar: cal) {
            XCTAssertEqual(imsak, times[1].imsak)
        } else { XCTFail("ertesi sahur bekleniyordu") }

        let before = DayKey(year: 2026, month: 12, day: 29)
        XCTAssertEqual(RamadanCountdown.at(Date(), today: before, ramadanDays: RamadanCalendar.days(around: before, calendar: cal),
                                           times: [], calendar: cal),
                       .before(days: 41, first: today))
    }

    func testWidgetVersesRoundTrip() {
        let state = KilitState(store: InMemoryStore())
        XCTAssertTrue(state.lockFeatureAvailable)
        state.lockFeatureAvailable = false
        XCTAssertFalse(state.lockFeatureAvailable)
        let v = WidgetVerse(day: DayKey(year: 2027, month: 1, day: 1), surah: 1, number: 1, arabic: "بِسْمِ", meal: nil)
        state.widgetVerses = [v]
        XCTAssertEqual(state.widgetVerses, [v])
    }
}
