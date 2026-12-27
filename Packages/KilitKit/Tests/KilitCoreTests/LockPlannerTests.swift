import XCTest
@testable import KilitCore

final class LockPlannerTests: XCTestCase {
    private let planner = LockPlanner()

    func testWindowsStartAtPrayerAndAreCappedByMaxDuration() {
        let days = [Fixtures.times(Fixtures.d1), Fixtures.times(Fixtures.d2)]
        let settings = LockSettings(maxLockMinutes: 45)
        let now = Fixtures.date(Fixtures.d1, 0, 0)

        let windows = planner.windows(from: days, settings: settings, now: now, limit: 100)

        // d1: 5 vakit, d2: yatsı hariç 4 vakit (ertesi gün bilinmiyor).
        XCTAssertEqual(windows.count, 9)
        let ogle = windows.first { $0.prayer == .ogle && $0.day == Fixtures.d1 }!
        XCTAssertEqual(ogle.start, Fixtures.date(Fixtures.d1, 13, 7))
        XCTAssertEqual(ogle.end, Fixtures.date(Fixtures.d1, 13, 52))
    }

    func testWindowEndsWithVakitWhenVakitIsShorterThanMax() {
        let days = [Fixtures.times(Fixtures.d1), Fixtures.times(Fixtures.d2)]
        let settings = LockSettings(maxLockMinutes: 180)
        let now = Fixtures.date(Fixtures.d1, 0, 0)

        let windows = planner.windows(from: days, settings: settings, now: now, limit: 100)

        let sabah = windows.first { $0.prayer == .sabah && $0.day == Fixtures.d1 }!
        XCTAssertEqual(sabah.end, Fixtures.date(Fixtures.d1, 8, 13), "Sabah kilidi güneşle bitmeli")
        let aksam = windows.first { $0.prayer == .aksam && $0.day == Fixtures.d1 }!
        XCTAssertEqual(aksam.end, Fixtures.date(Fixtures.d1, 19, 15), "Akşam kilidi yatsıyla bitmeli")
    }

    func testLastDayYatsiIsSkippedWithoutNextDay() {
        let days = [Fixtures.times(Fixtures.d1)]
        let now = Fixtures.date(Fixtures.d1, 0, 0)

        let windows = planner.windows(from: days, settings: LockSettings(), now: now, limit: 100)

        XCTAssertFalse(windows.contains { $0.prayer == .yatsi })
        XCTAssertEqual(windows.count, 4)
    }

    func testPastWindowsAreDroppedAndLimitApplied() {
        let days = [Fixtures.times(Fixtures.d1), Fixtures.times(Fixtures.d2)]
        let now = Fixtures.date(Fixtures.d1, 14, 0)

        let windows = planner.windows(from: days, settings: LockSettings(), now: now, limit: 3)

        XCTAssertEqual(windows.map(\.prayer), [.ikindi, .aksam, .yatsi])
    }

    func testDisabledPrayersAndDelay() {
        let days = [Fixtures.times(Fixtures.d1), Fixtures.times(Fixtures.d2)]
        let settings = LockSettings(enabledPrayers: [.ogle], delayMinutes: 10, maxLockMinutes: 30)
        let now = Fixtures.date(Fixtures.d1, 0, 0)

        let windows = planner.windows(from: days, settings: settings, now: now, limit: 100)

        XCTAssertEqual(windows.count, 2)
        XCTAssertEqual(windows[0].start, Fixtures.date(Fixtures.d1, 13, 17))
        XCTAssertEqual(windows[0].end, Fixtures.date(Fixtures.d1, 13, 47))
    }

    func testPausedWindowsAreSkipped() {
        let days = [Fixtures.times(Fixtures.d1), Fixtures.times(Fixtures.d2)]
        let settings = LockSettings(pausedUntil: Fixtures.date(Fixtures.d2, 0, 0))
        let now = Fixtures.date(Fixtures.d1, 0, 0)

        let windows = planner.windows(from: days, settings: settings, now: now, limit: 100)

        XCTAssertTrue(windows.allSatisfy { $0.day == Fixtures.d2 })
    }

    func testActiveWindow() {
        let days = [Fixtures.times(Fixtures.d1), Fixtures.times(Fixtures.d2)]
        let now = Fixtures.date(Fixtures.d1, 15, 30)

        let active = planner.activeWindow(from: days, settings: LockSettings(), now: now)

        XCTAssertEqual(active?.prayer, .ikindi)
    }

    func testActivityNameRoundTrip() {
        let w = LockWindow(prayer: .ikindi, day: Fixtures.d1,
                           start: Fixtures.date(Fixtures.d1, 15, 25), end: Fixtures.date(Fixtures.d1, 16, 10))
        XCTAssertEqual(w.activityName, "kilit.ikindi.2027-01-10")
        let parsed = LockWindow.parse(activityName: w.activityName)
        XCTAssertEqual(parsed?.prayer, .ikindi)
        XCTAssertEqual(parsed?.day, Fixtures.d1)
        XCTAssertNil(LockWindow.parse(activityName: "baska.bir.sey"))
    }
}
