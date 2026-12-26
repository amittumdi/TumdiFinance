import Foundation
import SwiftData
import SwiftUI
import UIKit

// MARK: - Curated Symbol Picker Options
enum SymbolCatalog {
    static let sfSymbols: [String] = [
        "folder.fill", "creditcard.fill", "cart.fill", "house.fill", "bolt.fill",
        "car.fill", "airplane", "shield.checkered", "repeat.circle.fill",
        "chart.line.uptrend.xyaxis", "sparkles", "gift.fill", "heart.fill",
        "dumbbell.fill", "gamecontroller.fill", "book.fill", "bag.fill", "wrench.and.screwdriver.fill", "music.note", "play.tv.fill", "phone.fill", "wifi", "drop.fill", "flame.fill", "shippingbox.fill"
    ]

    static let colorHexes: [String] = [
        "#2563EB", "#1D4ED8", "#0284C7", "#0891B2", "#0D9488", "#059669",
        "#16A34A", "#65A30D", "#CA8A04", "#D97706", "#EA580C", "#DC2626",
        "#E11D48", "#DB2777", "#C026D3", "#9333EA", "#7C3AED", "#4F46E5",
        "#3B82F6", "#14B8A6", "#84CC16", "#F59E0B", "#F97316", "#64748B"
    ]
}

// MARK: - Top-Rated ETFs & Gold ETCs Presets
struct AssetPreset: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let ticker: String
    let assetType: String // "ETF" or "Gold ETC"
}

enum InvestmentPresets {
    static let popularFunds: [AssetPreset] = [
        AssetPreset(name: "iShares Core MSCI World UCITS ETF", ticker: "IWDA / EUNL", assetType: "ETF"),
        AssetPreset(name: "Vanguard FTSE All-World UCITS ETF", ticker: "VWCE", assetType: "ETF"),
        AssetPreset(name: "Invesco EQQQ Nasdaq-100 UCITS ETF", ticker: "EQQQ", assetType: "ETF"),
        AssetPreset(name: "Xtrackers MSCI India Swap UCITS ETF", ticker: "XCS6", assetType: "ETF"),
        AssetPreset(name: "iShares Core S&P 500 UCITS ETF", ticker: "CSPX / SXR8", assetType: "ETF"),
        AssetPreset(name: "Xetra-Gold ETC", ticker: "4GLD", assetType: "Gold ETC"),
        AssetPreset(name: "EUWAX Gold II ETC", ticker: "EWG2", assetType: "Gold ETC")
    ]
}

// MARK: - German Credit Institutes Catalog
enum GermanCreditInstitutes {
    static let presets: [String] = [
        "Sparkasse",
        "Volksbank / Raiffeisenbank",
        "ING-DiBa",
        "Deutsche Bank",
        "Commerzbank",
        "DKB (Deutsche Kreditbank)",
        "Postbank",
        "HypoVereinsbank (UniCredit)",
        "Santander Consumer Bank",
        "Targobank",
        "Consors Finanz",
        "KfW (Kreditanstalt für Wiederaufbau)",
        "Interhyp",
        "Dr. Klein",
        "Allianz Baufinanzierung",
        "Schwäbisch Hall",
        "Wüstenrot",
        "VW Bank / Audi Bank",
        "BMW Bank",
        "Mercedes-Benz Bank",
        "Other (Enter Manually)"
    ]

    static let fixedRateOptions: [Int] = [5, 10, 15, 20, 25, 30]
}

// MARK: - Credit Purpose Types
enum CreditPurpose: String, CaseIterable, Identifiable {
    case houseCredit = "House Credit (Baufinanzierung)"
    case standardCredit = "General / Car / Other Credit"

    var id: String { rawValue }
    var shortLabel: String {
        self == .houseCredit ? "House Credit" : "Standard Credit"
    }
}

// MARK: - SwiftData Models (100% Local On-Device, cloudKitDatabase: .none)

// MARK: - Merchant & Provider Logo Badge Catalog
struct MerchantBadgeStyle {
    let label: String       // Short monogram or nil to use SF Symbol
    let systemImage: String
    let backgroundHex: String
    let foregroundHex: String
}

