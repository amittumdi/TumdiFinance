TumdiFinance-v6 (iOS / Xcode SwiftUI Project)
============================================

Drop these files into your Xcode project (iOS 17+ / iOS 26+ / iOS 27 ready):
- TumdiFinance/TumdiFinanceApp.swift
- TumdiFinance/Views/ContentView.swift
- TumdiFinance/Views/OverviewView.swift      (Stripped-back & fast: 4 core sections)
- TumdiFinance/Views/AnalysisAIView.swift    (Yahoo Finance live chart API + factor correlation + AI forecast)
- TumdiFinance/Views/RetirementView.swift
- TumdiFinance/Views/ExpensesView.swift
- TumdiFinance/Views/CreditsView.swift
- TumdiFinance/Service/FinanceModels.swift
- TumdiFinance/Service/MarketDataService.swift
- TumdiFinance/Service/MacroAnalysisService.swift

Uses native SwiftUI Charts (no external Swift Package dependencies required).


=== Rebrand & App Icon: MP: The Money Psychology ===
- All Swift source files, folder names, and Xcode target/module names remain UNCHANGED (TumdiFinance).
- Added TumdiFinance/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png (1024x1024 opaque PNG).
- Added TumdiFinance/Assets.xcassets/BrandLogo.imageset/BrandLogo.png for optional in-app display.
- To change the Home Screen Display Name in Xcode without refactoring:
  Select Target (TumdiFinance) -> General -> Identity -> Display Name -> MP: The Money Psychology
  (This sets CFBundleDisplayName = 'MP: The Money Psychology' with zero file renames.)


====================================================================
REQUIREMENTS ENGINEERING SPECIFICATION (MP: THE MONEY PSYCHOLOGY)
====================================================================

1. Functional Requirements (FR)
- FR-01 (Multi-Profile & Currency Management): Users can create/switch
  profiles (UserProfile) and toggle display currency between EUR and
  INR across tabs using live EUR/INR exchange rates.
- FR-02 (Overview & Net Worth Dashboard): Displays total gross wealth,
  net worth, total debt, monthly inflow vs. outflow, savings ratio,
  wealth allocation, and historical net worth snapshots persisted in
  SwiftData.
- FR-03 (Monthly Cashflow & Budgeting): Supports tracking monthly
  inflows, recurring/normalized expenses (monthly, quarterly,
  half-yearly, yearly), quick-add subscriptions, custom categories,
  and synced credit/investment items, plus net balance/deficit
  calculation.
- FR-04 (Live Market Indices & FX Feed): Fetches EURINR=X and
  selectable global indices/ETCs (up to maxSelectedIndices), computing
  current price, 52-week high/low, YTD return, 1Y return, and
  multi-horizon CAGRs (5Y, 10Y, 15Y, 20Y, 30Y).
- FR-05 (Equity & Peer Analysis): Computes historical candle-based
  price returns (YTD, 1Y, 2Y, 5Y) and peer comparisons while strictly
  reporting N/A when unauthenticated fundamental fields are
  unavailable.
- FR-06 (Retirement & Stress Simulation): Calculates target retirement
  corpus, inflated monthly need, lump-sum gap/surplus, required monthly
  investment vs. current investing, interactive assumption sliders, and
  a Scenario & Stress Simulator placed after Interactive Assumptions
  with live monthly need updates as dials move.
- FR-07 (Credits & Debt Tracking): Tracks loans/credits, remaining
  balances, EMIs, and repayment metadata synced with cashflow and net
  worth.
- FR-08 (On-Device AI & CSV Export): Provides local on-device
  financial insights/assistant capabilities and exports profile
  financial sections (Wealth, Credit, Income, Expense,
  NetWorthSnapshot) to CSV.

2. Non-Functional Requirements (NFR)
- NFR-01 (Performance & Responsiveness): Network quote fetches for
  multiple indices must execute concurrently (TaskGroup) with
  request/resource timeouts (10s / 18s) so startup and tab navigation
  remain responsive without blocking the UI thread.
- NFR-02 (Data Integrity & Zero Fabrication): The application must
  never fabricate, extrapolate, or estimate missing financial
  fundamentals; unavailable metrics must explicitly render as N/A.
