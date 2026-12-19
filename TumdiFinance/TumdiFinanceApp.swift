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
            WealthPillar.self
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
            fatalError("Could not create local-only ModelContainer: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(container)
    }
}
