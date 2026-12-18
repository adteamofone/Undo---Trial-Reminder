import Foundation

/// A store's standard return window, offered as a starting point in the
/// add form. Guidance, not truth: the form always lets the user override
/// the days, and policies change — notes flag the common exceptions.
struct StorePreset: Equatable {
    let name: String
    let windowDays: Int
    let note: String
}

/// Pure data presets: store return windows and common trial lengths.
enum Presets {

    static let stores: [StorePreset] = [
        StorePreset(name: "Amazon", windowDays: 30,
                    note: "Most items; some categories differ — check your order."),
        StorePreset(name: "Target", windowDays: 90,
                    note: "90 days for most items; electronics are shorter."),
        StorePreset(name: "Walmart", windowDays: 90,
                    note: "90 days for most items; electronics are shorter."),
        StorePreset(name: "Best Buy", windowDays: 15,
                    note: "15 days standard; longer for paid membership tiers."),
        StorePreset(name: "Costco", windowDays: 90,
                    note: "90 days for electronics; most other items have no set limit — 90 is a safe reminder."),
        StorePreset(name: "Apple", windowDays: 14,
                    note: "14 days for Apple Store purchases."),
        StorePreset(name: "Nike", windowDays: 60,
                    note: "60 days; worn items accepted within the window."),
        StorePreset(name: "IKEA", windowDays: 365,
                    note: "365 days with receipt; mattresses differ."),
        StorePreset(name: "Home Depot", windowDays: 90,
                    note: "90 days for most items."),
        StorePreset(name: "Lowe's", windowDays: 90,
                    note: "90 days for most items; some categories are 30–48 hours."),
        StorePreset(name: "Kohl's", windowDays: 180,
                    note: "180 days with receipt for most items."),
        StorePreset(name: "Macy's", windowDays: 30,
                    note: "30 days for most items."),
        StorePreset(name: "Zara", windowDays: 30,
                    note: "30 days from purchase/receipt."),
        StorePreset(name: "H&M", windowDays: 30,
                    note: "30 days for most items."),
    ]

    /// Common free-trial lengths, offered as quick chips in the form.
    static let trialLengths: [Int] = [3, 7, 14, 30, 90]

    /// Case-insensitive preset lookup by store name.
    static func store(named name: String) -> StorePreset? {
        let needle = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return stores.first { $0.name.caseInsensitiveCompare(needle) == .orderedSame }
    }
}
