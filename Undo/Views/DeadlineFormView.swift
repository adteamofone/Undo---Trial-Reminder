import PhotosUI
import SwiftData
import SwiftUI

/// Add / edit form for a deadline. `item == nil` means add mode; the
/// same view handles editing (R6 — resolved items stay editable).
///
/// Free-tier gate (R5): saving a NEW item that would be active runs
/// `Gatekeeper.canCreate` first; when blocked, `onProRequired` fires,
/// nothing is saved, and the form dismisses itself — the pending item
/// is discarded, never written. (The presenter defers the paywall
/// until this sheet is gone; see DeadlineListView.) The same gate,
/// same blocked behaviour, applies to the one edit that changes
/// status: saving an *expired* item whose new dates form a live
/// window reactivates it, so it counts as a creation.
/// The photo control is gated ON TAP: a non-Pro tapping "Add photo"
/// gets the paywall (`UpgradeView`, presented from inside the form so
/// the draft survives), never the picker; saving is never blocked by
/// photo state, and deleting a photo is always allowed.
struct DeadlineFormView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    /// Live entitlement for the photo gate + save gate. Read from
    /// the environment (Task 8 fix round 1): a value snapshot taken
    /// when the sheet opens goes stale if the user buys Pro from the
    /// in-form paywall — the gates must see the purchase immediately.
    @EnvironmentObject private var storeManager: StoreManager

    /// The item being edited, or nil in add mode.
    private var existingItem: DeadlineItem?
    /// Snapshots of every known item, for the save-time gate count.
    var existingSnapshots: [DeadlineSnapshot] = []
    /// Called when the SAVE gate blocks. The presenter turns this
    /// into the paywall (after this sheet dismisses — see
    /// DeadlineListView). The photo gate does not use this hook; it
    /// presents `UpgradeView` from inside the form instead.
    var onProRequired: () -> Void = {}

    @State private var kind: DeadlineKind
    @State private var name: String
    @State private var provider: String
    @State private var amountText: String
    @State private var startDate: Date
    @State private var windowDays: Int
    @State private var notes: String
    @State private var cancelURL: String
    @State private var photoData: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var showingPhotoPicker = false
    /// Paywall presented from inside the form (photo gate, Task 8) so
    /// dismissing it returns to the untouched draft.
    @State private var showingUpgrade = false

    init(
        item: DeadlineItem? = nil,
        preselectedKind: DeadlineKind = .returnItem,
        existingSnapshots: [DeadlineSnapshot] = [],
        onProRequired: @escaping () -> Void = {}
    ) {
        self.existingItem = item
        self.existingSnapshots = existingSnapshots
        self.onProRequired = onProRequired
        _kind = State(initialValue: item?.kind ?? preselectedKind)
        _name = State(initialValue: item?.name ?? "")
        _provider = State(initialValue: item?.provider ?? "")
        _amountText = State(initialValue: item.map { plainAmount($0.amount) } ?? "")
        _startDate = State(initialValue: item?.startDate ?? Date())
        _windowDays = State(initialValue: item?.windowDays ?? Self.defaultWindowDays(for: item?.kind ?? preselectedKind))
        _notes = State(initialValue: item?.notes ?? "")
        _cancelURL = State(initialValue: item?.cancelURL ?? "")
        _photoData = State(initialValue: item?.photoData)
    }

    private static func defaultWindowDays(for kind: DeadlineKind) -> Int {
        switch kind {
        case .returnItem: 30
        case .trial: 7
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $kind) {
                        ForEach(DeadlineKind.allCases) { kind in
                            Text(kind.displayName).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section(kind == .returnItem ? "Item" : "Service") {
                    TextField(kind == .returnItem ? "Item name" : "Service name", text: $name)
                    HStack {
                        TextField(amountLabel, text: $amountText)
                            .keyboardType(.decimalPad)
                        Text(Locale.current.currency?.identifier ?? "USD")
                            .foregroundStyle(.secondary)
                    }
                }

                Section(providerLabel) {
                    TextField(providerLabel, text: $provider)
                        .autocorrectionDisabled(false)
                    if kind == .returnItem {
                        presetSuggestions
                        if let preset = matchedPreset {
                            Text(preset.note)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section(startDateLabel) {
                    DatePicker(
                        startDateLabel,
                        selection: $startDate,
                        in: ...Date(),
                        displayedComponents: .date
                    )
                    if kind == .returnItem {
                        Text("Most stores count the window from delivery — check your receipt.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Window") {
                    windowChips
                    Stepper("Window: \(windowDays) days", value: $windowDays, in: 1...730)
                }

                Section {
                    Text(previewText)
                        .font(.headline)
                } header: {
                    Text("Deadline")
                }

                if kind == .trial {
                    Section("Cancelling") {
                        TextField("Cancel URL (optional)", text: $cancelURL)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("How to cancel", text: $notes, axis: .vertical)
                            .lineLimit(2...4)
                    }
                } else {
                    Section("Receipt / item photo") {
                        photoControls
                    }
                    Section("Notes") {
                        TextField("Order # / notes", text: $notes, axis: .vertical)
                            .lineLimit(2...4)
                    }
                }
            }
            .navigationTitle(existingItem == nil ? "Add deadline" : "Edit deadline")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(!isValid)
                }
            }
            .sheet(isPresented: $showingUpgrade) {
                UpgradeView()
            }
            .photosPicker(isPresented: $showingPhotoPicker, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let processed = PhotoProcessor.process(photoData: data) {
                        photoData = processed
                    }
                    photoItem = nil
                }
            }
        }
    }

    // MARK: - Kind-adaptive labels (spec: "Item" vs "Service", etc.)

    private var amountLabel: String {
        kind == .returnItem ? "Price" : "Price after trial"
    }

    private var providerLabel: String {
        kind == .returnItem ? "Store" : "Service"
    }

    private var startDateLabel: String {
        // R2: the return anchor is the day the item arrived.
        kind == .returnItem ? "Date you got it" : "Trial start date"
    }

    // MARK: - Presets

    private var matchedPreset: StorePreset? {
        Presets.store(named: provider)
    }

    /// Store suggestion chips (returns only): tapping one fills the
    /// provider name and its standard window (still editable).
    private var presetSuggestions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Presets.stores, id: \.name) { preset in
                    Button(preset.name) {
                        provider = preset.name
                        windowDays = preset.windowDays
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(matchedPreset?.name == preset.name ? Color.accentColor : Color.secondary)
                }
            }
            .padding(.vertical, 2)
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
    }

    // MARK: - Window chips

    /// Quick-pick window lengths: common trial lengths, or the store
    /// presets' distinct day counts for returns. The stepper covers
    /// any custom value in 1...730.
    private var windowChips: some View {
        let options: [Int] = kind == .trial
            ? Presets.trialLengths
            : Array(Set(Presets.stores.map { $0.windowDays })).sorted()
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(options, id: \.self) { days in
                    Button("\(days) days") { windowDays = days }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(windowDays == days ? Color.accentColor : Color.secondary)
                }
            }
            .padding(.vertical, 2)
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
    }

    // MARK: - Deadline preview

    private var previewDeadline: Date {
        DeadlineMath.deadlineDate(start: startDate, windowDays: max(windowDays, 1))
    }

    /// "Deadline: Fri, Dec 25 · 30 days left" — weekday always computed.
    /// Trial wording follows R2 via `Formatting.daysLeftLabel`
    /// ("Converts in 30 days").
    private var previewText: String {
        let daysLeft = DeadlineMath.daysLeft(deadline: previewDeadline, now: Date())
        let label = Formatting.daysLeftLabel(daysLeft: daysLeft, kind: kind)
        return "Deadline: \(Formatting.deadlineDate(previewDeadline)) · \(label)"
    }

    // MARK: - Photo (R5: gate on tap)

    @ViewBuilder
    private var photoControls: some View {
        if let photoData, let image = UIImage(data: photoData) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 200)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            Button("Replace photo") { handlePhotoTap() }
            // Deleting is always allowed, Pro or not (R5).
            Button("Remove photo", role: .destructive) { self.photoData = nil }
        } else {
            Button {
                handlePhotoTap()
            } label: {
                HStack {
                    Label("Add photo", systemImage: "photo.badge.plus")
                    Spacer()
                    if !storeManager.isPro {
                        Text("PRO")
                            .font(.caption2)
                            .bold()
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.15))
                            .clipShape(Capsule())
                    }
                }
            }
        }
    }

    /// The photo gate is on tap (R5): non-Pro → paywall (presented
    /// from inside the form, so the draft survives), and the picker
    /// never opens. Pro → picker.
    private func handlePhotoTap() {
        if storeManager.isPro {
            showingPhotoPicker = true
        } else {
            showingUpgrade = true
        }
    }

    // MARK: - Validation & save

    private var parsedAmount: Double? {
        parseAmount(amountText)
    }

    /// Spec validation: name non-empty; amount ≥ 0 (0 allowed);
    /// window ≥ 1. The stepper already bounds the window, but the
    /// invariant is checked here too — DeadlineItem's own clamp is
    /// init-only, and edit mode writes the property directly.
    private var isValid: Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        guard let amount = parsedAmount, amount >= 0 else { return false }
        guard windowDays >= 1 else { return false }
        return true
    }

    private func save() {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let amount = parsedAmount ?? 0
        // Enforce window ≥ 1 on the save path (parked Task 2 finding:
        // the model clamp only runs in init, not on later mutation).
        let days = max(windowDays, 1)
        let clampedStart = min(startDate, Date())

        if let existingItem {
            // Edit mode: status normally doesn't change here, so the
            // active count after save is unchanged — no gate (ruling:
            // already-active adds zero; resolved stays resolved).
            // The one exception is an EXPIRED item whose edited dates
            // land in a live window (per the R1 rule): saving then
            // reactivates it — it will be .active afterwards, so it
            // runs the same gate as a creation/reactivation, BEFORE
            // anything is written. Blocked → paywall hook, dismiss
            // without saving (the item keeps its old values and stays
            // .expired). An expired item edited to a still-past
            // deadline just saves and stays .expired, ungated.
            let newDeadline = DeadlineMath.deadlineDate(start: clampedStart, windowDays: days)
            let reactivatesExpired = existingItem.status == .expired
                && !DeadlineMath.shouldExpire(now: Date(), deadline: newDeadline)
            if reactivatesExpired {
                let activeAfterSave = Gatekeeper.activeCount(in: existingSnapshots) + 1
                guard Gatekeeper.canCreate(activeCountAfterSave: activeAfterSave, isPro: storeManager.isPro) else {
                    onProRequired()
                    dismiss()
                    return
                }
            }
            existingItem.kind = kind
            existingItem.name = cleanName
            existingItem.provider = provider.trimmingCharacters(in: .whitespacesAndNewlines)
            existingItem.amount = amount
            existingItem.startDate = clampedStart
            existingItem.windowDays = days
            existingItem.notes = notes
            existingItem.cancelURL = cancelURL.trimmingCharacters(in: .whitespacesAndNewlines)
            existingItem.photoData = photoData
            if reactivatesExpired {
                // Same reset as the detail view's in-place
                // reactivation: back in hand, refund sub-state cleared.
                existingItem.status = .active
                existingItem.resolvedAt = nil
                existingItem.returnedAt = nil
                existingItem.refundReceived = false
                existingItem.refundReceivedAt = nil
            }
        } else {
            // New item: it will be .active after save, so it counts
            // against the free gate (R5). Blocked → paywall hook,
            // then dismiss WITHOUT inserting: the pending item is
            // discarded (R5), and the presenter shows the paywall
            // once this sheet is gone.
            let activeAfterSave = Gatekeeper.activeCount(in: existingSnapshots) + 1
            guard Gatekeeper.canCreate(activeCountAfterSave: activeAfterSave, isPro: storeManager.isPro) else {
                onProRequired()
                dismiss()
                return
            }
            let item = DeadlineItem(
                name: cleanName,
                kind: kind,
                provider: provider.trimmingCharacters(in: .whitespacesAndNewlines),
                amount: amount,
                startDate: clampedStart,
                windowDays: days,
                notes: notes,
                cancelURL: cancelURL.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            item.photoData = photoData
            modelContext.insert(item)
        }
        dismiss()
    }
}

// MARK: - Amount text helpers (Duezy milestone-5 pattern)

/// Locale-aware amount parsing for text fields ("1,234.56" or "1.234,56").
private func parseAmount(_ text: String) -> Double? {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    return formatter.number(from: text.trimmingCharacters(in: .whitespaces))?.doubleValue
}

/// Plain (non-currency) rendering for pre-filling the amount field.
private func plainAmount(_ value: Double) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.maximumFractionDigits = 2
    formatter.minimumFractionDigits = 0
    return formatter.string(from: NSNumber(value: value)) ?? ""
}
