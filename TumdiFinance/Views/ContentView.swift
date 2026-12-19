import SwiftUI

struct ContentView: View {
    @AppStorage("appCurrency") private var currencyRaw: String = AppCurrency.eur.rawValue
    @StateObject private var marketService = MarketDataService()

    var body: some View {
        TabView {
            OverviewView(marketService: marketService, currencyRaw: $currencyRaw)
                .tabItem { Label("Overview", systemImage: "chart.pie.fill") }

            ExpensesView(marketService: marketService, currencyRaw: $currencyRaw)
                .tabItem { Label("Monthly", systemImage: "list.bullet.rectangle.portrait.fill") }

            CreditsView(marketService: marketService, currencyRaw: $currencyRaw)
                .tabItem { Label("Credits", systemImage: "creditcard.fill") }

            IndicesView(marketService: marketService, currencyRaw: $currencyRaw)
                .tabItem { Label("Indices", systemImage: "globe.europe.africa.fill") }

            RetirementView(marketService: marketService, currencyRaw: $currencyRaw)
                .tabItem { Label("Retire", systemImage: "hourglass.bottomhalf.filled") }
        }
        .tint(.accentColor)
        .task {
            await marketService.refreshLiveQuotes()
        }
    }
}
