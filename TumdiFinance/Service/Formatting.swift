import Foundation
import SwiftData
import SwiftUI
import UIKit

// MARK: - Currency Preference
enum AppCurrency: String, CaseIterable, Identifiable {
    case eur = "EUR"
    case inr = "INR"

    var id: String { rawValue }
    var symbol: String { self == .eur ? "€" : "₹" }
}

struct MoneyFormatter {
    private static var cache: [String: NumberFormatter] = [:]

    static func format(_ eurAmount: Double, currency: AppCurrency, eurToInr: Double = 98.50, decimals: Int = 2) -> String {
        if UserDefaults.standard.bool(forKey: "hideBalances") { return "\(currency.symbol) ••••" }
        let value = currency == .eur ? eurAmount : eurAmount * eurToInr
        let key = "\(currency.rawValue)_\(decimals)"
        let formatter: NumberFormatter
        if let existing = cache[key] {
            formatter = existing
        } else {
            let f = NumberFormatter()
            f.numberStyle = .currency
            f.currencyCode = currency.rawValue
            f.currencySymbol = currency.symbol
            f.maximumFractionDigits = decimals
            f.minimumFractionDigits = decimals
            f.locale = Locale(identifier: currency == .eur ? "de_DE" : "en_IN")
            cache[key] = f
            formatter = f
        }
        return formatter.string(from: NSNumber(value: value)) ?? "\(currency.symbol)\(String(format: "%.\(decimals)f", value))"
    }
}

// MARK: - Amount Input
/// Parses money typed as 1000, 1.000, 1,000, 1.234,56, 1,234.56 or 1,00,000.
enum AmountParser {
    static func parse(_ text: String) -> Double? {
        var s = text.filter { !$0.isWhitespace && !"€₹'’".contains($0) }
        guard !s.isEmpty, s.allSatisfy({ "0123456789.,".contains($0) }) else { return nil }
        let dot = s.lastIndex(of: ".")
        let comma = s.lastIndex(of: ",")
        var decimalMark: Character? = nil
        if let d = dot, let c = comma {
            decimalMark = d > c ? "." : ","
        } else if dot != nil || comma != nil {
            let mark: Character = dot != nil ? "." : ","
            let parts = s.split(separator: mark, omittingEmptySubsequences: false)
            // One separator followed by exactly three digits means thousands.
            let isGrouping = parts.count > 2 ||
                (parts[1].count == 3 && (1...3).contains(parts[0].count) && parts[0] != "0")
            if !isGrouping { decimalMark = mark }
        }
        if let mark = decimalMark {
            guard s.filter({ $0 == mark }).count == 1 else { return nil }
            s.removeAll { ($0 == "." || $0 == ",") && $0 != mark }
            s = s.replacingOccurrences(of: ",", with: ".")
        } else {
            s.removeAll { $0 == "." || $0 == "," }
        }
        return Double(s)
    }
}

// MARK: - Expense Billing / Occurrence Frequency
enum ExpenseFrequency: String, CaseIterable, Identifiable, Codable {
    case monthly = "Monthly"
    case quarterly = "Quarterly"
    case halfYearly = "Half-Yearly"
    case yearly = "Yearly"
    case oneTime = "One-Time"

    var id: String { rawValue }

    var shortBadge: String {
        switch self {
        case .monthly: return "M"
        case .quarterly: return "Q"
        case .halfYearly: return "HY"
        case .yearly: return "Y"
        case .oneTime: return "OT"
        }
    }

    var descriptionText: String {
        switch self {
        case .monthly: return "1:1 — full entered amount is counted in Monthly analysis."
        case .quarterly: return "÷3 — entered amount is divided by 3 for Monthly analysis."
        case .halfYearly: return "÷6 — entered amount is divided by 6 for Monthly analysis."
        case .yearly: return "÷12 — entered amount is divided by 12 for Monthly analysis."
        case .oneTime: return "One-time entry — counted 1:1 in the current Monthly view."
        }
    }

    func monthlyAmount(from enteredAmountEUR: Double) -> Double {
        switch self {
        case .monthly, .oneTime:
            return enteredAmountEUR
        case .quarterly:
            return enteredAmountEUR / 3.0
        case .halfYearly:
            return enteredAmountEUR / 6.0
        case .yearly:
            return enteredAmountEUR / 12.0
        }
    }
}
