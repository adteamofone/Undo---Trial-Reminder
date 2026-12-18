import Foundation
import SwiftData
import UserNotifications

/// On-device notification engine — the heart of Undo. Duezy's
/// rebuild-all pattern, adapted: every time items change (or the app
/// becomes active), cancel all pending Undo notifications and
/// re-schedule from scratch by running the pure `NotificationPlanner`
/// over snapshots. Idempotent, crash-safe, simple to reason about.
///
/// Before scheduling, the R1 sweep runs: an active item stays active on
/// its deadline day and the day after (so the deadline+1 nudge can
/// fire); from deadline+2 it flips to `.expired` here, moves to History,
/// and counts as missed.
///
/// No server, no push certificates — pure local notifications.
@MainActor
final class NotificationManager {
    static let shared = NotificationManager()
    private init() {}

    private let center = UNUserNotificationCenter.current()

    // MARK: - Authorization

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    /// Asks iOS for notification permission. The permission-first
    /// onboarding UI decides *when* to call this.
    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .badge, .sound])
        } catch {
            return false
        }
    }

    // MARK: - Scheduling

    /// Sweep expired items, then rebuild the entire pending
    /// schedule from the given items. `isPro` is the caller's live
    /// entitlement: the planner gates the Pro-only refund check-back
    /// (R3) on it, so every rebuild must pass the current value.
    func refresh(for items: [DeadlineItem], isPro: Bool) async {
        sweepExpired(items)

        center.removeAllPendingNotificationRequests()

        let status = await authorizationStatus()
        guard status == .authorized || status == .provisional else { return }

        let alerts = NotificationPlanner.plan(items: items.map { $0.snapshot() }, isPro: isPro, now: Date())
        for alert in alerts {
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body
            content.sound = .default

            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute],
                from: alert.fireDate
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(
                identifier: alert.id,
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    // MARK: - R1 expiry sweep

    /// Flip active items past their grace day (deadline+1) to `.expired`
    /// and persist, using the model context the items belong to.
    /// `resolvedAt` is stamped with the flip moment: History sorts and
    /// dates resolved items by it, so a swept item must not fall back
    /// to its creation date.
    private func sweepExpired(_ items: [DeadlineItem]) {
        let now = Date()
        var flipped = false
        for item in items where item.status == .active {
            if DeadlineMath.shouldExpire(now: now, deadline: item.deadline) {
                item.status = .expired
                item.resolvedAt = now
                flipped = true
            }
        }
        if flipped, let context = items.first?.modelContext {
            try? context.save()
        }
    }
}