enum MerchantLogoCatalog {
    static func resolve(title: String, note: String = "", fallbackSymbol: String = "circle.grid.2x2.fill", fallbackHex: String = "#6C9ADA") -> MerchantBadgeStyle {
        let key = (title + " " + note).lowercased()

        // Streaming & Digital Subscriptions
        if key.contains("spotify") {
            return .init(label: "S", systemImage: "music.note", backgroundHex: "#1DB954", foregroundHex: "#FFFFFF")
        }
        if key.contains("netflix") {
            return .init(label: "N", systemImage: "play.tv.fill", backgroundHex: "#E50914", foregroundHex: "#FFFFFF")
        }
        if key.contains("prime") || key.contains("amazon prime") {
            return .init(label: "P", systemImage: "play.rectangle.fill", backgroundHex: "#00A8E1", foregroundHex: "#FFFFFF")
        }
        if key.contains("amazon") {
            return .init(label: "a", systemImage: "shippingbox.fill", backgroundHex: "#232F3E", foregroundHex: "#FF9900")
        }
        if key.contains("disney") {
            return .init(label: "D+", systemImage: "sparkles.tv.fill", backgroundHex: "#113CCF", foregroundHex: "#FFFFFF")
        }
        if key.contains("youtube") {
            return .init(label: "", systemImage: "play.rectangle.fill", backgroundHex: "#FF0000", foregroundHex: "#FFFFFF")
        }
        if key.contains("icloud") || key.contains("apple") {
            return .init(label: "", systemImage: "apple.logo", backgroundHex: "#1E1B1A", foregroundHex: "#FFFFFF")
        }
        if key.contains("openai") || key.contains("chatgpt") || key.contains("gemini") || key.contains("cloud") || key.contains("software") {
            return .init(label: "", systemImage: "cloud.fill", backgroundHex: "#6C9ADA", foregroundHex: "#FFFFFF")
        }

        // Telecom, Telephone & Internet
        if key.contains("telekom") || key.contains("o2") || key.contains("vodafone") || key.contains("1&1") || key.contains("telephone") || key.contains("telefon") || key.contains("mobile") || key.contains("handy") || key.contains("phone") || key.contains("sim") {
            return .init(label: "", systemImage: "phone.fill", backgroundHex: "#6C9ADA", foregroundHex: "#FFFFFF")
        }
        if key.contains("internet") || key.contains("wifi") || key.contains("wi-fi") || key.contains("dsl") || key.contains("fiber") || key.contains("fritz") {
            return .init(label: "", systemImage: "wifi", backgroundHex: "#4A78B8", foregroundHex: "#FFFFFF")
        }

        // Utilities: Electricity, Heating, Gas, Water
        if key.contains("electric") || key.contains("strom") || key.contains("enbw") || key.contains("vattenfall") || key.contains("e.on") || key.contains("eon") || key.contains("lichtblick") || key.contains("power") {
            return .init(label: "", systemImage: "bolt.fill", backgroundHex: "#E19E44", foregroundHex: "#1E1B1A")
        }
        if key.contains("water") || key.contains("wasser") {
            return .init(label: "", systemImage: "drop.fill", backgroundHex: "#5B9BD5", foregroundHex: "#FFFFFF")
        }
        if key.contains("gas") || key.contains("heat") || key.contains("heiz") {
            return .init(label: "", systemImage: "flame.fill", backgroundHex: "#D97742", foregroundHex: "#FFFFFF")
        }
        if key.contains("utility") || key.contains("utilities") || key.contains("nebenkosten") {
            return .init(label: "", systemImage: "house.and.flag.fill", backgroundHex: "#946B4E", foregroundHex: "#FFFFFF")
        }

        // Investments & Gold
        if key.contains("gold") || key.contains("xetra") || key.contains("euw") || key.contains("etc") {
            return .init(label: "Au", systemImage: "circle.fill", backgroundHex: "#E19E44", foregroundHex: "#1E1B1A")
        }
        if key.contains("etf") || key.contains("ishares") || key.contains("vanguard") || key.contains("msci") || key.contains("nasdaq") || key.contains("s&p") {
            return .init(label: "", systemImage: "chart.line.uptrend.xyaxis", backgroundHex: "#1E1B1A", foregroundHex: "#6C9ADA")
        }

        // Auto & Transport
        if key.contains("fuel") || key.contains("petrol") || key.contains("diesel") || key.contains("tank") || key.contains("ev") || key.contains("charge") {
            return .init(label: "", systemImage: "fuelpump.fill", backgroundHex: "#946B4E", foregroundHex: "#FFFFFF")
        }
        if key.contains("car") || key.contains("auto") || key.contains("vw") || key.contains("kfz") {
            return .init(label: "", systemImage: "car.fill", backgroundHex: "#1E1B1A", foregroundHex: "#FFFFFF")
        }

        // Insurance, Travel & Everyday
        if key.contains("insurance") || key.contains("versicherung") || key.contains("allianz") || key.contains("huk") || key.contains("health") || key.contains("haftpflicht") {
            return .init(label: "", systemImage: "shield.checkered", backgroundHex: "#4A78B8", foregroundHex: "#FFFFFF")
        }
        if key.contains("holiday") || key.contains("travel") || key.contains("flight") || key.contains("hotel") || key.contains("urlaub") {
            return .init(label: "", systemImage: "airplane", backgroundHex: "#E19E44", foregroundHex: "#1E1B1A")
        }
        if key.contains("grocery") || key.contains("groceries") || key.contains("rewe") || key.contains("edeka") || key.contains("lidl") || key.contains("aldi") || key.contains("dm") {
            return .init(label: "", systemImage: "cart.fill", backgroundHex: "#946B4E", foregroundHex: "#FFFFFF")
        }

        return .init(label: "", systemImage: fallbackSymbol, backgroundHex: fallbackHex, foregroundHex: "#FFFFFF")
    }
}
