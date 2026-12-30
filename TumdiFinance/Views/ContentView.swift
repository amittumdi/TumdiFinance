import UIKit
import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage("appCurrency") private var currencyRaw: String = AppCurrency.eur.rawValue
    @AppStorage("activeProfileID") private var activeProfileID: String = ""
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding: Bool = false
    @AppStorage(SecurityManager.enabledKey) private var faceIDLockEnabled: Bool = false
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
                        let profiles = (try? modelContext.fetch(FetchDescriptor<UserProfile>())) ?? []
                        if let profile = LaunchDummySeedData.resolveActiveProfile(profiles: profiles, activeProfileID: activeProfileID) {
                            LaunchDummySeedData.loadSampleData(for: profile.id, context: modelContext)
                        }
                        hasCompletedOnboarding = true
                    }
                )
            } else {
                TabView(selection: $selectedTab) {
                    OverviewView(marketService: marketService, currencyRaw: $currencyRaw, activeProfileID: $activeProfileID, selectedTab: $selectedTab)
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
                        securityManager: securityManager,
                        selectedTab: $selectedTab,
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
                // Every screen reformats its amounts when balances are hidden or shown.
                .id(hideBalances)
                // Larger text is supported up to the first accessibility size, so tables stay readable.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
        }
        .preferredColorScheme(preferredScheme)
        .overlay {
            // Covers the first frame, before the lock window is up.
            if faceIDLockEnabled && securityManager.needsUnlock {
                SleekBluePalette.crispIceBlue.ignoresSafeArea()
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
            securityManager.didBecomeActive()
            // Show cached prices first; download only when they are old.
            LaunchTimer.log("first screen shown")
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            while !Task.isCancelled {
                await marketService.refreshIfStale(maxAge: MarketDataService.liveRefreshInterval)
                try? await Task.sleep(nanoseconds: 900_000_000_000)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            securityManager.didEnterBackground()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            securityManager.willResignActive()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            securityManager.didBecomeActive()
            // At launch the task above does the first download.
            if LaunchTimer.secondsSinceStart > 5 {
                Task {
                    await marketService.refreshIfStale(maxAge: MarketDataService.liveRefreshInterval)
                }
            }
        }
    }
}

struct MoreHubView: View {
    @Environment(\.modelContext) private var modelContext
    @ObservedObject var marketService: MarketDataService
    @ObservedObject var securityManager: SecurityManager
    @Binding var selectedTab: Int
    @State private var confirmRemoveSamples = false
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
                        HistoryAnalysisView(watchlist: marketService.indices.map { SavedInstrument(symbol: $0.symbol, name: $0.name) })
                    } label: {
                        Label("History Analysis", systemImage: "chart.xyaxis.line")
                    }
                    NavigationLink {
                        MoneyCheckupView(marketService: marketService, currencyRaw: currencyRaw, activeProfileID: activeProfileID, selectedTab: $selectedTab)
                    } label: {
                        Label("Money Check-up", systemImage: "checklist")
                    }
                }

                Section("Privacy & Security") {
                    Toggle(isOn: Binding(get: { faceIDLockEnabled }, set: { setLock($0) })) {
                        Label("Lock with Face ID", systemImage: "faceid")
                    }
                    if let message = securityManager.message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Toggle(isOn: $hideBalances) {
                        Label("Hide Balances", systemImage: hideBalances ? "eye.slash.fill" : "eye.fill")
                    }
                }

                Section("Data") {
                    Button("Remove Sample Data", role: .destructive) { confirmRemoveSamples = true }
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
            .scrollContentBackground(.hidden)
            .background(SleekBluePalette.crispIceBlue.ignoresSafeArea())
            .navigationTitle("More")
            .confirmationDialog("Remove all sample data?", isPresented: $confirmRemoveSamples, titleVisibility: .visible) {
                Button("Remove Sample Data", role: .destructive) {
                    LaunchDummySeedData.removeSampleData(context: modelContext)
                }
            } message: {
                Text("Entries marked as sample data are deleted in all profiles. Your own entries stay.")
            }
        }
    }

    /// Changing the lock needs the device owner, both to turn it on and off.
    private func setLock(_ enabled: Bool) {
        Task {
            let reason = enabled ? "Turn on the app lock." : "Turn off the app lock."
            if await securityManager.authenticate(reason: reason) {
                faceIDLockEnabled = enabled
            }
        }
    }
}
