import SwiftUI
import SwiftData
import UserNotifications

/// Active deadlines grouped by urgency (Overdue / Due today /
/// This week / Later), with a "money on the clock" header. When
/// notifications are off after onboarding, a persistent
/// NotificationsOffBanner sits above the list. The `+`
/// button and the empty-state buttons run the free-tier gate first:
/// at the limit, `onProRequired` fires instead of opening the form.
/// Rows navigate to `DeadlineDetailView`. ContentView wires
/// `onProRequired` to the real StoreKit paywall (Task 8).
struct DeadlineListView: View {
    @Query(sort: \DeadlineItem.startDate) private var items: [DeadlineItem]
    @Environment(\.scenePhase) private var scenePhase

    /// Injected from ContentView, which reads the live
    /// `StoreManager.isPro` (Task 8).
    let isPro: Bool
    /// Called when the free gate blocks an action — ContentView
    /// presents the `UpgradeView` paywall.
    var onProRequired: () -> Void = {}
    /// Called whenever the schedule should be rebuilt — on appear,
    /// on foreground, and after the add sheet dismisses. ContentView
    /// wires this to NotificationManager.refresh(for:isPro:).
    var onMutated: ([DeadlineItem]) -> Void = { _ in }

    @State private var addKind: DeadlineKind?
    /// Set when the add form's save gate blocks: the form dismisses
    /// itself without saving (R5 discard), and the paywall is
    /// presented from the sheet's `onDismiss` — a second sheet can't
    /// reliably present over the form while it's still up.
    @State private var paywallPendingAfterForm = false
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @State private var authorizationStatus: UNAuthorizationStatus = .notDetermined

    /// The notifications-off banner shows once onboarding is done and
    /// permission is denied — or was never granted ("Not now" on the
    /// priming page leaves it .notDetermined). Duezy banner rule.
    private var showsNotificationsOffBanner: Bool {
        hasCompletedOnboarding
            && (authorizationStatus == .denied || authorizationStatus == .notDetermined)
    }

    private var activeItems: [DeadlineItem] {
        items
            .filter { $0.status == .active }
            .sorted { $0.deadline < $1.deadline }
    }

    private var groupOrder: [UrgencyGroup] { [.overdue, .dueToday, .thisWeek, .later] }

    private func items(in group: UrgencyGroup) -> [DeadlineItem] {
        activeItems.filter {
            DeadlineMath.group(daysLeft: DeadlineMath.daysLeft(deadline: $0.deadline, now: Date())) == group
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if showsNotificationsOffBanner {
                NotificationsOffBanner()
                Divider()
            }

            Group {
            if items.isEmpty {
                EmptyDeadlinesView(onAdd: handleAdd)
            } else if activeItems.isEmpty {
                ContentUnavailableView(
                    "No active deadlines",
                    systemImage: "checkmark.circle",
                    description: Text("Everything is resolved. Add a new return or free trial whenever you're ready.")
                )
            } else {
                List {
                    Section {
                        HStack {
                            Text("On the clock")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(Formatting.currency(totalAtStake, code: stakeCurrencyCode))
                                .font(.headline)
                        }
                    }

                    ForEach(groupOrder, id: \.self) { group in
                        let groupItems = items(in: group)
                        if !groupItems.isEmpty {
                            Section(groupTitle(group)) {
                                ForEach(groupItems) { item in
                                    NavigationLink {
                                        DeadlineDetailView(
                                            item: item,
                                            allSnapshots: items.map { $0.snapshot() },
                                            onProRequired: onProRequired,
                                            onMutated: { onMutated(items) }
                                        )
                                    } label: {
                                        DeadlineRowView(item: item)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    handleAdd(.returnItem)
                } label: {
                    Label("Add deadline", systemImage: "plus")
                }
            }
        }
        .sheet(item: $addKind, onDismiss: {
            onMutated(items)
            if paywallPendingAfterForm {
                paywallPendingAfterForm = false
                onProRequired()
            }
        }) { kind in
            DeadlineFormView(
                preselectedKind: kind,
                existingSnapshots: items.map { $0.snapshot() },
                // Save-gate hook ONLY (the photo gate presents the
                // paywall from inside the form, so the draft survives):
                // defer the real paywall until this sheet is gone.
                onProRequired: { paywallPendingAfterForm = true }
            )
        }
        // Rebuild the notification schedule (and run the R1 expiry
        // sweep inside refresh) whenever the list appears or the app
        // returns to the foreground — deadlines roll over daily. The
        // banner's authorization status refreshes on the same triggers.
        .task {
            onMutated(items)
            await refreshAuthorizationStatus()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                onMutated(items)
                Task { await refreshAuthorizationStatus() }
            }
        }
    }

    private func refreshAuthorizationStatus() async {
        authorizationStatus = await NotificationManager.shared.authorizationStatus()
    }

    /// Sum of active amounts — the money that walks away if every
    /// deadline is missed. (v1 assumes one currency in practice; the
    /// header renders in the first active item's currency.)
    private var totalAtStake: Double {
        activeItems.reduce(0) { $0 + $1.amount }
    }

    private var stakeCurrencyCode: String {
        activeItems.first?.currencyCode ?? "USD"
    }

    private func groupTitle(_ group: UrgencyGroup) -> String {
        switch group {
        case .overdue: "Overdue"
        case .dueToday: "Due today"
        case .thisWeek: "This week"
        case .later: "Later"
        }
    }

    /// Free-tier gate (R5): the new item would be active after save,
    /// so it counts. Blocked → paywall hook; allowed → form.
    private func handleAdd(_ kind: DeadlineKind) {
        let activeAfterSave = Gatekeeper.activeCount(in: items.map { $0.snapshot() }) + 1
        if Gatekeeper.canCreate(activeCountAfterSave: activeAfterSave, isPro: isPro) {
            addKind = kind
        } else {
            onProRequired()
        }
    }
}
