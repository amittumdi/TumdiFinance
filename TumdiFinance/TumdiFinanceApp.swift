import SwiftUI
import SwiftData

@main
struct TumdiFinanceApp: App {
    let container: ModelContainer

    init() {
        let schema = Schema([
            CategoryDefinition.self,
            IncomeItem.self,
            ExpenseItem.self,
            LoanItem.self,
            WealthPillar.self,
            UserProfile.self,
            NetWorthSnapshot.self
        ])
        let config = ModelConfiguration(
            "TumdiFinanceLocalStore",
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .none
        )

        do {
            let modelContainer = try ModelContainer(for: schema, configurations: [config])
            LaunchDummySeedData.populateIfNeeded(context: modelContainer.mainContext)
            container = modelContainer
        } catch {
            // If an existing local store fails lightweight migration (e.g., after schema changes),
            // reset the local Application Support store files and recreate cleanly.
            Self.resetLocalSwiftDataStore()
            do {
                let freshContainer = try ModelContainer(for: schema, configurations: [config])
                LaunchDummySeedData.populateIfNeeded(context: freshContainer.mainContext)
                container = freshContainer
            } catch {
                fatalError("Could not create local-only ModelContainer even after store reset: \(error)")
            }
        }
    }

    private static func resetLocalSwiftDataStore() {
        let fm = FileManager.default
        guard let appSupportURL = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return
        }
        let candidates = [
            appSupportURL.appendingPathComponent("TumdiFinanceLocalStore.store"),
            appSupportURL.appendingPathComponent("default.store")
        ]
        for baseURL in candidates {
            for suffix in ["", "-shm", "-wal"] {
                let target = URL(fileURLWithPath: baseURL.path + suffix)
                if fm.fileExists(atPath: target.path) {
                    try? fm.removeItem(at: target)
                }
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(container)
    }
}
