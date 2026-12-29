import XCTest
@testable import KilitCore

final class LockPlannerTests: XCTestCase {
    func testSavedLongLocksAreShortened() {
        let state = KilitState(store: InMemoryStore())
        var long = LockSettings()
        long.delayMinutes = -150
        long.maxLockMinutes = 300
        state.settings = long
        XCTAssertEqual([state.settings.minutesBefore, state.settings.minutesAfter], [120, 60])
        XCTAssertLessThanOrEqual(state.settings.maxLockMinutes, 180)

        long.delayMinutes = 10
        long.maxLockMinutes = 30
        state.settings = long
        XCTAssertEqual([state.settings.minutesBefore, state.settings.minutesAfter], [0, 40])
    }

    func testRangeAroundPrayerTime() {
        var settings = LockSettings(enabledPrayers: [.ogle])
        settings.setRange(before: 15, after: 30)
        XCTAssertEqual([settings.minutesBefore, settings.minutesAfter], [15, 30])
        XCTAssertEqual([settings.delayMinutes, settings.maxLockMinutes], [-15, 45])

        let day = Fixtures.times(Fixtures.d1)
        let window = LockPlanner().windows(from: [day], settings: settings, now: day.imsak).first
        XCTAssertEqual(window?.start, day.ogle.addingTimeInterval(-15 * 60))
        XCTAssertEqual(window?.end, day.ogle.addingTimeInterval(30 * 60))

        // Sınırların dışındaki değerler en yakın geçerli değere çekilir.
        settings.setRange(before: 500, after: 0)
        XCTAssertEqual([settings.minutesBefore, settings.minutesAfter], [120, 15])
        for before in LockSettings.beforeChoices {
            for after in LockSettings.afterChoices {
                settings.setRange(before: before, after: after)
                XCTAssertEqual([settings.minutesBefore, settings.minutesAfter], [before, after])
            }
        }
    }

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

    func testNegativeDelayStartsBeforePrayer() {
        let days = [Fixtures.times(Fixtures.d1), Fixtures.times(Fixtures.d2)]
        let settings = LockSettings(enabledPrayers: [.ogle], delayMinutes: -15, maxLockMinutes: 45)

        let windows = planner.windows(from: days, settings: settings, now: Fixtures.date(Fixtures.d1, 0, 0))

        XCTAssertEqual(windows[0].start, Fixtures.date(Fixtures.d1, 12, 52))
        XCTAssertEqual(windows[0].end, Fixtures.date(Fixtures.d1, 13, 37))
    }

    func testEarlyLockStillCoversStartOfPrayer() {
        var settings = LockSettings(enabledPrayers: [.ogle], delayMinutes: -30, maxLockMinutes: 15)
        XCTAssertEqual(settings.maxLockMinutes, 45)
        settings.maxLockMinutes = 15

        let windows = planner.windows(from: [Fixtures.times(Fixtures.d1)], settings: settings,
                                      now: Fixtures.date(Fixtures.d1, 0, 0))

        XCTAssertEqual(windows[0].end, Fixtures.date(Fixtures.d1, 13, 22))
    }

    func testEarlyLockCutsPreviousWindowInsteadOfOverlapping() {
        let days = [Fixtures.times(Fixtures.d1), Fixtures.times(Fixtures.d2)]
        let settings = LockSettings(delayMinutes: -20, maxLockMinutes: 180)

        let windows = planner.windows(from: days, settings: settings, now: Fixtures.date(Fixtures.d1, 0, 0), limit: 100)

        for (a, b) in zip(windows, windows.dropFirst()) { XCTAssertLessThanOrEqual(a.end, b.start) }
        let aksam = windows.first { $0.prayer == .aksam }!
        XCTAssertEqual(aksam.end, Fixtures.date(Fixtures.d1, 18, 55), "Akşam kilidi yatsı kilidi başlayınca bitmeli")
    }

    func testPrayerHasNotStartedDuringEarlyLock() {
        let state = KilitState(store: InMemoryStore())
        PrayerTimeCache(store: state.store).replace(with: [Fixtures.times(Fixtures.d1)])
        let lock = ActiveLock(prayer: .ogle, day: Fixtures.d1, activityName: "kilit.ogle.2027-01-10")

        XCTAssertFalse(state.hasPrayerStarted(lock, now: Fixtures.date(Fixtures.d1, 13, 0)))
        XCTAssertTrue(state.hasPrayerStarted(lock, now: Fixtures.date(Fixtures.d1, 13, 7)))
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

    func testStartsAtMostTwoHoursBefore() {
        XCTAssertEqual(LockSettings(delayMinutes: -30).delayMinutes, -30)
        XCTAssertEqual(LockSettings(delayMinutes: -120).delayMinutes, -120)
        XCTAssertEqual(LockSettings(delayMinutes: -150).delayMinutes, -120)
    }
}
