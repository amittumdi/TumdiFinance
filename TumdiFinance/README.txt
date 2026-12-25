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
