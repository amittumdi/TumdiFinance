import Foundation
import SwiftData
import SwiftUI
import UIKit

// MARK: - Launch Seed Data (Dummy Values Only — No Personal Data)
enum LaunchDummySeedData {
    static let unownedID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    static func resolveActiveProfile(profiles: [UserProfile], activeProfileID: String) -> UserProfile? {
        if let uuid = UUID(uuidString: activeProfileID),
           let match = profiles.first(where: { $0.id == uuid }) {
            return match
        }
        return profiles.first
    }

    static func populateIfNeeded(context: ModelContext) {
        var existingProfiles = (try? context.fetch(FetchDescriptor<UserProfile>())) ?? []
        // Records from older versions need an owner only once; skip the scan on later launches.
        let migratedKey = "TumdiFinance_DidAssignProfiles"
        if !existingProfiles.isEmpty && UserDefaults.standard.bool(forKey: migratedKey) { return }
        let primaryProfile: UserProfile
        var createdFirstProfile = false
        if let first = existingProfiles.first {
            primaryProfile = first
        } else {
            let created = UserProfile(name: "My Profile", birthYear: 1990, officialRetirementAge: 67)
            context.insert(created)
            existingProfiles = [created]
            primaryProfile = created
            createdFirstProfile = true
        }

        if let allCats = try? context.fetch(FetchDescriptor<CategoryDefinition>()) {
            for c in allCats where c.profileId == unownedID { c.profileId = primaryProfile.id }
            for cat in allCats where cat.name == "Monthly ETF & Gold Investments" || cat.name == "Monthly ETF & Gold Inv." {
                cat.name = "Monthly Investments"
            }
        }
        if let allIncomes = try? context.fetch(FetchDescriptor<IncomeItem>()) {
            for i in allIncomes where i.profileId == unownedID { i.profileId = primaryProfile.id }
        }
        if let allExpenses = try? context.fetch(FetchDescriptor<ExpenseItem>()) {
            for e in allExpenses where e.profileId == unownedID { e.profileId = primaryProfile.id }
        }
        if let allLoans = try? context.fetch(FetchDescriptor<LoanItem>()) {
            for l in allLoans where l.profileId == unownedID { l.profileId = primaryProfile.id }
        }
        if let allPillars = try? context.fetch(FetchDescriptor<WealthPillar>()) {
            for p in allPillars where p.profileId == unownedID { p.profileId = primaryProfile.id }
        }

        if createdFirstProfile {
            createDefaultCategories(for: primaryProfile.id, context: context)
        }

        do {
            try context.save()
            UserDefaults.standard.set(true, forKey: migratedKey)
        } catch {
            print("Could not save the initial data: \(error)")
        }
    }

    /// Empty budget categories for a new profile.
    static func createDefaultCategories(for profileId: UUID, context: ModelContext) {
        let defaults: [(String, String, String, Bool)] = [
            ("Monthly Investments", "chart.line.uptrend.xyaxis", "#16A34A", true),
            ("House Expenses", "house.fill", "#946B4E", false),
            ("Insurance", "shield.fill", "#2563EB", false),
            ("Living", "cart.fill", "#C89B6E", false),
            ("Subscriptions", "play.rectangle.fill", "#7C3AED", false)
        ]
        for (order, item) in defaults.enumerated() {
            context.insert(CategoryDefinition(
                profileId: profileId, isSampleData: false, name: item.0, symbolName: item.1,
                colorHex: item.2, isInvestmentCategory: item.3, sortOrder: order))
        }
    }

    /// Adds the sample plan, only when the profile has no entries of its own.
    static func loadSampleData(for profileId: UUID, context: ModelContext) {
        let hasEntries =
            ((try? context.fetch(FetchDescriptor<IncomeItem>())) ?? []).contains { $0.profileId == profileId } ||
            ((try? context.fetch(FetchDescriptor<ExpenseItem>())) ?? []).contains { $0.profileId == profileId } ||
            ((try? context.fetch(FetchDescriptor<LoanItem>())) ?? []).contains { $0.profileId == profileId } ||
            ((try? context.fetch(FetchDescriptor<WealthPillar>())) ?? []).contains { $0.profileId == profileId }
        guard !hasEntries else { return }
        // Replace the empty default categories with the sample ones.
        ((try? context.fetch(FetchDescriptor<CategoryDefinition>())) ?? [])
            .filter { $0.profileId == profileId }.forEach { context.delete($0) }
        seedSamplePlan(for: profileId, context: context)
        try? context.save()
    }

