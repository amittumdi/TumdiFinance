import UIKit
import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage("appCurrency") private var currencyRaw: String = AppCurrency.eur.rawValue
    @AppStorage("activeProfileID") private var activeProfileID: String = ""
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding: Bool = false
    @AppStorage("faceIDLockEnabled") private var faceIDLockEnabled: Bool = false
    @AppStorage("hideBalances") private var hideBalances: Bool = false
    @AppStorage("appColorSchemePreference") private var colorSchemePref: String = "system"

    @StateObject private var marketService = MarketDataService()
    @StateObject private var securityManager = SecurityManager()
    @State private var selectedTab: Int = 0
    @State private var showFXWarning = false

    private var preferredScheme: ColorScheme? {
        switch colorSchemePref {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    var body: some View {
        Group {
            if !hasCompletedOnboarding {
                OnboardingView(
                    onStartFresh: {
                        hasCompletedOnboarding = true
                    },
                    onTrySampleData: {
                        LaunchDummySeedData.populateIfNeeded(context: modelContext)
                        hasCompletedOnboarding = true
                    }
                )
            } else {
                TabView(selection: $selectedTab) {
                    OverviewView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                        .tabItem { Label("Home", systemImage: "house.fill") }
                        .tag(0)

                    ExpensesView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                        .tabItem { Label("Budget", systemImage: "list.bullet.rectangle.portrait.fill") }
                        .tag(1)

                    IndicesView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                        .tabItem { Label("Markets", systemImage: "globe.europe.africa.fill") }
                        .tag(2)

                    RetirementView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                        .tabItem { Label("Plan", systemImage: "hourglass.bottomhalf.filled") }
                        .tag(3)

                    MoreHubView(
                        marketService: marketService,
                        currencyRaw: $currencyRaw,
                        activeProfileID: $activeProfileID,
                        faceIDLockEnabled: $faceIDLockEnabled,
                        hideBalances: $hideBalances,
                        colorSchemePref: $colorSchemePref
                    )
                    .tabItem { Label("More", systemImage: "ellipsis.circle.fill") }
                    .tag(4)
                }
                .tint(SleekBluePalette.royalBlue)
            }
        }
        .preferredColorScheme(preferredScheme)
        .overlay {
            if faceIDLockEnabled && !securityManager.isUnlocked {
                VStack(spacing: 16) {
                    Image(systemName: "faceid")
                        .font(.system(size: 48))
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                    Text("MoneyPsychology Locked")
                        .font(.headline)
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                    Button("Unlock with Face ID") {
                        Task { await securityManager.authenticateWithBiometrics() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(SleekBluePalette.royalBlue)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.ultraThinMaterial)
                .ignoresSafeArea()
            }
        }
        .onChange(of: currencyRaw) { _, new in
            if new == AppCurrency.inr.rawValue && !marketService.hasLiveFX { showFXWarning = true }
        }
        .alert("Live EUR/INR rate unavailable", isPresented: $showFXWarning) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("INR amounts use a placeholder rate of 98.50 until a live rate loads.")
        }
        .task {
            if faceIDLockEnabled {
                securityManager.lockIfEnabled(faceIDEnabled: true)
                await securityManager.authenticateWithBiometrics()
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            await marketService.refreshLiveQuotes(force: true)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 900_000_000_000)
                guard !Task.isCancelled else { break }
                await marketService.refreshIfStale(maxAge: MarketDataService.liveRefreshInterval)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            securityManager.lockIfEnabled(faceIDEnabled: faceIDLockEnabled)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            Task {
                await marketService.refreshIfStale(maxAge: MarketDataService.liveRefreshInterval)
            }
        }
    }
}

struct MoreHubView: View {
    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String
    @Binding var activeProfileID: String
    @Binding var faceIDLockEnabled: Bool
    @Binding var hideBalances: Bool
    @Binding var colorSchemePref: String

    var body: some View {
        NavigationStack {
            List {
                Section("Tools") {
                    NavigationLink {
                        CreditsView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                    } label: {
                        Label("Credits & Loans", systemImage: "creditcard.fill")
                    }
                    NavigationLink {
                        AnalysisAIView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                    } label: {
                        Label("Analysis AI", systemImage: "waveform.path.ecg.rectangle.fill")
                    }
                    NavigationLink {
                        OnDeviceAIView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID)
                    } label: {
                        Label("On-Device AI", systemImage: "cpu.fill")
                    }
                }

                Section("Privacy & Security") {
                    Toggle(isOn: $faceIDLockEnabled) {
                        Label("Lock with Face ID", systemImage: "faceid")
                    }
                    Toggle(isOn: $hideBalances) {
                        Label("Hide Balances", systemImage: hideBalances ? "eye.slash.fill" : "eye.fill")
                    }
                }

                Section("Appearance") {
                    Picker("Theme", selection: $colorSchemePref) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    .pickerStyle(.segmented)
                }
            }
            .navigationTitle("More")
        }
    }
}
