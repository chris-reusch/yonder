import XCTest
@testable import Yonder

final class TimingsTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite = ""

    override func setUp() {
        suite = "yonder-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    func testTheStandardTimingsWhenNothingIsSet() {
        XCTAssertEqual(Timings(defaults), Timings.standardValues)
        Timings.register(in: defaults)
        XCTAssertEqual(Timings(defaults), Timings.standardValues)
    }

    func testSetTimingsAreReadInSeconds() {
        defaults.set(30, forKey: Timings.everyKey)
        defaults.set(20, forKey: Timings.lengthKey)
        defaults.set(10, forKey: Timings.awayKey)
        let t = Timings(defaults)
        XCTAssertEqual(t.every, 30 * 60)
        XCTAssertEqual(t.length, 20)
        XCTAssertEqual(t.awayAfter, 10 * 60)
    }

    func testAStepperValueIsADoubleAndStillCounts() {
        defaults.set(25.0, forKey: Timings.everyKey)
        XCTAssertEqual(Timings(defaults).every, 25 * 60)
    }

    func testValuesOutsideTheirRangeAreBroughtBack() {
        defaults.set(0, forKey: Timings.everyKey)
        defaults.set(10_000, forKey: Timings.lengthKey)
        defaults.set(-3, forKey: Timings.awayKey)
        let t = Timings(defaults)
        XCTAssertEqual(t.every, 60)
        XCTAssertEqual(t.length, 300)
        XCTAssertEqual(t.awayAfter, 60)
    }

    func testTheChimeIsOffUntilTurnedOn() {
        Timings.register(in: defaults)
        XCTAssertFalse(Timings(defaults).chime)
        defaults.set(true, forKey: Timings.chimeKey)
        XCTAssertTrue(Timings(defaults).chime)
    }

    func testSomethingThatIsntANumberIsIgnored() {
        defaults.set("soon", forKey: Timings.everyKey)
        XCTAssertEqual(Timings(defaults).every, 20 * 60)
    }
}

private extension Timings {
    /// 20 minutes, 15 seconds, 5 minutes, no chime.
    static var standardValues: Timings {
        var t = Timings(UserDefaults(suiteName: "yonder-tests-empty-\(UUID().uuidString)")!)
        t.every = 20 * 60
        t.length = 15
        t.awayAfter = 5 * 60
        t.chime = false
        return t
    }
}
