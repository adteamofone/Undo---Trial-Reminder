import Foundation
import SwiftData

/// What kind of money-back deadline this is.
enum DeadlineKind: String, Codable, CaseIterable, Identifiable {
    case returnItem = "return"
    case trial

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .returnItem: "Return"
        case .trial: "Free trial"
        }
    }
}

/// Lifecycle of a deadline. `done` = undone in time (returned / cancelled);
/// `kept` = the user chose to keep the item or let the trial convert;
/// `expired` = the deadline passed while still active (swept per R1).
enum DeadlineStatus: String, Codable, CaseIterable, Identifiable {
    case active
    case done
    case kept
    case expired

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .active: "Active"
        case .done: "Done"
        case .kept: "Kept"
        case .expired: "Missed"
        }
    }
}

/// A money-back deadline: a return window (physical product) or a free
/// trial (subscription/digital). The deadline itself is never stored —
/// derive it with `DeadlineMath.deadlineDate(start:windowDays:)`.
@Model
final class DeadlineItem {
    var id: UUID
    /// Stored as a raw string — SwiftData-safe. Use the `kind` accessor.
    var kindRaw: String
    var name: String
    /// Store or service ("Amazon", "Spotify"); preset name or free text.
    var provider: String
    /// Money at stake: item price for a return; price after the trial
    /// converts for a trial.
    var amount: Double
    var currencyCode: String
    /// Return: date the item was received. Trial: trial start date (R2).
    var startDate: Date
    /// Return window / trial length in days.
    var windowDays: Int
    /// Stored as a raw string — SwiftData-safe. Use the `status` accessor.
    var statusRaw: String
    /// Trials: how/where to cancel. Returns: order number, return method.
    var notes: String
    /// Trials only: where to cancel (URL pasted by the user). "" if unused.
    var cancelURL: String
    /// Receipt/item photo (Pro), compressed; external storage (R3/R5).
    @Attribute(.externalStorage) var photoData: Data?
    var createdAt: Date
    var resolvedAt: Date?
    /// Refund sub-state for returns (R3): set when marked returned.
    var returnedAt: Date?
    var refundReceived: Bool
    var refundReceivedAt: Date?

    var kind: DeadlineKind {
        get { DeadlineKind(rawValue: kindRaw) ?? .returnItem }
        set { kindRaw = newValue.rawValue }
    }

    var status: DeadlineStatus {
        get { DeadlineStatus(rawValue: statusRaw) ?? .active }
        set { statusRaw = newValue.rawValue }
    }

    init(
        name: String,
        kind: DeadlineKind = .returnItem,
        provider: String = "",
        amount: Double,
        currencyCode: String = "USD",
        startDate: Date = Date(),
        windowDays: Int,
        notes: String = "",
        cancelURL: String = ""
    ) {
        self.id = UUID()
        self.kindRaw = kind.rawValue
        self.name = name
        self.provider = provider
        self.amount = amount
        self.currencyCode = currencyCode
        self.startDate = startDate
        self.windowDays = max(windowDays, 1)
        self.statusRaw = DeadlineStatus.active.rawValue
        self.notes = notes
        self.cancelURL = cancelURL
        self.photoData = nil
        self.createdAt = Date()
        self.resolvedAt = nil
        self.returnedAt = nil
        self.refundReceived = false
        self.refundReceivedAt = nil
    }
}

extension DeadlineItem {
    /// The derived deadline date (see `DeadlineMath`). Convenience for UI
    /// and notification code; never stored.
    var deadline: Date {
        DeadlineMath.deadlineDate(start: startDate, windowDays: windowDays)
    }

    /// Value copy of the fields the pure logic (planner, gatekeeper,
    /// stats) needs, so that logic stays testable without SwiftData.
    func snapshot() -> DeadlineSnapshot {
        DeadlineSnapshot(
            id: id,
            kind: kind,
            status: status,
            name: name,
            provider: provider,
            amount: amount,
            currencyCode: currencyCode,
            startDate: startDate,
            windowDays: windowDays,
            returnedAt: returnedAt,
            refundReceived: refundReceived
        )
    }
}
