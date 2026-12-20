import SwiftUI

struct ContentView: View {
    @AppStorage("appCurrency") private var currencyRaw: String = AppCurrency.eur.rawValue
    @AppStorage("activeProfileID") private var activeProfileID: String = ""
    @StateObject private var marketService = MarketDataService()
    @State private var selectedTab: Int = 0

    private var activeTabAccent: Color {
        let spec = GlassTabSpec.spec(forTab: selectedTab)
        return Color(hex: spec.mainHex) ?? .blue
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            OverviewView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                .tabItem { Label("Overview", systemImage: "chart.pie.fill") }
                .tag(0)

            ExpensesView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                .tabItem { Label("Monthly", systemImage: "list.bullet.rectangle.portrait.fill") }
                .tag(1)

            CreditsView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                .tabItem { Label("Credits", systemImage: "creditcard.fill") }
                .tag(2)

            IndicesView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                .tabItem { Label("Indices", systemImage: "globe.europe.africa.fill") }
                .tag(3)

            RetirementView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                .tabItem { Label("Retire", systemImage: "hourglass.bottomhalf.filled") }
                .tag(4)
        }
        .tint(activeTabAccent)
        .task {
            await marketService.refreshLiveQuotes()
        }
    }
}
