import SwiftUI
import UIKit
import SwiftData

/// Prints how long launch takes, so a slow start can be located. See the Xcode console.
enum LaunchTimer {
    private static var start = Date()
    static var secondsSinceStart: Double { Date().timeIntervalSince(start) }
    static func begin() { start = Date() }
    static func log(_ step: String) {
        print(String(format: "Launch: %@ after %.2f s", step, secondsSinceStart))
    }
}

@main
struct TumdiFinanceApp: App {
    let container: ModelContainer?

    init() {
        LaunchTimer.begin()
        func dynamic(_ light: UInt32, _ dark: UInt32) -> UIColor {
            UIColor { trait in
                let hex = trait.userInterfaceStyle == .dark ? dark : light
                return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                               blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
            }
        }
        let barInk = dynamic(0x040505, 0xFCEEDE)      // title and button ink
        let barCanvas = dynamic(0xFFF9F2, 0x121214)   // bar background

        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        navAppearance.shadowColor = .clear
        navAppearance.backgroundColor = barCanvas
        navAppearance.titleTextAttributes = [.foregroundColor: barInk]
        navAppearance.largeTitleTextAttributes = [.foregroundColor: barInk]
        let barBtnAppearance = UIBarButtonItemAppearance(style: .plain)
        barBtnAppearance.normal.titleTextAttributes = [.foregroundColor: barInk]
        navAppearance.buttonAppearance = barBtnAppearance

        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
        UINavigationBar.appearance().compactAppearance = navAppearance
        UINavigationBar.appearance().tintColor = barInk
        UIBarButtonItem.appearance().tintColor = barInk

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = dynamic(0xFFF9F2, 0x141416)
        let mutedColor = dynamic(0x5C5650, 0xB9B0A6)
        let activeObsidian = dynamic(0x040505, 0xFCEEDE)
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
            UserProfile.self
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
            LaunchTimer.log("database ready")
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
