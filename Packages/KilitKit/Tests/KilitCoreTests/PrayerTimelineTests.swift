import XCTest
@testable import KilitCore

final class PrayerTimelineTests: XCTestCase {
    private let days = [Fixtures.times(Fixtures.d1), Fixtures.times(Fixtures.d2)]

    func testStartsWithCurrentSpanAndContinuesWithoutGaps() {
        let t = days[0]
        let spans = PrayerTimeline.spans(days: days, now: t.ogle.addingTimeInterval(60), limit: 20)
        XCTAssertEqual(spans.map(\.next), [.ikindi, .aksam, .yatsi, .imsak, .gunes, .ogle, .ikindi, .aksam, .yatsi])
        XCTAssertEqual(spans.first?.start, t.ogle)
        for (a, b) in zip(spans, spans.dropFirst()) { XCTAssertEqual(a.end, b.start) }
    }

    func testMovesOnExactlyAtPrayerTimeAndCrossesMidnight() {
        let first = PrayerTimeline.spans(days: days, now: days[0].ogle, limit: 1)
        XCTAssertEqual(first.map(\.next), [.ikindi])
        let night = PrayerTimeline.spans(days: days, now: days[0].yatsi, limit: 1)[0]
        XCTAssertEqual(night.next, .imsak)
        XCTAssertEqual(night.end, days[1].imsak)
        XCTAssertEqual(night.day.day, Fixtures.d2)
    }
}
