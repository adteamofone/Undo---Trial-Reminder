import XCTest
@testable import Undo

/// Tests for the free-tier gate and the derived money stats. Written
/// BEFORE the implementation existed (TDD): against the not-yet-existing
/// `Gatekeeper` type these tests could not compile — that was the RED
/// state. They first execute in Codemagic CI (no local Swift toolchain).
///
/// Rules under test (spec builder-check resolutions R3/R5/R6):
/// - Gate: a non-Pro user may have at most `Configuration.freeDeadlineLimit`
///   (5) active deadlines after a save; Pro is unlimited. The gate counts
///   what will be `.active` after the save, reactivations included.
/// - Saved: a cancelled trial counts its amount; a return counts ONLY
///   once its refund has been received (R3).
/// - Missed: expired items count their amount. Kept items count neither.
/// - Stats are always derived from current states (R6): an item moved
///   back to `.active` contributes nothing until it is resolved again.
final class GatekeeperTests: XCTestCase {

    private func makeSnapshot(
        kind: DeadlineKind,
        status: DeadlineStatus,
        amount: Double,
        returnedAt: Date? = nil,
        refundReceived: Bool = false
    ) -> DeadlineSnapshot {
        DeadlineSnapshot(
            kind: kind,
            status: status,
            name: "Test item",
            provider: "Test provider",
            amount: amount,
            startDate: Date(timeIntervalSince1970: 1_767_225_600), // 2026-01-01 UTC
            windowDays: 30,
            returnedAt: returnedAt,
            refundReceived: refundReceived
        )
    }

    // MARK: - canCreate

    func testGateAllowsFifthActiveDeadline() {
        XCTAssertTrue(Gatekeeper.canCreate(activeCountAfterSave: 5, isPro: false))
    }

    func testGateBlocksSixthActiveDeadline() {
        XCTAssertFalse(Gatekeeper.canCreate(activeCountAfterSave: 6, isPro: false))
    }

    func testGateAllowsProAtNinetyNine() {
        XCTAssertTrue(Gatekeeper.canCreate(activeCountAfterSave: 99, isPro: true))
    }

    func testGateLimitMatchesConfiguration() {
        let limit = Configuration.freeDeadlineLimit
        XCTAssertTrue(Gatekeeper.canCreate(activeCountAfterSave: limit, isPro: false))
        XCTAssertFalse(Gatekeeper.canCreate(activeCountAfterSave: limit + 1, isPro: false))
    }

    // MARK: - activeCount

    func testActiveCountCountsOnlyActive() {
        let items = [
            makeSnapshot(kind: .trial, status: .active, amount: 10),
            makeSnapshot(kind: .returnItem, status: .active, amount: 20),
            makeSnapshot(kind: .trial, status: .done, amount: 30),
            makeSnapshot(kind: .returnItem, status: .kept, amount: 40),
            makeSnapshot(kind: .returnItem, status: .expired, amount: 50),
        ]
        XCTAssertEqual(Gatekeeper.activeCount(in: items), 2)
    }

    func testActiveCountEmptyIsZero() {
        XCTAssertEqual(Gatekeeper.activeCount(in: []), 0)
    }

    // MARK: - stats: saved

    func testCancelledTrialCountsAsSaved() {
        let stats = Gatekeeper.stats(for: [
            makeSnapshot(kind: .trial, status: .done, amount: 11.99),
        ])
        XCTAssertEqual(stats.saved, 11.99, accuracy: 0.001)
        XCTAssertEqual(stats.missed, 0, accuracy: 0.001)
    }

    func testReturnedButRefundedNotYetCountsNothing() {
        // R3: the money is not back yet, so it is not "saved".
        let stats = Gatekeeper.stats(for: [
            makeSnapshot(
                kind: .returnItem, status: .done, amount: 89,
                returnedAt: Date(timeIntervalSince1970: 1_767_225_600),
                refundReceived: false
            ),
        ])
        XCTAssertEqual(stats.saved, 0, accuracy: 0.001)
        XCTAssertEqual(stats.missed, 0, accuracy: 0.001)
    }

    func testRefundedReturnCountsAsSaved() {
        let stats = Gatekeeper.stats(for: [
            makeSnapshot(
                kind: .returnItem, status: .done, amount: 89,
                returnedAt: Date(timeIntervalSince1970: 1_767_225_600),
                refundReceived: true
            ),
        ])
        XCTAssertEqual(stats.saved, 89, accuracy: 0.001)
        XCTAssertEqual(stats.missed, 0, accuracy: 0.001)
    }

    // MARK: - stats: missed and neither

    func testExpiredCountsAsMissed() {
        let stats = Gatekeeper.stats(for: [
            makeSnapshot(kind: .returnItem, status: .expired, amount: 45),
        ])
        XCTAssertEqual(stats.missed, 45, accuracy: 0.001)
        XCTAssertEqual(stats.saved, 0, accuracy: 0.001)
    }

    func testKeptCountsNeither() {
        let stats = Gatekeeper.stats(for: [
            makeSnapshot(kind: .returnItem, status: .kept, amount: 89),
            makeSnapshot(kind: .trial, status: .kept, amount: 11.99),
        ])
        XCTAssertEqual(stats.saved, 0, accuracy: 0.001)
        XCTAssertEqual(stats.missed, 0, accuracy: 0.001)
    }

    func testActiveCountsNeither() {
        let stats = Gatekeeper.stats(for: [
            makeSnapshot(kind: .trial, status: .active, amount: 11.99),
            makeSnapshot(kind: .returnItem, status: .active, amount: 89),
        ])
        XCTAssertEqual(stats.saved, 0, accuracy: 0.001)
        XCTAssertEqual(stats.missed, 0, accuracy: 0.001)
    }

    func testReactivatedTrialCountsNothingUntilResolvedAgain() {
        // Review Focus 5 / R6: a trial that was done and then moved back
        // to active must drop out of "Saved" — stats follow current state.
        let stats = Gatekeeper.stats(for: [
            makeSnapshot(kind: .trial, status: .active, amount: 11.99),
        ])
        XCTAssertEqual(stats.saved, 0, accuracy: 0.001)
        XCTAssertEqual(stats.missed, 0, accuracy: 0.001)
    }

    // MARK: - stats: aggregation

    func testStatsAggregateAcrossItems() {
        let stats = Gatekeeper.stats(for: [
            makeSnapshot(kind: .trial, status: .done, amount: 11.99),
            makeSnapshot(
                kind: .returnItem, status: .done, amount: 89,
                returnedAt: Date(timeIntervalSince1970: 1_767_225_600),
                refundReceived: true
            ),
            makeSnapshot(
                kind: .returnItem, status: .done, amount: 25,
                returnedAt: Date(timeIntervalSince1970: 1_767_225_600),
                refundReceived: false
            ),
            makeSnapshot(kind: .trial, status: .expired, amount: 45),
            makeSnapshot(kind: .returnItem, status: .kept, amount: 60),
            makeSnapshot(kind: .trial, status: .active, amount: 9.99),
        ])
        XCTAssertEqual(stats.saved, 100.99, accuracy: 0.001)
        XCTAssertEqual(stats.missed, 45, accuracy: 0.001)
    }

    func testStatsEmptyIsZero() {
        let stats = Gatekeeper.stats(for: [])
        XCTAssertEqual(stats, Gatekeeper.Stats(saved: 0, missed: 0))
    }
}
