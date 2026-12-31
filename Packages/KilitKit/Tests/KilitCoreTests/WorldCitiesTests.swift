import XCTest
@testable import KilitCore

final class WorldCitiesTests: XCTestCase {
    func testEveryCountryHasValidCities() {
        for country in WorldCities.countries {
            let cities = WorldCities.cities(in: country, language: "en")
            XCTAssertFalse(cities.isEmpty, country)
            XCTAssertEqual(Set(cities.map(\.name)).count, cities.count, country)
            XCTAssertEqual(Set(cities.map(\.id)).count, cities.count, country)
            for city in cities {
                XCTAssertEqual(city.countryCode, country)
                XCTAssertTrue((-60...70).contains(city.latitude) && (-180...180).contains(city.longitude), city.name)
                XCTAssertFalse(city.name.contains("="), city.name)
            }
        }
        XCTAssertEqual(WorldCities.cities(in: "TR", language: "en").count, 81)
        XCTAssertTrue(WorldCities.cities(in: "ZZ", language: "en").isEmpty)
    }

    /// Yazımı bozuk satır sessizce atlanmasın: Almanya'nın 20, Endonezya'nın 24 şehri var.
    func testNothingIsDropped() {
        XCTAssertEqual(WorldCities.cities(in: "DE", language: "de").count, 20)
        XCTAssertEqual(WorldCities.cities(in: "ID", language: "id").count, 24)
    }

    func testArabicNames() {
        XCTAssertTrue(WorldCities.cities(in: "SA", language: "ar").contains { $0.name == "الرياض" })
        XCTAssertTrue(WorldCities.cities(in: "SA", language: "tr").contains { $0.name == "Riyadh" })
    }
}
