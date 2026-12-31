import XCTest
@testable import KilitCore

final class GoalsTests: XCTestCase {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return c
    }()
    private let today = DayKey(year: 2026, month: 12, day: 31)

    func testPaceStaysTheSameWhileReading() {
        XCTAssertEqual(HatimPace.pagesPerDay(page: 1, readToday: 0, days: 68), 9)
        XCTAssertEqual(HatimPace.pagesPerDay(page: 5, readToday: 4, days: 68), 9)
        XCTAssertEqual(HatimPace.pagesPerDay(page: 604, readToday: 0, days: 10), 1)
        XCTAssertEqual(HatimPace.pagesPerDay(page: 1, readToday: 0, days: 0), 604)
    }

    func testDaysUntilBayramAndKadir() {
        let ramadan = RamadanCalendar.days(around: today, calendar: calendar)
        let bayram = HatimPace.days(until: .bayram, today: today, ramadan: ramadan, calendar: calendar)
        let kadir = HatimPace.days(until: .kadir, today: today, ramadan: ramadan, calendar: calendar)
        XCTAssertEqual(bayram - kadir, ramadan.count - 26)
        XCTAssertGreaterThan(kadir, 60)
    }

    func testThreeMonths() {
        let ramadan = RamadanCalendar.days(around: today, calendar: calendar)
        let months = ThreeMonths.months(before: ramadan, calendar: calendar)
        XCTAssertEqual(months.map(\.hijriMonth), [7, 8, 9])
        XCTAssertTrue(months[0].days.contains(today))
        XCTAssertTrue(months.allSatisfy { (29...30).contains($0.days.count) })
    }

    func testCountsTicksAndCoding() throws {
        var book = GoalBook()
        book.add(Goal(id: "a", kind: .zikir, amount: 100))
        book.add(Goal(id: "b", kind: .zikir, amount: 33))
        XCTAssertEqual(book.goals.count, 1)
        book.record(.zikir, 2, on: today)
        book.record(.zikir, -5, on: today)
        XCTAssertEqual(book.count(.zikir, on: today), 0)
        book.record(.kaza, 3, on: today)
        book.toggle("a", on: today)
        let copy = try JSONDecoder().decode(GoalBook.self, from: JSONEncoder().encode(book))
        XCTAssertEqual(copy, book)
        XCTAssertTrue(copy.isTicked("a", on: today))
        for i in 1...80 { book.record(.kaza, 1, on: today.adding(days: i, calendar: calendar)!) }
        XCTAssertEqual(book.count(.kaza, on: today), 0)
        XCTAssertEqual(book.count(.kaza, on: today.adding(days: 80, calendar: calendar)!), 1)
    }

    func testCustomZikirAndUndo() throws {
        // Eski sürümün kaydı da okunur.
        let old = #"{"selectedID":"subhanallah","counts":{"subhanallah":32},"rounds":{}}"#
        var state = try JSONDecoder().decode(ZikirState.self, from: Data(old.utf8))
        XCTAssertTrue(state.increment())
        XCTAssertTrue(state.undo())
        XCTAssertEqual(state.count("subhanallah"), 32)
        XCTAssertEqual(state.rounds["subhanallah"], 0)
        let mine = state.addCustom(name: "  Yâ Latîf ", target: 129)
        XCTAssertEqual(state.selected.name, "Yâ Latîf")
        XCTAssertFalse(state.undo())
        state.removeCustom(mine!.id)
        XCTAssertEqual(state.selected, Zikir.presets[0])
        XCTAssertNil(state.addCustom(name: " ", target: 33))
    }
}
