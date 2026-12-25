import SwiftUI
import UIKit
import SwiftData

@main
struct TumdiFinanceApp: App {
    let container: ModelContainer

    init() {
        let mpCream = UIColor(red: 0.988, green: 0.933, blue: 0.871, alpha: 1.0) // #FCEEDE
        let mpObsidian = UIColor(red: 0.016, green: 0.020, blue: 0.020, alpha: 1.0) // #040505

        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        navAppearance.backgroundColor = mpObsidian
        navAppearance.titleTextAttributes = [.foregroundColor: mpCream]
        navAppearance.largeTitleTextAttributes = [.foregroundColor: mpCream]
        let barBtnAppearance = UIBarButtonItemAppearance(style: .plain)
        barBtnAppearance.normal.titleTextAttributes = [.foregroundColor: mpCream]
        navAppearance.buttonAppearance = barBtnAppearance
        navAppearance.doneButtonAppearance = barBtnAppearance

        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
        UINavigationBar.appearance().compactAppearance = navAppearance
        UINavigationBar.appearance().tintColor = mpCream
        UIBarButtonItem.appearance().tintColor = mpCream

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = UIColor(red: 1.00, green: 0.976, blue: 0.949, alpha: 1.0) // #FFF9F2
        let mutedColor = UIColor(red: 0.361, green: 0.337, blue: 0.314, alpha: 1.0) // #5C5650
        let activeObsidian = UIColor(red: 0.016, green: 0.020, blue: 0.020, alpha: 1.0) // #040505
        for itemAppearance in [tabAppearance.stackedLayoutAppearance, tabAppearance.inlineLayoutAppearance, tabAppearance.compactInlineLayoutAppearance] {
            itemAppearance.normal.iconColor = mutedColor
            itemAppearance.normal.titleTextAttributes = [.foregroundColor: mutedColor]
            itemAppearance.selected.iconColor = activeObsidian
            itemAppearance.selected.titleTextAttributes = [.foregroundColor: activeObsidian]
        }
        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance
        UITabBar.appearance().tintColor = activeObsidian
        UITabBar.appearance().unselectedItemTintColor = mutedColor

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
                .preferredColorScheme(.light)
                .tint(SleekBluePalette.royalBlue)
                .foregroundStyle(SleekBluePalette.darkBlueInk)
        }
        .modelContainer(container)
    }
}
