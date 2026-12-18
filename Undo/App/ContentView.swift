import SwiftUI
import SwiftData

/// Root view: first-run onboarding, then the Active | History
/// segmented control over the deadline list and history. (Task 7)
/// Pro state is the live `StoreManager.isPro` from the environment
/// (Task 8): every gate below passes it down, and every
/// `onProRequired` presents the real `UpgradeView` paywall.
///
/// ContentView also holds its own `@Query` of every item so the R1
/// expiry sweep + schedule rebuild run on launch and on foreground
/// regardless of which segment is showing — the list's own triggers
/// only exist while the Active segment is in the hierarchy, and the
/// sweep must not go stale while the user is sitting in History.
struct ContentView: View {
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @EnvironmentObject private var storeManager: StoreManager
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \DeadlineItem.startDate) private var allItems: [DeadlineItem]
    @State private var segment: Segment = .active
    @State private var showingUpgrade = false

    private enum Segment: Hashable {
        case active
        case history
    }

    var body: some View {
        if hasCompletedOnboarding {
            mainView
        } else {
            OnboardingView()
        }
    }

    private var mainView: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("View", selection: $segment) {
                    Text("Active").tag(Segment.active)
                    Text("History").tag(Segment.history)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)

                switch segment {
                case .active:
                    DeadlineListView(
                        isPro: storeManager.isPro,
                        onProRequired: { showingUpgrade = true },
                        onMutated: { items in
                            // `isPro` is read when the closure runs, so a
                            // purchase made moments earlier is honoured.
                            Task { await NotificationManager.shared.refresh(for: items, isPro: storeManager.isPro) }
                        }
                    )
                case .history:
                    HistoryListView(
                        isPro: storeManager.isPro,
                        onProRequired: { showingUpgrade = true },
                        onMutated: { items in
                            Task { await NotificationManager.shared.refresh(for: items, isPro: storeManager.isPro) }
                        }
                    )
                }
            }
            .navigationTitle("Undo")
            .toolbar {
                if !storeManager.isPro {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Upgrade") { showingUpgrade = true }
                    }
                }
            }
            .sheet(isPresented: $showingUpgrade) {
                UpgradeView()
            }
            // Entitlements can change outside the app (renewal, refund,
            // purchase on another device): re-check on launch and on
            // every return to the foreground (spec: "Paywall and store").
            // The same triggers rebuild the notification schedule from
            // root level (R1 sweep included), so expiry never depends
            // on which segment is on screen. The rebuild is idempotent;
            // the list's own triggers duplicating it is harmless.
            .task {
                await storeManager.refreshEntitlements()
                await NotificationManager.shared.refresh(for: allItems, isPro: storeManager.isPro)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    Task {
                        await storeManager.refreshEntitlements()
                        await NotificationManager.shared.refresh(for: allItems, isPro: storeManager.isPro)
                    }
                }
            }
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(StoreManager.shared)
        .modelContainer(for: DeadlineItem.self, inMemory: true)
}
