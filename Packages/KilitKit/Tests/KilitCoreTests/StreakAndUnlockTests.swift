import XCTest
@testable import KilitCore

final class StreakTests: XCTestCase {
    private let cal = Fixtures.calendar
    private let all = Set(Prayer.allCases)

    private func day(_ offset: Int) -> DayKey {
        Fixtures.d1.adding(days: offset, calendar: cal)!
    }

    func testFullDaysCount() {
        var log = PrayerLog()
        for o in -3...0 { for p in Prayer.allCases { log.markCompleted(p, on: day(o)) } }
        let streak = StreakCalculator().currentStreak(log: log, enabled: all, today: day(0), calendar: cal)
        XCTAssertEqual(streak, 4)
    }

    func testIncompleteTodayDoesNotBreakStreak() {
        var log = PrayerLog()
        for o in -2...(-1) { for p in Prayer.allCases { log.markCompleted(p, on: day(o)) } }
        log.markCompleted(.sabah, on: day(0))
        let streak = StreakCalculator().currentStreak(log: log, enabled: all, today: day(0), calendar: cal)
        XCTAssertEqual(streak, 2)
    }

    func testOneMissedPrayerIsForgivenOncePerWeek() {
        var log = PrayerLog()
        for o in -5...(-1) { for p in Prayer.allCases { log.markCompleted(p, on: day(o)) } }
        log.unmark(.yatsi, on: day(-2))
        log.unmark(.ogle, on: day(-4))
        let streak = StreakCalculator().currentStreak(log: log, enabled: all, today: day(0), calendar: cal)
        // -1 tam, -2 affedildi, -3 tam; -4'te ikinci kayıp, hak 7 gün dolmadan kullanılmıştı.
        XCTAssertEqual(streak, 3)
    }

    func testTwoMissedPrayersBreakStreak() {
        var log = PrayerLog()
        for p in Prayer.allCases { log.markCompleted(p, on: day(-1)) }
        log.markCompleted(.sabah, on: day(-2))
        log.markCompleted(.ogle, on: day(-2))
        log.markCompleted(.ikindi, on: day(-2))
        let streak = StreakCalculator().currentStreak(log: log, enabled: all, today: day(0), calendar: cal)
        XCTAssertEqual(streak, 1)
    }

    func testOnlyEnabledPrayersCount() {
        var log = PrayerLog()
        log.markCompleted(.ogle, on: day(-1))
        log.markCompleted(.ogle, on: day(-2))
        let streak = StreakCalculator().currentStreak(log: log, enabled: [.ogle], today: day(0), calendar: cal)
        // -1 ve -2 kılındı, -3 telafi hakkıyla sayıldı, -4'te seri bitti.
        XCTAssertEqual(streak, 3)
    }
}

final class EmergencyUnlockTests: XCTestCase {
    func testDailyLimitAndReset() {
        let cal = Fixtures.calendar
        let state = KilitState(store: InMemoryStore())
        let morning = Fixtures.date(Fixtures.d1, 9, 0)

        XCTAssertTrue(state.useEmergencyUnlock(now: morning, calendar: cal))
        XCTAssertTrue(state.useEmergencyUnlock(now: morning.addingTimeInterval(60), calendar: cal))
        XCTAssertTrue(state.useEmergencyUnlock(now: morning.addingTimeInterval(120), calendar: cal))
        XCTAssertFalse(state.useEmergencyUnlock(now: morning.addingTimeInterval(180), calendar: cal))

        let nextDay = Fixtures.date(Fixtures.d2, 9, 0)
        XCTAssertTrue(state.useEmergencyUnlock(now: nextDay, calendar: cal))
    }

    func testStrictModeAllowsOne() {
        let cal = Fixtures.calendar
        let state = KilitState(store: InMemoryStore())
        state.settings = LockSettings(strictMode: true)
        let now = Fixtures.date(Fixtures.d1, 9, 0)

        XCTAssertTrue(state.useEmergencyUnlock(now: now, calendar: cal))
        XCTAssertFalse(state.useEmergencyUnlock(now: now.addingTimeInterval(60), calendar: cal))
    }
}

final class StateAndCacheTests: XCTestCase {
    func testStateRoundTrip() {
        let state = KilitState(store: InMemoryStore())
        XCTAssertFalse(state.hasCompletedOnboarding)
        state.hasCompletedOnboarding = true
        state.markCompleted(.aksam, on: Fixtures.d1)
        state.activeLock = ActiveLock(prayer: .aksam, day: Fixtures.d1, activityName: "kilit.aksam.2027-01-10")

        XCTAssertTrue(state.hasCompletedOnboarding)
        XCTAssertTrue(state.log.isCompleted(.aksam, on: Fixtures.d1))
        XCTAssertEqual(state.activeLock?.prayer, .aksam)

        state.activeLock = nil
        XCTAssertNil(state.activeLock)
    }

    func testCacheMergeReplacesAndPrunes() async throws {
        let cache = PrayerTimeCache(store: InMemoryStore())
        cache.merge([Fixtures.times(Fixtures.d1)])
        cache.merge([Fixtures.times(Fixtures.d1), Fixtures.times(Fixtures.d2)], keepFrom: Fixtures.d2)

        let all = cache.all()
        XCTAssertEqual(all.map(\.day), [Fixtures.d2])
        let fetched = try await cache.prayerTimes(for: [Fixtures.d1, Fixtures.d2])
        XCTAssertEqual(fetched.count, 1)
    }
}