- NFR-03 (FX Freshness & Refresh Cadence): EURINR=X and live quotes
  must bypass stale local URLCache responses, refresh on app startup
  and foreground activation when stale, refresh automatically every
  15 minutes (900s) while active, and support manual on-demand
  refresh.
- NFR-04 (Brand, Palette & Accessibility Contrast): The app display
  name must be "MP: The Money Psychology" with single-layer card
  geometry (no double-corner overlays), warm cream (#FCEEDE / #FFF9F2)
  and obsidian (#040505 / #121212) palette, high-contrast header
  controls, and unified semantic colors (#309973 darker green,
  #B91C1C darker red) across all tabs.
- NFR-05 (Local Storage & Privacy): All user financial records must
  persist locally via SwiftData without CloudKit sync
  (cloudKitDatabase: .none), and no third-party paid API keys should be
  required for core functionality.
- NFR-06 (Backward-Compatible Refactoring): UI, performance, and
  cleanup improvements must preserve existing SwiftData schemas,
  feature behavior, and internal filenames/module names
  (TumdiFinance) unless explicitly requested.

3. System & Verification Constraints
- Platform & Toolchain: Built for iOS using SwiftUI, SwiftData, and
  Swift 6 compiler settings in light appearance mode.
- Verification Criteria: Clean Xcode build (Shift+Cmd+K + Cmd+B) with
  zero compiler errors; visual verification of header button
  contrast, Monthly card corners, Retirement slider responsiveness,
  live EUR/INR updates, and N/A accuracy on unauthenticated
  fundamentals.

- v38 Selection Inversion: Selected buttons, chips, and selection icons invert contrast (dark #040505 fill with warm cream #FCEEDE text/icon) so active selections like Retirement 'Base' remain crisp and readable.

- v39 Header Button Contrast: Backed Profile, Currency, and toolbar action pills with an explicit solid white + warm cream (#FCEEDE) base and configured UIBarButtonItemAppearance so header controls never look faded or translucent over the dark bar.

- v40 Build Fix: Removed invalid UIBarButtonItemStateAppearance.backgroundImageTintColor property in TumdiFinanceApp.swift so UIKit navigation bar button appearances compile cleanly.

- v41 Profile Name Truncation: Truncates profile names longer than 4 characters to the first 4 letters + '...' in the top toolbar pill while preserving full tab titles (such as 'Overview') and keeping the full profile name in accessibility labels.

- v42 Dynamic Bottom Tab Selection: Dynamically updates selected/unselected tab icon and label colors plus tab bar tint as the active tab changes across all 7 tabs.

- v43 Crash-Safe Tab Tint: Removed live UIKit window-scene view hierarchy traversal from DynamicTabBarStyle and drove tab selection tint cleanly through SwiftUI .tint(...) + UITabBarAppearance.

- v44 Stable Tab Tint: Configured static UITabBarAppearance at startup and drove active tab tint via SwiftUI .tint(...) in ContentView without mutating global UIKit appearance objects on every tab switch.

- v45 Two-Color Tab Lens & Faster Launch: Unified active tab lens/icon styling to the MP obsidian (#040505) and warm cream (#FFF9F2/#FCEEDE) palette instead of multi-colored per-tab tints, and yielded 250ms on initial launch task so the first frame appears immediately.

- v46 Bug Fixes (compiles; runtime testing pending):
  Data safety
  * A store that fails to open is no longer deleted; a recovery screen is shown.
  * Profile deletion asks for confirmation and also removes net worth snapshots.
  * Sample data is seeded on first run only (adding a new profile still loads the sample plan).
  Money input and calculations
  * Amounts such as 1.000, 1.234,56 and 1,00,000 are parsed correctly; Save is disabled for invalid input.
  * Paid-off loans no longer count in the budget; underpaid loans keep their remaining balance.
  * Overview, Monthly and On-device AI total loan payments the same way; mortgage amounts count once.
  * Payoff simulator allows for months already paid; the refinance-rate slider now has an effect.
  * Retirement Age slider guarded against an empty range.
  Market data
  * Newly added indices load immediately; manual and pull-to-refresh always fetch.
  * "Last Refresh" updates only when index data arrives.
  * 2Y return uses two years of data.
  * Missing 1Y, 2Y and correlation values are no longer shown as zero.
  * Warning shown when switching to INR without a live EUR/INR rate.
  * Daily data for price, 52-week, YTD and 1Y; monthly data for long-term CAGRs (cache reset once).

- v47 Updates:
  * Removed FR-02 Net Worth snapshot/trend chart and FR-08 CSV export.
  * Fixed display name target to "MoneyPsychology".
  * Renamed "Fund. Quality" / "Fundamental Quality" to "Price Trend Score" and softened Buy/Hold/Sell wording to Trend Signals.
  * Reduced bottom navigation to 5 tabs: Home, Budget, Markets, Plan, and More.
  * Added Face ID lock (SecurityManager.swift), Hide Balances toggle, adaptive Light/Dark mode (SleekBluePalette), and OnboardingView with optional "Try with sample data".
  * Added App Store Privacy Manifest (PrivacyInfo.xcprivacy).
  * Added shared FinancialTotalsService.swift as single source of truth for budget totals and Annuity Due retirement math.
  * Added starter XCTest suite in TumdiFinanceTests/TumdiFinanceTests.swift.

- v48 Build Cleanup: Removed deprecated doneButtonAppearance assignment on iOS 26+ and marked liveRefreshInterval nonisolated for Swift 6.

- v49 Build Fix: Fixed FinancialTotalsService reduce(into:) and LoanItem property names (currentRemainingBalanceEUR, activeMonthlyEMI_EUR), and resolved Swift 6 actor-isolation / unused-variable warnings in MacroAnalysisService.swift.

- v50 Build Fix: Updated FinancialTotalsService.computeMonthlySummary to use IncomeItem.monthlyAmountEUR.

- v51 Build Fix: Marked MacroTimelineEvent nonisolated and restored r1M binding used in peerMomentumEst inside MacroAnalysisService.swift.

- v52 (not yet built or tested):
  * Face ID: added the missing usage description; lock screen covers sheets and the app switcher; changing the lock needs authentication.
  * Hide Balances now masks all formatted amounts; eye button on Home.
  * Onboarding: nothing is preloaded; sample data is optional and removable under More.
  * One shared source for budget, wealth and retirement totals (FinancialTotalsService).
  * Net worth snapshot model and remaining snapshot logic removed; health score rescaled to 100 without it.
  * Performance: market data is downloaded and parsed off the main thread, only when stale; monthly history at most daily per launch.
  * EUR/INR from the ECB reference rate (api.frankfurter.dev), Yahoo as fallback. Index prices still from Yahoo.
  * UI: no double navigation bars under More, Dynamic Type, dark-mode colour fixes.
  * Large files split by responsibility. Unit tests rewritten (run with Cmd+U).

- v53 Redesign (not yet built or tested):
  * Home: net worth, one bar for where this month's income goes, one next step, and what you own.
  * Budget: what is left comes first; categories are a list that opens to show entries.
  * Markets: first instrument with a one-year line; tap any instrument for price, range and returns.
  * Plan: share of the retirement goal covered comes first; all sliders and scenarios kept.
  * Flat cards on a cream or charcoal canvas; header bar matches the background.
  * Home and Plan share one retirement calculation (RetirementPlan).

- v54 (not yet built or tested):
  * Fixed: Face ID usage description and unit test files restored to the project; test bundle ID corrected.
  * Fixed: Home no longer says the plan is on track when the birth year is missing; editing a wealth position no longer rounds it.
  * Markets: live EUR/INR from Yahoo (ECB daily rate only as fallback), refreshed every minute on the tab; a chart line on every instrument.
  * Plan: corpus tile above monthly investing; presets inside Interactive Assumptions; stress simulator replaced by a historical Market Crash Simulator.
  * "Analysis AI" replaced by History Analysis (daily prices; returns, falls, holding periods, year by year, S&P 500 comparison). Correlations, news, technical and Buy/Hold/Sell views removed.
  * "On-Device AI Copilot" replaced by Money Check-up (five checks, what-if sliders, optional on-device explanation).

- v55 (not yet built or tested):
  * History Analysis: saved list with add (search or star) and remove; selected instrument, period and comparisons are remembered.
  * Side-by-side comparison of the selected instrument, its index and a competitor over the same dates, e.g. Netflix, Nasdaq-100, Disney. Both can be changed.

- v56 (not yet built or tested):
  * History Analysis: typing no longer recalculates the screen; statistics are calculated once, off the main thread.
  * Every share gets a competitor (by industry, then Yahoo related companies, then a sector leader) and a sector index, with the listing market's main index as fallback.
  * Manual index and competitor choices can be reset with "Use the suggestion". Earlier manual choices are not carried over.

- v57 (not yet built or tested):
  * Plan: Market Crash Simulator rebuilt as three choices and one answer.
  * Launch: Home adds up its figures once per redraw, the one-time data migration no longer runs at every start, and market data loads 2.5 s after the first screen.
  * The Xcode console shows launch timings.

- v58 (not yet built or tested):
  * History Analysis > Sector Outlook (step 1 of the decision engine): 12 US sectors, one year ahead, based on the 20 most similar past months since 1948 (market trend and swings, short rate and its change, inflation, oil).
  * Shows its own replayed track record since 1975. No signal is shown for shorter periods because a test found no edge at six months.
  * Data: Kenneth R. French Data Library and FRED, downloaded on the device, cached a week. Personal use; check licences and investment-advice rules before publishing.

- v59 (not yet built or tested):
  * History Analysis > Score card (step 2): Trend, Valuation, Business quality, Climate and Fit for you, each For, Neutral or Against; +2 or more leans Buy, -2 or less leans Sell, at least three scores needed.
  * Company accounts from US SEC filings (free, needs a contact email, US filers only). Non-US shares show no accounts rather than estimates.
  * Only the trend score and the sector climate show past results; the combined verdict is untested.

- v60 (not yet built or tested):
  * Sector Outlook > Learning model (step 3, experiment): ridge regression on sector trend and economic conditions, retrained on the iPhone; shows three favoured and three least favoured sectors with a replayed record.
  * Research test before adding it (quarter-end decisions 1975-2025): favoured beat the market 52% (usual 48%), least favoured lagged 56% (usual 52%), favoured minus all sectors +1.9 points a year before costs and taxes. Its percentages were not reliable, so none are shown.

- v61 (not yet built or tested):
  * Sector Outlook has regions: USA, Europe (STOXX 600 sector funds), Japan (TOPIX-17 funds), India (Nifty sector indices). Sectors with under 14 years of prices are left out.
  * Market Mood card: US household sentiment, excess bond premium, news-based uncertainty and VIX, each with what the region's market did after similar readings.
  * Research test: adding term and credit spreads, production, unemployment, sentiment, news uncertainty, geopolitical risk and the bond premium to the ranking model did not improve it reliably, so the model is unchanged.
  * Repaired the score-verdict unit test.

- v62 (not yet built or tested):
  * Prices are cached for 3 hours, research data and finished sector outlooks for a day; pull down to renew. The USA outlook is no longer recalculated on every visit.
  * Research test from 1950 data (27 inputs incl. rates, bonds, money, gold, war risk, policy uncertainty, sentiment): flexible models reproduced 93-100% of past outcomes but were right 46-54% on unseen years; the same model reproduced 100% from random numbers. Training until the past is reproduced was therefore not adopted.

- v63 (not yet built or tested):
  * Forecast Log (History Analysis > Sector outlook): each month's calls from both methods are recorded once per region, never edited, and marked right or wrong after 12 months against the region's market.
  * Recording happens when a region's outlook is opened, or for all regions with one button. The log is kept in Application Support on the device.

- v64 (not yet built or tested):
  * Fixed: Europe, East Asia and India use their own policy rates and inflation (BIS), news uncertainty and market swings instead of US figures.
  * Japan is replaced by East Asia: Japan, South Korea and China sector funds averaged. India stays separate.

- v65 (not yet built or tested):
  * Fixed: Europe, East Asia and India loading. The BIS query service has been down since 24 December 2026, so inflation and rates now come from the BIS download files and a public copy of the policy rates.
  * Region prices are fetched as month-ends, six at a time, with the current step shown and a 150-second limit.
  * A region still loads if a rate or inflation figure is missing; it says so and records nothing in the forecast log.
  * Forecast calls made earlier for regions other than the USA used US figures; they are kept, marked and not counted.
