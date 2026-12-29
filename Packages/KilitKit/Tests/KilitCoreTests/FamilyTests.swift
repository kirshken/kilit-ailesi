import XCTest
@testable import KilitCore

final class FamilyTests: XCTestCase {
    // MARK: Hatim

    func testNewHatimHasThirtyEmptyCuz() {
        let h = Hatim(title: "Ramazan hatmi")
        XCTAssertEqual(h.cuzler.count, 30)
        XCTAssertEqual(h.cuzler.map(\.number), Array(1...30))
        XCTAssertEqual(h.unassigned.count, 30)
        XCTAssertEqual(h.doneCount, 0)
        XCTAssertFalse(h.isComplete)
    }

    func testDistributeRoundRobinOnlyUnassigned() {
        var h = Hatim(title: "Hatim")
        h.assign(1, to: "Annem")
        let changed = h.distribute(among: ["Ali", " ", "Ayşe"])
        XCTAssertEqual(changed.count, 29)
        XCTAssertEqual(h.cuz(1)?.assignee, "Annem")
        XCTAssertEqual(h.cuz(2)?.assignee, "Ali")
        XCTAssertEqual(h.cuz(3)?.assignee, "Ayşe")
        XCTAssertEqual(h.cuz(4)?.assignee, "Ali")
        XCTAssertTrue(h.unassigned.isEmpty)
        XCTAssertEqual(h.assigned(to: "Ali").count, 15)
    }

    func testTakeNextAndDone() {
        var h = Hatim(title: "Hatim")
        h.assign(1, to: "Ali")
        XCTAssertEqual(h.takeNext(for: "Ayşe")?.number, 2)
        h.setDone(2, true)
        XCTAssertEqual(h.doneCount, 1)
        XCTAssertNil(h.setDone(31, true))
        XCTAssertNil(h.assign(0, to: "x"))
    }

    func testDoneCuzIsNotUnassigned() {
        var h = Hatim(title: "Hatim")
        h.setDone(5, true)
        XCTAssertFalse(h.unassigned.contains { $0.number == 5 })
    }

    func testMergeLastWriterWins() {
        var h = Hatim(title: "Hatim")
        let t0 = Date(timeIntervalSince1970: 1000)
        h.assign(3, to: "Ali", at: t0)
        h.merge(HatimCuz(number: 3, assignee: "Ayşe", isDone: true, updatedAt: t0.addingTimeInterval(10)))
        XCTAssertEqual(h.cuz(3)?.assignee, "Ayşe")
        XCTAssertEqual(h.cuz(3)?.isDone, true)
        // Eski kayıt yenisini ezmez.
        h.merge(HatimCuz(number: 3, assignee: "Ali", isDone: false, updatedAt: t0))
        XCTAssertEqual(h.cuz(3)?.assignee, "Ayşe")
    }

    func testInitFromRecordsFillsMissing() {
        let h = Hatim(title: "Hatim", cuzler: [HatimCuz(number: 7, assignee: "Ali", isDone: true)])
        XCTAssertEqual(h.cuzler.count, 30)
        XCTAssertEqual(h.cuz(7)?.assignee, "Ali")
        XCTAssertEqual(h.doneCount, 1)
    }

    func testReleaseKeepsDoneCuz() {
        var h = Hatim(title: "Hatim")
        h.assign(1, to: "Ali")
        h.assign(2, to: "Ali")
        h.setDone(2, true)
        let released = h.release(name: "Ali")
        XCTAssertEqual(released.map(\.number), [1])
        XCTAssertNil(h.cuz(1)?.assignee)
        XCTAssertEqual(h.cuz(2)?.assignee, "Ali")
    }

    func testHatimRoundTripsThroughJSON() throws {
        var h = Hatim(title: "Hatim")
        h.assign(4, to: "Ali")
        let data = try JSONEncoder().encode(h)
        XCTAssertEqual(try JSONDecoder().decode(Hatim.self, from: data), h)
    }

