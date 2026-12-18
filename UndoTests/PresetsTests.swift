import XCTest
@testable import Undo

final class PresetsTests: XCTestCase {

    func testFourteenStoresPresent() {
        XCTAssertEqual(Presets.stores.count, 14)
    }

    func testKnownStoreWindows() {
        XCTAssertEqual(Presets.store(named: "Amazon")?.windowDays, 30)
        XCTAssertEqual(Presets.store(named: "Target")?.windowDays, 90)
        XCTAssertEqual(Presets.store(named: "Walmart")?.windowDays, 90)
        XCTAssertEqual(Presets.store(named: "IKEA")?.windowDays, 365)
        XCTAssertEqual(Presets.store(named: "Kohl's")?.windowDays, 180)
        XCTAssertEqual(Presets.store(named: "Best Buy")?.windowDays, 15)
        XCTAssertEqual(Presets.store(named: "Apple")?.windowDays, 14)
    }

    func testLookupIsCaseInsensitive() {
        XCTAssertEqual(Presets.store(named: "amazon")?.windowDays, 30)
        XCTAssertEqual(Presets.store(named: "AMAZON")?.windowDays, 30)
        XCTAssertEqual(Presets.store(named: "AmAzOn")?.windowDays, 30)
        XCTAssertNil(Presets.store(named: "No Such Store"))
    }

    func testTrialLengthsExact() {
        XCTAssertEqual(Presets.trialLengths, [3, 7, 14, 30, 90])
    }
}
