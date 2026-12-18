import SwiftUI
import SwiftData

@main
struct UndoApp: App {
    /// StoreKit 2 entitlement source of truth (Task 8), injected into
    /// the environment so every gate (add / reactivate / photo) reads
    /// the same live `isPro`.
    @StateObject private var storeManager = StoreManager.shared

    /// Shared container: local-only storage (spec R4 — CloudKit sync is
    /// out of v1, so there is no cloud configuration and no production
    /// schema step to forget before submission).
    private var sharedContainer: ModelContainer = {
        let schema = Schema([DeadlineItem.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            // Never crash on launch over storage setup — fall back to
            // in-memory storage for this session. The fallback is NOT
            // silent (Task 7, closing the Task 2 parked finding): log
            // the error, record a flag a future UI can surface, and
            // trip an assertion in debug builds — otherwise deadlines
            // entered this session would vanish on relaunch unnoticed.
            print("[UndoApp] Persistent store failed: \(error) — falling back to in-memory storage; data will not persist this session.")
            UserDefaults.standard.set(true, forKey: "storageFellBackToInMemory")
            #if DEBUG
            assertionFailure("ModelContainer fell back to in-memory storage: \(error)")
            #endif
            let memoryConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            // swiftlint:disable:next force_try
            return try! ModelContainer(for: schema, configurations: [memoryConfig])
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(storeManager)
        }
        .modelContainer(sharedContainer)
    }
}