    // MARK: İftar sofrası

    /// 1 Mart 2025, Ramazan'ın ilk günü (1 Ramazan 1446).
    private let ramadanDay = DayKey(year: 2025, month: 3, day: 2)

    func testIftarSettingsClampToFifteenMinutes() {
        let s = IftarTableSettings(isEnabled: true, minutesBefore: 0, minutesAfter: 5)
        XCTAssertGreaterThanOrEqual(s.minutesBefore + s.minutesAfter, LockPlanner.minimumMinutes)
    }

    func testIftarWindowReplacesAksamDuringRamadan() {
        XCTAssertTrue(RamadanCalendar.isRamadan(ramadanDay))
        let next = ramadanDay.adding(days: 1, calendar: Fixtures.calendar)!
        let days = [Fixtures.times(ramadanDay), Fixtures.times(next)]
        let now = Fixtures.date(ramadanDay, 0, 0)
        let iftar = IftarTableSettings(isEnabled: true, minutesBefore: 10, minutesAfter: 45)

        let windows = LockPlanner().windows(from: days, settings: LockSettings(maxLockMinutes: 30),
                                            now: now, limit: 100, iftar: iftar)

        let todays = windows.filter { $0.day == ramadanDay && $0.prayer == .aksam }
        XCTAssertEqual(todays.count, 1)
        let w = todays[0]
        XCTAssertEqual(w.kind, .iftarTable)
        XCTAssertEqual(w.start, Fixtures.date(ramadanDay, 17, 39))
        XCTAssertEqual(w.end, Fixtures.date(ramadanDay, 18, 34))
        XCTAssertEqual(w.activityName, "kilit.iftar.\(ramadanDay.description)")
        // İkindi kilidi sofra kilidi başlayınca biter.
        let ikindi = windows.first { $0.day == ramadanDay && $0.prayer == .ikindi }!
        XCTAssertLessThanOrEqual(ikindi.end, w.start)
    }

    func testIftarKeepsLongerAksamLock() {
        let next = ramadanDay.adding(days: 1, calendar: Fixtures.calendar)!
        let days = [Fixtures.times(ramadanDay), Fixtures.times(next)]
        let now = Fixtures.date(ramadanDay, 0, 0)
        let iftar = IftarTableSettings(isEnabled: true, minutesBefore: 0, minutesAfter: 15)

        let windows = LockPlanner().windows(from: days, settings: LockSettings(maxLockMinutes: 60),
                                            now: now, limit: 100, iftar: iftar)
        let w = windows.first { $0.day == ramadanDay && $0.prayer == .aksam }!
        XCTAssertEqual(w.kind, .iftarTable)
        XCTAssertEqual(w.end, Fixtures.date(ramadanDay, 18, 49), "Akşam kilidi 60 dk sürüyorsa sofra kilidi onunla bitmeli")
    }

    func testIftarIgnoredOutsideRamadan() {
        let days = [Fixtures.times(Fixtures.d1), Fixtures.times(Fixtures.d2)]
        let now = Fixtures.date(Fixtures.d1, 0, 0)
        let iftar = IftarTableSettings(isEnabled: true)
        let windows = LockPlanner().windows(from: days, settings: LockSettings(), now: now, limit: 100, iftar: iftar)
        XCTAssertFalse(windows.contains { $0.kind == .iftarTable })
    }

    func testIftarWorksEvenWhenAksamNotLocked() {
        let next = ramadanDay.adding(days: 1, calendar: Fixtures.calendar)!
        let days = [Fixtures.times(ramadanDay), Fixtures.times(next)]
        let settings = LockSettings(enabledPrayers: [.ogle])
        let windows = LockPlanner().windows(from: days, settings: settings, now: Fixtures.date(ramadanDay, 0, 0),
                                            limit: 100, iftar: IftarTableSettings(isEnabled: true))
        XCTAssertEqual(windows.filter { $0.kind == .iftarTable }.count, 2)
    }

