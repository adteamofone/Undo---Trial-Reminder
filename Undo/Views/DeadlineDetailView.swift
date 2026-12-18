import SwiftData
import SwiftUI

/// Detail screen for one deadline: every field, the big days-left
/// status, and the lifecycle actions.
///
/// - Active return: "Mark returned" (done + returnedAt, refund still
///   pending per R3), "I kept it" (kept).
/// - Active trial: "Mark cancelled" (done), "I kept it" (kept).
/// - Done return awaiting refund: "Refund received" (R3).
/// - Any resolved item (R6): "Edit", "Move back to active"
///   (gate-checked like creation), "Delete". For an *expired* item
///   "Move back to active" opens the edit form instead of flipping
///   in place: its deadline is in the past, so the R1 sweep would
///   flip it straight back to `.expired` on the next refresh;
///   moving the dates into a live window reactivates it on save.
///
/// Existing photos stay viewable even if Pro lapsed (R5); adding or
/// replacing goes through the form, which gates on tap. Every mutation
/// calls `onMutated` so ContentView can rebuild notifications.
struct DeadlineDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    /// Live entitlement for the reactivation gate. Read from the
    /// environment (Task 8 fix round 1): a value snapshot goes stale
    /// if the user buys Pro from the paywall this gate presents.
    @EnvironmentObject private var storeManager: StoreManager

    let item: DeadlineItem
    /// Snapshots of every known item, for the reactivation gate count.
    var allSnapshots: [DeadlineSnapshot] = []
    /// Called when a gate blocks. Task 8 presents the paywall.
    var onProRequired: () -> Void = {}
    /// Called after every mutation so the schedule can be rebuilt.
    var onMutated: () -> Void = {}

    @State private var showingEditForm = false
    /// Set when the edit form's save gate blocks (an expired item
    /// being reactivated into a live window): the form dismisses
    /// itself without saving, and the paywall is presented from the
    /// sheet's `onDismiss` — a second sheet can't reliably present
    /// over the form while it's still up (same pattern as the list).
    @State private var paywallPendingAfterEditForm = false
    @State private var confirmingDelete = false

    private var daysLeft: Int {
        DeadlineMath.daysLeft(deadline: item.deadline, now: Date())
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: kindIcon)
                            .foregroundStyle(.secondary)
                        Text(statusHeadline)
                            .font(.title3)
                            .bold()
                    }
                    Text(Formatting.currency(item.amount, code: item.currencyCode))
                        .font(.title2)
                        .bold()
                    Text(deadlineLine)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section("Details") {
                LabeledContent(item.kind == .returnItem ? "Item" : "Service", value: item.name)
                if !item.provider.isEmpty {
                    LabeledContent(item.kind == .returnItem ? "Store" : "Service", value: item.provider)
                }
                LabeledContent("Amount", value: Formatting.currency(item.amount, code: item.currencyCode))
                LabeledContent(startDateLabel, value: item.startDate.formatted(date: .abbreviated, time: .omitted))
                LabeledContent("Window", value: windowText)
                LabeledContent("Deadline", value: item.deadline.formatted(date: .abbreviated, time: .omitted))
                LabeledContent("Status", value: item.status.displayName)
                if item.kind == .returnItem, let returnedAt = item.returnedAt {
                    LabeledContent("Returned", value: returnedAt.formatted(date: .abbreviated, time: .omitted))
                    LabeledContent(
                        "Refund",
                        value: item.refundReceived
                            ? "Received\(refundReceivedSuffix)"
                            : "Pending"
                    )
                }
            }

            if item.kind == .trial, !item.cancelURL.isEmpty {
                Section("Cancelling") {
                    if let url = URL(string: item.cancelURL) {
                        Link("Open cancel page", destination: url)
                    } else {
                        Text(item.cancelURL)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if !item.notes.isEmpty {
                Section(item.kind == .trial ? "How to cancel" : "Notes") {
                    Text(item.notes)
                }
            }

            if let photoData = item.photoData, let image = UIImage(data: photoData) {
                Section("Photo") {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 240)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }

            actionsSection

            Section {
                Button("Delete deadline", role: .destructive) {
                    confirmingDelete = true
                }
            }
        }
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Edit") { showingEditForm = true }
            }
        }
        .sheet(isPresented: $showingEditForm, onDismiss: {
            onMutated()
            if paywallPendingAfterEditForm {
                paywallPendingAfterEditForm = false
                onProRequired()
            }
        }) {
            DeadlineFormView(
                item: item,
                existingSnapshots: allSnapshots,
                // Save-gate hook only (see `paywallPendingAfterEditForm`):
                // defer the real paywall until this sheet is gone.
                onProRequired: { paywallPendingAfterEditForm = true }
            )
        }
        .confirmationDialog(
            "Delete this deadline?",
            isPresented: $confirmingDelete,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                modelContext.delete(item)
                onMutated()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the deadline and its history. This can't be undone.")
        }
    }

    // MARK: - Header text

    private var kindIcon: String {
        switch item.kind {
        case .returnItem: "arrow.uturn.backward"
        case .trial: "hourglass"
        }
    }

    /// Big status line: live countdown while active; outcome once
    /// resolved (expired items read as missed, matching History).
    private var statusHeadline: String {
        switch item.status {
        case .active:
            return Formatting.daysLeftLabel(daysLeft: daysLeft, kind: item.kind)
        case .done:
            switch item.kind {
            case .returnItem:
                return item.refundReceived ? "Returned · refund received" : "Returned · refund pending"
            case .trial:
                return "Cancelled in time"
            }
        case .kept:
            return "Kept"
        case .expired:
            return "Missed"
        }
    }

    private var deadlineLine: String {
        let date = Formatting.deadlineDate(item.deadline)
        switch item.kind {
        case .returnItem: return "Last day to return: \(date)"
        case .trial: return "Converts: \(date)"
        }
    }

    private var startDateLabel: String {
        item.kind == .returnItem ? "Date you got it" : "Trial started"
    }

    /// "30 days (Amazon preset)" vs "45 days (set by you)": whether the
    /// current window still matches the provider's preset.
    private var windowText: String {
        if item.kind == .returnItem,
           let preset = Presets.store(named: item.provider),
           preset.windowDays == item.windowDays {
            return "\(item.windowDays) days (\(preset.name) preset)"
        }
        return "\(item.windowDays) days (set by you)"
    }

    private var refundReceivedSuffix: String {
        guard let date = item.refundReceivedAt else { return "" }
        return " · \(date.formatted(date: .abbreviated, time: .omitted))"
    }

    // MARK: - Actions

    @ViewBuilder
    private var actionsSection: some View {
        switch item.status {
        case .active:
            Section("Actions") {
                if item.kind == .returnItem {
                    Button("Mark returned") { markReturned() }
                    Button("I kept it") { markKept() }
                } else {
                    Button("Mark cancelled") { markCancelled() }
                    Button("I kept it") { markKept() }
                }
            }
        case .done where item.kind == .returnItem && !item.refundReceived:
            Section("Refund") {
                Button("Refund received") { markRefundReceived() }
                Button("Move back to active") { reactivate() }
            }
        case .done, .kept:
            Section("Actions") {
                Button("Move back to active") { reactivate() }
            }
        case .expired:
            Section("Actions") {
                // NOT reactivate(): the deadline is past, so the R1
                // sweep would re-expire the item on the next refresh.
                // The form route lets the user move the dates first;
                // saving into a live window reactivates (gate-checked).
                Button("Move back to active") { showingEditForm = true }
            }
        }
    }

    // MARK: - Mutations (each one rebuilds notifications via onMutated)

    /// R3: a returned item enters the refund-pending sub-state.
    private func markReturned() {
        let now = Date()
        item.status = .done
        item.returnedAt = now
        item.resolvedAt = now
        item.refundReceived = false
        item.refundReceivedAt = nil
        onMutated()
    }

    private func markCancelled() {
        item.status = .done
        item.resolvedAt = Date()
        onMutated()
    }

    private func markKept() {
        item.status = .kept
        item.resolvedAt = Date()
        onMutated()
    }

    /// R3: the refund landed — only now does a return count as Saved.
    private func markRefundReceived() {
        item.refundReceived = true
        item.refundReceivedAt = Date()
        onMutated()
    }

    /// R6: reactivation runs the same gate as creation — the item will
    /// be active after the move, so it counts. Blocked → paywall hook,
    /// no state change. Refund sub-state resets: the item is back in
    /// hand, not returned.
    private func reactivate() {
        let activeAfterSave = Gatekeeper.activeCount(in: allSnapshots) + 1
        guard Gatekeeper.canCreate(activeCountAfterSave: activeAfterSave, isPro: storeManager.isPro) else {
            onProRequired()
            return
        }
        item.status = .active
        item.resolvedAt = nil
        item.returnedAt = nil
        item.refundReceived = false
        item.refundReceivedAt = nil
        onMutated()
    }
}
