import Foundation

/// Urgency bucket for a deadline, derived from its days-left count.
enum UrgencyGroup: String, Codable, CaseIterable, Equatable {
    case overdue
    case dueToday
    case thisWeek
    case later
}

/// Pure calendar math for money-back deadlines. The deadline is *derived,
/// never stored*: `deadline = startOfDay(startDate) + windowDays`.
///
/// Semantics (spec R2): for a return, the deadline date is the LAST day to
/// return; for a trial, it is the conversion (charge) date. All math is
/// `Calendar` day arithmetic (DST-safe) — never seconds.
enum DeadlineMath {

    /// Start-of-day of `start`, plus `windowDays` calendar days.
    static func deadlineDate(start: Date, windowDays: Int, calendar: Calendar = .current) -> Date {
        let day0 = calendar.startOfDay(for: start)
        return calendar.date(byAdding: .day, value: windowDays, to: day0) ?? day0
    }

    /// Whole calendar days from `now` until `deadline` (negative = past).
    static func daysLeft(deadline: Date, now: Date, calendar: Calendar = .current) -> Int {
        let from = calendar.startOfDay(for: now)
        let to = calendar.startOfDay(for: deadline)
        return calendar.dateComponents([.day], from: from, to: to).day ?? 0
    }

    /// Urgency bucket for a days-left count.
    static func group(daysLeft: Int) -> UrgencyGroup {
        switch daysLeft {
        case ..<0: return .overdue
        case 0: return .dueToday
        case 1...7: return .thisWeek
        default: return .later
        }
    }

    /// Reminder offsets (days before the deadline) that make sense for a
    /// window: the subset of {7, 3, 1, 0} strictly smaller than the window,
    /// always at least the day-of offset.
    static func reminderOffsets(windowDays: Int) -> [Int] {
        let offsets = [7, 3, 1, 0].filter { $0 < windowDays }
        return offsets.isEmpty ? [0] : offsets
    }

    /// R1 sweep rule: an item stays active (in the Overdue group) on its
    /// deadline day and the day after; from the start of deadline+2 it
    /// should flip to `.expired`.
    static func shouldExpire(now: Date, deadline: Date, calendar: Calendar = .current) -> Bool {
        let today = calendar.startOfDay(for: now)
        let lastActiveDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: deadline))
            ?? calendar.startOfDay(for: deadline)
        return today > lastActiveDay
    }
}
