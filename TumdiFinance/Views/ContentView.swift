import UIKit
import SwiftUI

struct ContentView: View {
    @AppStorage("appCurrency") private var currencyRaw: String = AppCurrency.eur.rawValue
    @AppStorage("activeProfileID") private var activeProfileID: String = ""
    @StateObject private var marketService = MarketDataService()
    @State private var selectedTab: Int = 0
    @State private var showFXWarning = false

    private var activeTabColor: Color {
        DynamicTabBarStyle.palette(forTab: selectedTab).selectedColor
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            OverviewView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                .tabItem { Label("Overview", systemImage: "chart.pie.fill") }
                .tag(0)

            ExpensesView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                .tabItem { Label("Monthly", systemImage: "list.bullet.rectangle.portrait.fill") }
                .tag(1)

            IndicesView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                .tabItem { Label("Indices", systemImage: "globe.europe.africa.fill") }
                .tag(2)

            AnalysisAIView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                .tabItem { Label("Analysis", systemImage: "waveform.path.ecg.rectangle.fill") }
                .tag(3)

            RetirementView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                .tabItem { Label("Retire", systemImage: "hourglass.bottomhalf.filled") }
                .tag(4)

            CreditsView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                .tabItem { Label("Credits", systemImage: "creditcard.fill") }
                .tag(5)

            OnDeviceAIView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                .tabItem { Label("On device AI", systemImage: "cpu.fill") }
                .tag(6)
        }
        .tint(activeTabColor)
        .onChange(of: currencyRaw) { _, new in
            if new == AppCurrency.inr.rawValue && !marketService.hasLiveFX { showFXWarning = true }
        }
        .alert("Live EUR/INR rate unavailable", isPresented: $showFXWarning) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("INR amounts use a placeholder rate of 98.50 until a live rate loads.")
        }
        .task {
            // Yield briefly so the first UI frame renders immediately on launch before network sync
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            await marketService.refreshLiveQuotes(force: true)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 900_000_000_000)
                guard !Task.isCancelled else { break }
                await marketService.refreshIfStale(maxAge: MarketDataService.liveRefreshInterval)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            Task {
                await marketService.refreshIfStale(maxAge: MarketDataService.liveRefreshInterval)
            }
        }
    }
}
