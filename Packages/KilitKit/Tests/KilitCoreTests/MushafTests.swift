import XCTest
@testable import KilitCore

final class MushafTests: XCTestCase {
    func testKnownPlaces() {
        XCTAssertEqual(Mushaf.start(ofSurah: 2), 7)
        XCTAssertEqual(Mushaf.start(ofJuz: 2), Mushaf.start(ofSurah: 2) + 141)
        XCTAssertEqual(Mushaf.page(of: Mushaf.start(ofJuz: 2)), 22)
        XCTAssertEqual(Mushaf.page(of: Mushaf.start(ofSurah: 3)), 50)
        XCTAssertEqual(Mushaf.page(of: Mushaf.start(ofSurah: 78)), 582)
        XCTAssertEqual(Mushaf.page(of: 6235), 604)
        XCTAssertEqual(Mushaf.location(of: 6235).surah, 114)
        XCTAssertEqual(Mushaf.location(of: 6235).number, 6)
    }

    func testPagesCoverEveryAyahOnce() {
        var next = 0
        for page in 1...Mushaf.pageCount {
            let range = Mushaf.ayahs(onPage: page)
            XCTAssertEqual(range.lowerBound, next)
            XCTAssertFalse(range.isEmpty)
            next = range.upperBound
        }
        XCTAssertEqual(next, Mushaf.ayahCount)
        XCTAssertEqual(Mushaf.juz(of: 6235), 30)
        XCTAssertEqual(Mushaf.juz(of: 0), 1)
    }
}