    /// Deletes every sample record. Categories stay, so the user's own entries keep their place.
    static func removeSampleData(context: ModelContext) {
        ((try? context.fetch(FetchDescriptor<IncomeItem>())) ?? []).filter { $0.isSampleData }.forEach { context.delete($0) }
        ((try? context.fetch(FetchDescriptor<ExpenseItem>())) ?? []).filter { $0.isSampleData }.forEach { context.delete($0) }
        ((try? context.fetch(FetchDescriptor<LoanItem>())) ?? []).filter { $0.isSampleData }.forEach { context.delete($0) }
        ((try? context.fetch(FetchDescriptor<WealthPillar>())) ?? []).filter { $0.isSampleData }.forEach { context.delete($0) }
        try? context.save()
    }

    static func seedSamplePlan(for profileId: UUID, context: ModelContext) {
        let catInvestments = CategoryDefinition(
            profileId: profileId,
            isSampleData: true,
            name: "Monthly Investments",
            symbolName: "chart.line.uptrend.xyaxis",
            colorHex: "#16A34A",
            isInvestmentCategory: true,
            sortOrder: 0
        )
        let catHouse = CategoryDefinition(
            profileId: profileId,
            isSampleData: true,
            name: "House Expenses / Interest Cost",
            symbolName: "house.fill",
            colorHex: "#2563EB",
            sortOrder: 1
        )
        let catCar = CategoryDefinition(
            profileId: profileId,
            isSampleData: true,
            name: "Car Expenses",
            symbolName: "car.fill",
            colorHex: "#9333EA",
            sortOrder: 2
        )
        let catSubscriptions = CategoryDefinition(
            profileId: profileId,
            isSampleData: true,
            name: "Monthly Subscriptions",
            symbolName: "repeat.circle.fill",
            colorHex: "#0891B2",
            sortOrder: 3
        )
        let catInsurance = CategoryDefinition(
            profileId: profileId,
            isSampleData: true,
            name: "Insurances",
            symbolName: "shield.checkered",
            colorHex: "#4F46E5",
            sortOrder: 4
        )
        let catHolidays = CategoryDefinition(
            profileId: profileId,
            isSampleData: true,
            name: "Holidays",
            symbolName: "airplane",
            colorHex: "#E11D48",
            sortOrder: 5
        )
        let catOther = CategoryDefinition(
            profileId: profileId,
            isSampleData: true,
            name: "Other Expenses",
            symbolName: "cart.fill",
            colorHex: "#EA580C",
            sortOrder: 6
        )

        for c in [catInvestments, catHouse, catCar, catSubscriptions, catInsurance, catHolidays, catOther] {
            context.insert(c)
        }

        context.insert(IncomeItem(profileId: profileId, isSampleData: true, title: "Primary Salary [SAMPLE]", sourceGroup: "Salary", monthlyAmountEUR: 4200.00))
        context.insert(IncomeItem(profileId: profileId, isSampleData: true, title: "Partner Salary [SAMPLE]", sourceGroup: "Salary", monthlyAmountEUR: 3600.00))
        context.insert(IncomeItem(profileId: profileId, isSampleData: true, title: "Govt. Subsidies / Kindergeld [SAMPLE]", sourceGroup: "Govt. Subsidies / Kindergeld", monthlyAmountEUR: 259.00))

        let dummyExpenses: [(String, CategoryDefinition, Double, ExpenseFrequency, String)] = [
            ("iShares Core MSCI World UCITS ETF [SAMPLE]", catInvestments, 1000.00, .monthly, "ETF"),
            ("Vanguard FTSE All-World UCITS ETF [SAMPLE]", catInvestments, 500.00, .monthly, "ETF"),
            ("Xetra-Gold ETC [SAMPLE]", catInvestments, 250.00, .monthly, "Gold ETC"),
            ("Utility Bills — Electricity, Heating & Water [SAMPLE]", catHouse, 240.00, .monthly, "Utilities"),
            ("Fuel, Insurance & Maintenance [SAMPLE]", catCar, 220.00, .monthly, "Auto"),
            ("Streaming, Cloud & Software Subscriptions [SAMPLE]", catSubscriptions, 65.00, .monthly, "Subscriptions"),
            ("Health, Liability & Household Insurances [SAMPLE]", catInsurance, 190.00, .monthly, "Insurance"),
            ("Holiday & Travel Savings [SAMPLE]", catHolidays, 300.00, .monthly, "Travel"),
            ("Groceries & Everyday Other Expenses [SAMPLE]", catOther, 680.00, .monthly, "General")
        ]

        for (title, cat, amt, freq, note) in dummyExpenses {
            context.insert(
                ExpenseItem(
                    profileId: profileId,
                    isSampleData: true,
                    title: title,
                    categoryId: cat.id,
                    categoryNameSnapshot: cat.name,
                    monthlyAmountEUR: amt,
                    isRecurring: freq != .oneTime,
                    frequencyRaw: freq.rawValue,
                    note: note
                )
            )
        }

        let carStart = Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 1)) ?? .now
        context.insert(
            LoanItem(
                profileId: profileId,
                isSampleData: true,
                name: "Sample Car Loan [SAMPLE]",
                instituteName: "VW Bank / Audi Bank",
                purposeRaw: CreditPurpose.standardCredit.rawValue,
                principalEUR: 35000.00,
                annualInterestRate: 0.04892,
                monthlyEMI_EUR: 441.30,
                startDate: carStart,
                durationMonths: 96,
                isFullyAmortizing: true,
                fixedInterestYears: 8
            )
        )

        let homeStart = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1)) ?? .now
        context.insert(
            LoanItem(
                profileId: profileId,
                isSampleData: true,
                name: "Sample Home Mortgage [SAMPLE]",
                instituteName: "ING-DiBa",
                purposeRaw: CreditPurpose.houseCredit.rawValue,
                principalEUR: 420000.00,
                annualInterestRate: 0.035,
                monthlyEMI_EUR: 1890.00,
                startDate: homeStart,
                durationMonths: 240,
                isFullyAmortizing: false,
                fixedInterestYears: 15
            )
        )

        context.insert(WealthPillar(profileId: profileId, isSampleData: true, name: "Real Estate [SAMPLE]", category: "Real Estate", currentValueEUR: 500000.00, projected2030EUR: 560000.00))
        context.insert(WealthPillar(profileId: profileId, isSampleData: true, name: "Global ETFs & Gold ETCs [SAMPLE]", category: "ETFs", currentValueEUR: 180000.00, projected2030EUR: 250000.00))
        context.insert(WealthPillar(profileId: profileId, isSampleData: true, name: "Pension & Retirement Plan [SAMPLE]", category: "Pension", currentValueEUR: 95000.00, projected2030EUR: 140000.00))
        context.insert(WealthPillar(profileId: profileId, isSampleData: true, name: "Cash & Reserves [SAMPLE]", category: "Cash", currentValueEUR: 45000.00, projected2030EUR: 50000.00))
    }

    static func deleteAllData(for profileId: UUID, context: ModelContext) {
        ((try? context.fetch(FetchDescriptor<ExpenseItem>())) ?? []).filter { $0.profileId == profileId }.forEach { context.delete($0) }
        ((try? context.fetch(FetchDescriptor<IncomeItem>())) ?? []).filter { $0.profileId == profileId }.forEach { context.delete($0) }
        ((try? context.fetch(FetchDescriptor<CategoryDefinition>())) ?? []).filter { $0.profileId == profileId }.forEach { context.delete($0) }
        ((try? context.fetch(FetchDescriptor<LoanItem>())) ?? []).filter { $0.profileId == profileId }.forEach { context.delete($0) }
        ((try? context.fetch(FetchDescriptor<WealthPillar>())) ?? []).filter { $0.profileId == profileId }.forEach { context.delete($0) }
    }
}
