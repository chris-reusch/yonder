import XCTest
@testable import Yonder

/// A break every 1200 s (20 min) of screen time; 300 s (5 min) without
/// input counts as away.
final class ScheduleTests: XCTestCase {
    private func schedule() -> Schedule {
        Schedule(every: 1200, awayAfter: 300, now: 0)
    }

    func testABreakIsDueAfterTwentyMinutes() {
        var s = schedule()
        XCTAssertFalse(s.isDue(now: 1199, idle: 0))
        XCTAssertTrue(s.isDue(now: 1200, idle: 0))
    }

    func testReadingWithoutInputStillCounts() {
        var s = schedule()
        XCTAssertFalse(s.isDue(now: 600, idle: 299))
        XCTAssertTrue(s.isDue(now: 1200, idle: 299))
    }

    func testTimeAwayStartsTheCountOver() {
        var s = schedule()
        XCTAssertFalse(s.isDue(now: 1000, idle: 300))
        XCTAssertFalse(s.isDue(now: 2199, idle: 0))
        XCTAssertTrue(s.isDue(now: 2200, idle: 0))
    }

    func testAfterABreakTheNextOneIsAFullStretchAway() {
        var s = schedule()
        XCTAssertTrue(s.isDue(now: 1200, idle: 0))
        s.restart(at: 1215)
        XCTAssertEqual(s.remaining(at: 1215), 1200)
        XCTAssertFalse(s.isDue(now: 2414, idle: 0))
        XCTAssertTrue(s.isDue(now: 2415, idle: 0))
    }

    func testAPauseHoldsBreaksThenGivesAFullStretch() {
        var s = schedule()
        s.pause(until: 3600)
        XCTAssertTrue(s.isPaused(at: 1200))
        XCTAssertFalse(s.isDue(now: 1200, idle: 0))
        XCTAssertFalse(s.isDue(now: 3599, idle: 0))
        XCTAssertFalse(s.isDue(now: 3600, idle: 0))
        XCTAssertFalse(s.isPaused(at: 3600))
        XCTAssertFalse(s.isDue(now: 4799, idle: 0))
        XCTAssertTrue(s.isDue(now: 4800, idle: 0))
    }

    func testResumingEarly() {
        var s = schedule()
        s.pause(until: 3600)
        s.resume(at: 100)
        XCTAssertFalse(s.isPaused(at: 100))
        XCTAssertFalse(s.isDue(now: 1299, idle: 0))
        XCTAssertTrue(s.isDue(now: 1300, idle: 0))
    }

    func testAClockSetBackDoesntPutTheBreakOff() {
        var s = Schedule(every: 1200, awayAfter: 300, now: 10_000)
        XCTAssertFalse(s.isDue(now: 6_400, idle: 0)) // an hour back
        XCTAssertFalse(s.isDue(now: 7_599, idle: 0))
        XCTAssertTrue(s.isDue(now: 7_600, idle: 0))
    }

    func testRemaining() {
        let s = schedule()
        XCTAssertEqual(s.remaining(at: 0), 1200)
        XCTAssertEqual(s.remaining(at: 1000), 200)
        XCTAssertEqual(s.remaining(at: 5000), 0)
    }
}
