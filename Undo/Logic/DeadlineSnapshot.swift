import Foundation

/// Value-type copy of a `DeadlineItem`'s logic-relevant fields. The pure
/// logic (`DeadlineMath`, and later the notification planner, gatekeeper,
/// and stats) operates on snapshots so it can be unit-tested without a
/// SwiftData container.
struct DeadlineSnapshot: Equatable {
    var id: UUID
    var kind: DeadlineKind
    var status: DeadlineStatus
    var name: String
    var provider: String
    var amount: Double
    var currencyCode: String
    var startDate: Date
    var windowDays: Int
    /// Refund sub-state (R3): when a return was marked returned, and
    /// whether the refund has landed yet.
    var returnedAt: Date?
    var refundReceived: Bool

    init(
        id: UUID = UUID(),
        kind: DeadlineKind,
        status: DeadlineStatus = .active,
        name: String,
        provider: String = "",
        amount: Double,
        currencyCode: String = "USD",
        startDate: Date,
        windowDays: Int,
        returnedAt: Date? = nil,
        refundReceived: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.status = status
        self.name = name
        self.provider = provider
        self.amount = amount
        self.currencyCode = currencyCode
        self.startDate = startDate
        self.windowDays = windowDays
        self.returnedAt = returnedAt
        self.refundReceived = refundReceived
    }

    /// The derived deadline date for this snapshot.
    func deadline(calendar: Calendar = .current) -> Date {
        DeadlineMath.deadlineDate(start: startDate, windowDays: windowDays, calendar: calendar)
    }
}