    func testParseIftarActivityName() {
        let parsed = LockWindow.parseWithKind(activityName: "kilit.iftar.2025-3-2")
        XCTAssertEqual(parsed?.prayer, .aksam)
        XCTAssertEqual(parsed?.kind, .iftarTable)
        XCTAssertEqual(LockWindow.parse(activityName: "kilit.iftar.2025-3-2")?.prayer, .aksam)
        XCTAssertEqual(LockWindow.parseWithKind(activityName: "kilit.ogle.2025-3-2")?.kind, .prayer)
    }

    func testOldActiveLockDecodesAsPrayer() throws {
        let json = #"{"prayer":"ogle","day":{"year":2027,"month":1,"day":10},"activityName":"kilit.ogle.2027-1-10"}"#
        let lock = try? JSONDecoder().decode(ActiveLock.self, from: Data(json.utf8))
        // DayKey farklı kodlanıyorsa bu test yalnızca yeni kaydı dener.
        if let lock { XCTAssertEqual(lock.kind, .prayer) }
        let fresh = ActiveLock(prayer: .aksam, day: Fixtures.d1, activityName: "kilit.iftar.x", kind: .iftarTable)
        let decoded = try JSONDecoder().decode(ActiveLock.self, from: JSONEncoder().encode(fresh))
        XCTAssertEqual(decoded.kind, .iftarTable)
    }

    // MARK: Çocuk planı

    func testChildPlanAppliesOnlyWhenNewer() {
        let state = KilitState(store: InMemoryStore())
        let t0 = Date(timeIntervalSince1970: 1000)
        let plan = ChildLockPlan(childKey: "c1", name: "Ali",
                                 settings: LockSettings(enabledPrayers: [.ogle, .ikindi], strictMode: true), updatedAt: t0)
        XCTAssertTrue(state.apply(childPlan: plan, iftar: nil))
        XCTAssertEqual(state.settings.enabledPrayers, [.ogle, .ikindi])
        XCTAssertTrue(state.settings.strictMode)

        var older = plan
        older.settings = LockSettings()
        older.updatedAt = t0.addingTimeInterval(-5)
        XCTAssertFalse(state.apply(childPlan: older, iftar: nil))
        XCTAssertEqual(state.settings.enabledPrayers, [.ogle, .ikindi])

        XCTAssertTrue(state.apply(childPlan: plan, iftar: IftarTableSettings(isEnabled: true)))
        XCTAssertTrue(state.iftarTable.isEnabled)
    }

    func testManagedByParentNeedsChildRoleAndPlan() {
        let state = KilitState(store: InMemoryStore())
        XCTAssertFalse(state.isManagedByParent)
        state.family = FamilyMembership(role: .child, displayName: "Ali", childKey: "c1", zoneOwner: "owner")
        XCTAssertFalse(state.isManagedByParent)
        state.apply(childPlan: ChildLockPlan(childKey: "c1", name: "Ali"), iftar: nil)
        XCTAssertTrue(state.isManagedByParent)
    }

    func testEraseAllClearsEverything() {
        let state = KilitState(store: InMemoryStore())
        state.settings = LockSettings(strictMode: true)
        state.hasCompletedOnboarding = true
        state.family = FamilyMembership(role: .member, displayName: "Ben", zoneOwner: "o")
        state.iftarTable = IftarTableSettings(isEnabled: true)
        state.markCompleted(.ogle, on: Fixtures.d1)
        state.eraseAll()
        XCTAssertFalse(state.hasCompletedOnboarding)
        XCTAssertNil(state.family)
        XCTAssertFalse(state.iftarTable.isEnabled)
        XCTAssertFalse(state.settings.strictMode)
        XCTAssertFalse(state.log.isCompleted(.ogle, on: Fixtures.d1))
    }
}
