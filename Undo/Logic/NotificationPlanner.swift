import Foundation

/// One notification the planner wants scheduled: a stable ID, a fire
/// date, and finished copy. Pure value type; `NotificationManager`
/// turns these into `UNNotificationRequest`s.
struct PlannedAlert: Equatable {
    var id: String
    var fireDate: Date
    var title: String
    var body: String
}

/// Pure notification planning over snapshots (testable, no
/// UserNotifications, no SwiftData).
///
/// Rules (spec Notifications + R1/R3):
/// - Active items: one alert per offset from
///   `DeadlineMath.reminderOffsets` (subset of {7, 3, 1, 0}), firing at
///   09:00 on deadline−offset, only if that moment is still in the
///   future; plus one final nudge at deadline+1 09:00.
/// - Done returns still awaiting their refund (R3): one check-back at
///   returnedAt+7, 09:00 — **Pro only.** The check-back is the paid
///   part of refund tracking (marking a refund received is free), so
///   the planner emits it only when `isPro` is true.
/// - Nothing for kept / expired items or done trials.
/// - Everything sorted by fire date, nearest-first, capped at 60 (iOS
///   allows 64 pending per app; leave headroom).
enum NotificationPlanner {

    /// Hour of day every alert fires (09:00 local).
    static let fireHour = 9
    /// Maximum pending alerts to hand to iOS.
    static let maxAlerts = 60

    static func plan(items: [DeadlineSnapshot], isPro: Bool, now: Date, calendar: Calendar = .current) -> [PlannedAlert] {
        var alerts: [PlannedAlert] = []

        for item in items {
            switch item.status {
            case .active:
                alerts += activeAlerts(for: item, now: now, calendar: calendar)
            case .done:
                // R3: the refund check-back is a Pro feature — free
                // users get no check-back alert.
                if isPro, let alert = refundCheckBack(for: item, now: now, calendar: calendar) {
                    alerts.append(alert)
                }
            case .kept, .expired:
                break
            }
        }

        alerts.sort { $0.fireDate < $1.fireDate }
        return Array(alerts.prefix(maxAlerts))
    }

    // MARK: - Per-item planning

    private static func activeAlerts(for item: DeadlineSnapshot, now: Date, calendar: Calendar) -> [PlannedAlert] {
        let deadline = item.deadline(calendar: calendar)
        var alerts: [PlannedAlert] = []

        for offset in DeadlineMath.reminderOffsets(windowDays: item.windowDays) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: deadline),
                  let fire = atFireTime(day, calendar: calendar),
                  fire > now else { continue }
            let copy = alertCopy(kind: item.kind, offsetDays: offset, snapshot: item)
            alerts.append(PlannedAlert(
                id: "\(item.id.uuidString)-offset-\(offset)",
                fireDate: fire, title: copy.title, body: copy.body
            ))
        }

        // Final nudge the day after the deadline (the item stays active,
        // in the Overdue group, until the R1 sweep at deadline+2).
        if let day = calendar.date(byAdding: .day, value: 1, to: deadline),
           let fire = atFireTime(day, calendar: calendar),
           fire > now {
            let copy = alertCopy(kind: item.kind, offsetDays: -1, snapshot: item)
            alerts.append(PlannedAlert(
                id: "\(item.id.uuidString)-nudge",
                fireDate: fire, title: copy.title, body: copy.body
            ))
        }

        return alerts
    }

    private static func refundCheckBack(for item: DeadlineSnapshot, now: Date, calendar: Calendar) -> PlannedAlert? {
        guard item.kind == .returnItem, !item.refundReceived, let returnedAt = item.returnedAt,
              let day = calendar.date(byAdding: .day, value: 7, to: returnedAt),
              let fire = atFireTime(day, calendar: calendar),
              fire > now else { return nil }
        let amount = formatAmount(item)
        let body = item.provider.isEmpty
            ? "Did the \(amount) refund for \(item.name) land? If it did, mark it received in Undo."
            : "Did the \(amount) refund from \(item.provider) for \(item.name) land? If it did, mark it received in Undo."
        return PlannedAlert(
            id: "\(item.id.uuidString)-refund",
            fireDate: fire, title: "Refund check: \(item.name)", body: body
        )
    }

    /// 09:00 on the given day (start-of-day normalised first).
    private static func atFireTime(_ day: Date, calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: fireHour, minute: 0, second: 0, of: calendar.startOfDay(for: day))
    }

    // MARK: - Copy

    /// Notification copy for one reminder. `offsetDays` is days before
    /// the deadline (7/3/1/0); −1 is the post-deadline nudge.
    ///
    /// Semantics (R2): for a return the deadline is the LAST day to act;
    /// for a trial it is the conversion (charge) date — so the trial
    /// −1-day copy says "cancel today" and the day-of copy says
    /// "converts today", never "last day to cancel".
    static func alertCopy(kind: DeadlineKind, offsetDays: Int, snapshot: DeadlineSnapshot) -> (title: String, body: String) {
        let amount = formatAmount(snapshot)
        let toProvider = snapshot.provider.isEmpty ? "" : " to \(snapshot.provider)"

        switch (kind, offsetDays) {
        case (.returnItem, 0):
            return (
                title: "Last day to return: \(snapshot.name)",
                body: "Last day to return \(snapshot.name)\(toProvider) — \(amount) back if you do."
            )
        case (.returnItem, 1):
            return (
                title: "Return deadline tomorrow: \(snapshot.name)",
                body: "Tomorrow is the last day to return \(snapshot.name)\(toProvider) — \(amount) back if you do."
            )
        case (.returnItem, -1):
            return (
                title: "Return window closed: \(snapshot.name)",
                body: "The window to return \(snapshot.name) closed yesterday. Mark it kept — or check whether a late return is still possible."
            )
        case (.returnItem, let days):
            return (
                title: "Return window: \(snapshot.name)",
                body: "\(days) days left to return \(snapshot.name)\(toProvider) — \(amount) at stake if the window closes."
            )
        case (.trial, 0):
            return (
                title: "Trial converts today: \(snapshot.name)",
                body: "\(snapshot.name) converts today and starts charging \(amount). If you're not keeping it, cancel now."
            )
        case (.trial, 1):
            return (
                title: "Trial ends tomorrow: \(snapshot.name)",
                body: "Trial ends tomorrow: \(snapshot.name) starts charging \(amount) — cancel today if you're not keeping it."
            )
        case (.trial, -1):
            return (
                title: "Trial converted: \(snapshot.name)",
                body: "Yesterday was the conversion date for \(snapshot.name) — mark it kept if you're staying, or cancel now to stop the next charge."
            )
        case (.trial, let days):
            return (
                title: "Trial ending soon: \(snapshot.name)",
                body: "\(snapshot.name)'s trial ends in \(days) days, then it starts charging \(amount). Decide before it converts."
            )
        }
    }

    /// Amount formatted in the snapshot's currency, e.g. "$89.00".
    static func formatAmount(_ snapshot: DeadlineSnapshot) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = snapshot.currencyCode
        return formatter.string(from: NSNumber(value: snapshot.amount)) ?? "\(snapshot.amount)"
    }
}
