import SwiftUI
import SwiftData

/// Resolved + expired deadlines, newest resolved first, under a
/// Saved / Missed stats header. Stats are derived from the current
/// item states on every render (R6) — never stored — via
/// `Gatekeeper.stats`, so reactivating an item (Task 6) moves its
/// money back out of "Saved" automatically.
struct HistoryListView: View {
    @Query(sort: \DeadlineItem.startDate) private var items: [DeadlineItem]

    /// Injected from ContentView's placeholder for now; Task 8 swaps
    /// it for StoreManager.isPro.
    var isPro: Bool = false
    /// Called when the free gate blocks a reactivation (Task 8: paywall).
    var onProRequired: () -> Void = {}
    /// Called after a detail mutation so ContentView can rebuild the
    /// notification schedule.
    var onMutated: ([DeadlineItem]) -> Void = { _ in }

    private var resolvedItems: [DeadlineItem] {
        items
            .filter { $0.status != .active }
            .sorted { ($0.resolvedAt ?? $0.createdAt) > ($1.resolvedAt ?? $1.createdAt) }
    }

    private var stats: Gatekeeper.Stats {
        Gatekeeper.stats(for: resolvedItems.map { $0.snapshot() })
    }

    var body: some View {
        Group {
            if resolvedItems.isEmpty {
                ContentUnavailableView(
                    "No history yet",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Returned, cancelled, kept, and missed deadlines land here.")
                )
            } else {
                List {
                    Section {
                        HStack(spacing: 24) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Saved so far")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Text(Formatting.currency(stats.saved, code: statsCurrencyCode))
                                    .font(.title3)
                                    .bold()
                                    .foregroundStyle(.green)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Missed")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Text(Formatting.currency(stats.missed, code: statsCurrencyCode))
                                    .font(.title3)
                                    .bold()
                                    .foregroundStyle(.red)
                            }
                            Spacer()
                        }
                    }

                    Section {
                        ForEach(resolvedItems) { item in
                            NavigationLink {
                                DeadlineDetailView(
                                    item: item,
                                    allSnapshots: items.map { $0.snapshot() },
                                    onProRequired: onProRequired,
                                    onMutated: { onMutated(items) }
                                )
                            } label: {
                                HistoryRowView(item: item)
                            }
                        }
                    }
                }
            }
        }
    }

    private var statsCurrencyCode: String {
        resolvedItems.first?.currencyCode ?? "USD"
    }
}

/// One history row: outcome wording per status/kind, the amount
/// (muted red for missed money), and the "Refund pending" badge for
/// a done return whose refund hasn't arrived yet (R3).
private struct HistoryRowView: View {
    let item: DeadlineItem

    /// R3 badge condition — exactly: done return, refund outstanding.
    private var showsRefundPending: Bool {
        item.status == .done && item.kind == .returnItem && !item.refundReceived
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: kindIcon)
                .foregroundStyle(.secondary)
                .imageScale(.large)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.headline)
                Text(secondaryText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if showsRefundPending {
                    Text("Refund pending")
                        .font(.caption)
                        .bold()
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.12))
                        .clipShape(Capsule())
                }
            }

            Spacer()

            Text(Formatting.currency(item.amount, code: item.currencyCode))
                .font(.headline)
                // Both branches must be Color: .primary alone is a
                // HierarchicalShapeStyle, which can't ternary with Color.
                .foregroundStyle(item.status == .expired ? Color.red.opacity(0.7) : Color.primary)
        }
        .contentShape(Rectangle())
    }

    private var kindIcon: String {
        switch item.kind {
        case .returnItem: "arrow.uturn.backward"
        case .trial: "hourglass"
        }
    }

    /// "Returned · Oct 20" / "Cancelled · Oct 20" / "Kept" /
    /// "Missed · Oct 20" — resolved date shown when we have one.
    private var secondaryText: String {
        let outcome: String
        switch item.status {
        case .done:
            outcome = switch item.kind {
            case .returnItem: item.refundReceived ? "Returned · refunded" : "Returned"
            case .trial: "Cancelled"
            }
        case .kept:
            outcome = "Kept"
        case .expired:
            outcome = "Missed"
        case .active:
            outcome = ""
        }
        guard let resolvedAt = item.resolvedAt else { return outcome }
        let date = resolvedAt.formatted(.dateTime.month(.abbreviated).day())
        return outcome.isEmpty ? date : "\(outcome) · \(date)"
    }
}
