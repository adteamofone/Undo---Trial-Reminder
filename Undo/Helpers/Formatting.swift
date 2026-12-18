import Foundation

/// Display formatting shared by the list, history, and (later) the
/// detail view. Pure functions — no view state lives here.
enum Formatting {

    /// "$89.00" — locale-aware currency rendering for an item amount.
    static func currency(_ amount: Double, code: String) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        return formatter.string(from: NSNumber(value: amount)) ?? "\(code) \(amount)"
    }

    /// Big days-left label for a row. Wording follows the kind (spec R2):
    /// a trial's deadline is its conversion date, so trial labels speak
    /// "converts"; a return's deadline is its last return day.
    ///
    /// - daysLeft > 1:  return "3 days left" · trial "Converts in 3 days"
    /// - daysLeft == 1: return "1 day left" · trial "Converts tomorrow"
    /// - daysLeft == 0: return "Due today" · trial "Converts today"
    /// - daysLeft < 0:  return "2 days over" · trial "Converted 2 days ago"
    static func daysLeftLabel(daysLeft: Int, kind: DeadlineKind) -> String {
        switch kind {
        case .returnItem:
            switch daysLeft {
            case ..<0:
                return abs(daysLeft) == 1 ? "1 day over" : "\(abs(daysLeft)) days over"
            case 0:
                return "Due today"
            case 1:
                return "1 day left"
            default:
                return "\(daysLeft) days left"
            }
        case .trial:
            switch daysLeft {
            case ..<0:
                return abs(daysLeft) == 1 ? "Converted 1 day ago" : "Converted \(abs(daysLeft)) days ago"
            case 0:
                return "Converts today"
            case 1:
                return "Converts tomorrow"
            default:
                return "Converts in \(daysLeft) days"
            }
        }
    }

    /// Short deadline date for rows: "Fri, Dec 25". The weekday is always
    /// computed from the date, never hand-written.
    static func deadlineDate(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}
