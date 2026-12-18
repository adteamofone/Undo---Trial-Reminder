import XCTest
@testable import Undo

/// Tests for the pure notification planner. Written BEFORE the
/// implementation existed (TDD): against the not-yet-existing
/// `NotificationPlanner` / `PlannedAlert` types these tests could not
/// compile — that was the RED state. They first execute in Codemagic CI
/// (no local Swift toolchain).
final class NotificationPlannerTests: XCTestCase {

    /// Fixed Gregorian/UTC calendar so results don't depend on the host.
    private var utc: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    private func makeDate(_ year: Int, _ month: Int, _ day: Int,
                          hour: Int = 0, minute: Int = 0, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func at9(_ year: Int, _ month: Int, _ day: Int) -> Date {
        makeDate(year, month, day, hour: 9, in: utc)
    }

    // MARK: - Reminder schedule for a 30-day return

    func testThirtyDayReturnYieldsFourAlertsPlusNudgeAt9AM() {
        // Start Mar 1 2026, 30-day window -> deadline Mar 31.
        // Offsets [7, 3, 1, 0] fire Mar 24 / 28 / 30 / 31 at 09:00,
        // final nudge fires Apr 1 at 09:00.
        let item = DeadlineSnapshot(
            kind: .returnItem, name: "Sony headphones", provider: "Amazon",
            amount: 89, startDate: makeDate(2026, 3, 1, in: utc), windowDays: 30
        )
        let now = makeDate(2026, 3, 1, hour: 8, in: utc)
        let alerts = NotificationPlanner.plan(items: [item], isPro: true, now: now, calendar: utc)

        XCTAssertEqual(alerts.map(\.fireDate), [
            at9(2026, 3, 24), at9(2026, 3, 28), at9(2026, 3, 30), at9(2026, 3, 31), at9(2026, 4, 1),
        ])
        // IDs are unique per item+offset.
        XCTAssertEqual(Set(alerts.map(\.id)).count, alerts.count)
    }

    // MARK: - Short window (Review Focus 2)

    func testOneDayTrialYieldsConversionDayAlert() {
        // Start Mar 1, 1-day trial -> conversion date Mar 2 (R2).
        // reminderOffsets collapses to [0], so the conversion-day alert
        // must still be planned.
        let item = DeadlineSnapshot(
            kind: .trial, name: "Music App", provider: "Music App",
            amount: 11.99, startDate: makeDate(2026, 3, 1, in: utc), windowDays: 1
        )
        let now = makeDate(2026, 3, 1, hour: 8, in: utc)
        let alerts = NotificationPlanner.plan(items: [item], isPro: true, now: now, calendar: utc)

        let conversionDay = alerts.first { $0.fireDate == at9(2026, 3, 2) }
        XCTAssertNotNil(conversionDay)
        XCTAssertTrue(conversionDay?.body.contains("converts today") ?? false)
    }

    // MARK: - Backdated item (Review Focus 3)

    func testBackdatedItemYieldsNothingOnceNudgePassed() {
        // Deadline was yesterday (Mar 9); now is Mar 10 at noon, so every
        // offset fire time AND the deadline+1 nudge (today 09:00) are in
        // the past. (The R1 sweep flips such an item to .expired in the
        // manager; the planner itself must also emit nothing.)
        let item = DeadlineSnapshot(
            kind: .returnItem, name: "Jacket", provider: "Zara",
            amount: 45, startDate: makeDate(2026, 2, 7, in: utc), windowDays: 30
        )
        let now = makeDate(2026, 3, 10, hour: 12, in: utc)
        XCTAssertTrue(NotificationPlanner.plan(items: [item], isPro: true, now: now, calendar: utc).isEmpty)
    }

    // MARK: - Copy rules (Review Focus 4)

    func testTrialCopySemantics() {
        let trial = DeadlineSnapshot(
            kind: .trial, name: "Music App", provider: "Music App",
            amount: 11.99, startDate: makeDate(2026, 3, 1, in: utc), windowDays: 7
        )
        let minusOne = NotificationPlanner.alertCopy(kind: .trial, offsetDays: 1, snapshot: trial)
        XCTAssertTrue(minusOne.body.contains("cancel today"))

        let dayOf = NotificationPlanner.alertCopy(kind: .trial, offsetDays: 0, snapshot: trial)
        XCTAssertTrue(dayOf.body.contains("converts today"))
    }

    func testReturnCopyLastDaySemantics() {
        let item = DeadlineSnapshot(
            kind: .returnItem, name: "Sony headphones", provider: "Amazon",
            amount: 89, startDate: makeDate(2026, 3, 1, in: utc), windowDays: 30
        )
        let dayOf = NotificationPlanner.alertCopy(kind: .returnItem, offsetDays: 0, snapshot: item)
        XCTAssertTrue(dayOf.body.contains("Last day to return"))
        XCTAssertTrue(dayOf.body.contains("89"))

        let minusOne = NotificationPlanner.alertCopy(kind: .returnItem, offsetDays: 1, snapshot: item)
        XCTAssertTrue(minusOne.body.contains("last day"))
    }

    // MARK: - Refund check-back (R3)

    func testRefundPendingAlertFiresSevenDaysAfterReturn() {
        let returned = makeDate(2026, 3, 1, hour: 14, in: utc)
        let item = DeadlineSnapshot(
            kind: .returnItem, status: .done, name: "Shoes", provider: "Nike",
            amount: 120, startDate: makeDate(2026, 2, 20, in: utc), windowDays: 30,
            returnedAt: returned, refundReceived: false
        )
        let now = makeDate(2026, 3, 1, hour: 15, in: utc)
        let alerts = NotificationPlanner.plan(items: [item], isPro: true, now: now, calendar: utc)

        XCTAssertEqual(alerts.count, 1)
        XCTAssertEqual(alerts.first?.fireDate, at9(2026, 3, 8))
        XCTAssertEqual(alerts.first?.title, "Refund check: Shoes")
    }

    func testNoRefundCheckBackForFreeUser() {
        // Same refund-pending return as above, but the user is on the
        // free tier: the check-back is the Pro part of refund tracking
        // (R3), so the planner must emit nothing for this item.
        let returned = makeDate(2026, 3, 1, hour: 14, in: utc)
        let item = DeadlineSnapshot(
            kind: .returnItem, status: .done, name: "Shoes", provider: "Nike",
            amount: 120, startDate: makeDate(2026, 2, 20, in: utc), windowDays: 30,
            returnedAt: returned, refundReceived: false
        )
        let now = makeDate(2026, 3, 1, hour: 15, in: utc)
        XCTAssertTrue(
            NotificationPlanner.plan(items: [item], isPro: false, now: now, calendar: utc).isEmpty
        )
    }

    func testNoRefundAlertOnceRefundReceived() {
        let item = DeadlineSnapshot(
            kind: .returnItem, status: .done, name: "Shoes", provider: "Nike",
            amount: 120, startDate: makeDate(2026, 2, 20, in: utc), windowDays: 30,
            returnedAt: makeDate(2026, 3, 1, in: utc), refundReceived: true
        )
        let now = makeDate(2026, 3, 1, hour: 15, in: utc)
        XCTAssertTrue(NotificationPlanner.plan(items: [item], isPro: true, now: now, calendar: utc).isEmpty)
    }

    // MARK: - Nothing for resolved items

    func testNothingForKeptExpiredOrDoneTrial() {
        let start = makeDate(2026, 3, 1, in: utc)
        let now = makeDate(2026, 3, 1, hour: 8, in: utc)
        let kept = DeadlineSnapshot(kind: .returnItem, status: .kept, name: "A", amount: 10, startDate: start, windowDays: 30)
        let expired = DeadlineSnapshot(kind: .trial, status: .expired, name: "B", amount: 10, startDate: start, windowDays: 30)
        let doneTrial = DeadlineSnapshot(kind: .trial, status: .done, name: "C", amount: 10, startDate: start, windowDays: 30)
        XCTAssertTrue(
            NotificationPlanner.plan(items: [kept, expired, doneTrial], isPro: true, now: now, calendar: utc).isEmpty
        )
    }

    // MARK: - Cap (60, nearest-first)

    func testPlanCapsAtSixtyNearestFirst() {
        // 40 active 30-day returns: 5 candidate alerts each = 200, the
        // plan must truncate to exactly the 60 earliest.
        let start = makeDate(2026, 3, 1, in: utc)
        let items = (0..<40).map { i in
            DeadlineSnapshot(
                kind: .returnItem, name: "Item \(i)", provider: "Amazon",
                amount: 10, startDate: start, windowDays: 30
            )
        }
        let now = makeDate(2026, 3, 1, hour: 8, in: utc)
        let alerts = NotificationPlanner.plan(items: items, isPro: true, now: now, calendar: utc)

        XCTAssertEqual(alerts.count, 60)
        XCTAssertEqual(alerts.map(\.fireDate), alerts.map(\.fireDate).sorted())
        XCTAssertEqual(alerts.first?.fireDate, at9(2026, 3, 24))
    }
}
