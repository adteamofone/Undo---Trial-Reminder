import Foundation

/// Free-tier gate and derived money stats — pure functions over
/// `DeadlineSnapshot`s, so both are unit-testable without SwiftData.
///
/// Gate (R5/R6): the limit counts what will be `.active` after a save —
/// creations, backdated items that land in Overdue, and reactivations of
/// resolved items all go through `canCreate(activeCountAfterSave:isPro:)`.
enum Gatekeeper {

    /// Money totals derived from the *current* state of every item (R6):
    /// nothing is stored, so reactivating or re-resolving an item is
    /// reflected immediately and can never double-count.
    struct Stats: Equatable {
        var saved: Double
        var missed: Double
    }

    /// Whether a save that would leave `activeCountAfterSave` active
    /// deadlines is allowed. Pro users are unlimited; free users are
    /// capped at `Configuration.freeDeadlineLimit`.
    static func canCreate(activeCountAfterSave: Int, isPro: Bool) -> Bool {
        if isPro { return true }
        return activeCountAfterSave <= Configuration.freeDeadlineLimit
    }

    /// Number of items currently `.active` in the given set.
    static func activeCount(in items: [DeadlineSnapshot]) -> Int {
        items.filter { $0.status == .active }.count
    }

    /// Saved / missed totals (R3):
    /// - A cancelled trial (`.done`) counts its amount as saved.
    /// - A return (`.done`) counts as saved ONLY once its refund has
    ///   been received — a returned item whose refund is still pending
    ///   counts nothing yet.
    /// - An `.expired` item counts its amount as missed.
    /// - `.kept` and `.active` items count neither.
    static func stats(for items: [DeadlineSnapshot]) -> Stats {
        var result = Stats(saved: 0, missed: 0)
        for item in items {
            switch item.status {
            case .done:
                switch item.kind {
                case .trial:
                    result.saved += item.amount
                case .returnItem:
                    if item.refundReceived {
                        result.saved += item.amount
                    }
                }
            case .expired:
                result.missed += item.amount
            case .active, .kept:
                break
            }
        }
        return result
    }
}
