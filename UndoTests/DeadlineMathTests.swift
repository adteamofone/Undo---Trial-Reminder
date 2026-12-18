import XCTest
@testable import Undo

/// Tests for the pure deadline math. Written BEFORE the implementation
/// existed (TDD): against the not-yet-existing `DeadlineMath` /
/// `UrgencyGroup` types these tests could not compile — that was the RED
/// state. They first execute in Codemagic CI (no local Swift toolchain).
final class DeadlineMathTests: XCTestCase {

    /// Fixed Gregorian/UTC calendar so results don't depend on the host.
    private var utc: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    private func makeDate(_ year: Int, _ month: Int, _ day: Int,
                          hour: Int = 0, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    // MARK: - deadlineDate

    func testDeadlineAcrossMonthBoundary() {
        // Start Jan 30 2026 (with a time-of-day, to prove start-of-day
        // normalisation), 30-day window → Mar 1 2026.
        let start = makeDate(2026, 1, 30, hour: 15, in: utc)
        let deadline = DeadlineMath.deadlineDate(start: start, windowDays: 30, calendar: utc)
        XCTAssertEqual(deadline, makeDate(2026, 3, 1, in: utc))
    }

    func testDeadlineAcrossDSTWeek() {
        // US DST begins Mar 8 2026. Calendar-day math must land on Mar 13
        // even though Mar 8 has 23 hours in America/New_York; second-based
        // math (7 × 86400) would land an hour late.
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = TimeZone(identifier: "America/New_York")!
        let start = makeDate(2026, 3, 6, in: newYork)
        let deadline = DeadlineMath.deadlineDate(start: start, windowDays: 7, calendar: newYork)
        XCTAssertEqual(deadline, makeDate(2026, 3, 13, in: newYork))
    }

    // MARK: - daysLeft

    func testDaysLeftSigns() {
        let deadline = makeDate(2026, 3, 10, in: utc)
        XCTAssertEqual(
            DeadlineMath.daysLeft(deadline: deadline, now: makeDate(2026, 3, 8, in: utc), calendar: utc),
            2
        )
        // Same calendar day, later time-of-day → still 0.
        XCTAssertEqual(
            DeadlineMath.daysLeft(deadline: deadline, now: makeDate(2026, 3, 10, hour: 15, in: utc), calendar: utc),
            0
        )
        XCTAssertEqual(
            DeadlineMath.daysLeft(deadline: deadline, now: makeDate(2026, 3, 12, in: utc), calendar: utc),
            -2
        )
    }

    // MARK: - group boundaries

    func testGroupBoundaries() {
        XCTAssertEqual(DeadlineMath.group(daysLeft: -1), .overdue)
        XCTAssertEqual(DeadlineMath.group(daysLeft: 0), .dueToday)
        XCTAssertEqual(DeadlineMath.group(daysLeft: 1), .thisWeek)
        XCTAssertEqual(DeadlineMath.group(daysLeft: 7), .thisWeek)
        XCTAssertEqual(DeadlineMath.group(daysLeft: 8), .later)
    }

    // MARK: - reminderOffsets

    func testReminderOffsets() {
        XCTAssertEqual(DeadlineMath.reminderOffsets(windowDays: 30), [7, 3, 1, 0])
        XCTAssertEqual(DeadlineMath.reminderOffsets(windowDays: 7), [3, 1, 0])
        XCTAssertEqual(DeadlineMath.reminderOffsets(windowDays: 3), [1, 0])
        XCTAssertEqual(DeadlineMath.reminderOffsets(windowDays: 1), [0])
    }

    // MARK: - shouldExpire (R1: stays active through deadline+1)

    func testShouldExpire() {
        let deadline = makeDate(2026, 3, 10, in: utc)
        XCTAssertFalse(
            DeadlineMath.shouldExpire(now: makeDate(2026, 3, 10, in: utc), deadline: deadline, calendar: utc)
        )
        XCTAssertFalse(
            DeadlineMath.shouldExpire(now: makeDate(2026, 3, 11, in: utc), deadline: deadline, calendar: utc)
        )
        XCTAssertTrue(
            DeadlineMath.shouldExpire(now: makeDate(2026, 3, 12, in: utc), deadline: deadline, calendar: utc)
        )
    }
}
