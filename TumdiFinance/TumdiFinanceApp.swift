import SwiftUI
import UIKit
import SwiftData

@main
struct TumdiFinanceApp: App {
    let container: ModelContainer?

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
            // Never delete user data automatically: keep the store on disk and show a recovery screen.
            print("Could not open local store: \(error)")
            container = nil
        }
    }

    var body: some Scene {
        WindowGroup {
            if let container {
                ContentView()
                    .preferredColorScheme(.light)
                    .tint(SleekBluePalette.royalBlue)
                    .foregroundStyle(SleekBluePalette.darkBlueInk)
                    .modelContainer(container)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "externaldrive.badge.exclamationmark")
                        .font(.largeTitle)
                    Text("Your data could not be opened")
                        .font(.headline)
                    Text("Nothing has been deleted. Close the app and try again, or install the latest update. Deleting the app will erase your data.")
                        .multilineTextAlignment(.center)
                }
                .padding(32)
            }
        }
    }
}
