import Foundation
import SwiftData
import SwiftUI
import UIKit

// MARK: - Hex Color Helper
extension Color {
    init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        guard Scanner(string: cleaned).scanHexInt64(&int) else { return nil }
        let r, g, b: Double
        switch cleaned.count {
        case 6:
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        default:
            return nil
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }

    func toHexString() -> String? {
        let uiColor = UIColor(self)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        guard uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        let ri = Int((max(0, min(1, r)) * 255.0).rounded())
        let gi = Int((max(0, min(1, g)) * 255.0).rounded())
        let bi = Int((max(0, min(1, b)) * 255.0).rounded())
        return String(format: "#%02X%02X%02X", ri, gi, bi)
    }
}

// MARK: - Modern Fintech Theme Palette (Slate-Blue & Warm-Amber)
enum AppTheme {
    static let slateBlue = SleekBluePalette.adaptive(light: UIColor(Color(hex: "#121212") ?? .gray), dark: UIColor(Color(hex: "#E8D7C3") ?? .gray))
    static let warmAmber = SleekBluePalette.adaptive(light: UIColor(Color(hex: "#C89B6E") ?? .gray), dark: UIColor(Color(hex: "#D9AE82") ?? .gray))
    static let espresso = SleekBluePalette.adaptive(light: UIColor(Color(hex: "#040505") ?? .gray), dark: UIColor(Color(hex: "#FCEEDE") ?? .gray))
    static let bronze = SleekBluePalette.adaptive(light: UIColor(Color(hex: "#946B4E") ?? .gray), dark: UIColor(Color(hex: "#C89B6E") ?? .gray))
    static let iceGray = SleekBluePalette.adaptive(light: UIColor(Color(hex: "#FCEEDE") ?? .gray), dark: UIColor(Color(hex: "#2E2C2A") ?? .gray))
    static let mistBlue = SleekBluePalette.adaptive(light: UIColor(Color(hex: "#E8D7C3") ?? .gray), dark: UIColor(Color(hex: "#413E3A") ?? .gray))
    static let coolMuted = SleekBluePalette.adaptive(light: UIColor(Color(hex: "#5C5650") ?? .gray), dark: UIColor(Color(hex: "#B9B0A6") ?? .gray))
}

// MARK: - MP Logo Theme Engine (Warm Cream #FCEEDE + Obsidian Charcoal #040505, Light-Only)
struct GlassTabSpec {
    let index: Int
    let title: String
    let mainHex: String
    let gradientBgHex: String

    // Derived directly from MP Logo (#FCEEDE cream tile + #040505 charcoal tile)
    static let all: [GlassTabSpec] = [
        .init(index: 0, title: "Overview",    mainHex: "#040505", gradientBgHex: "#FCEEDE"),
        .init(index: 1, title: "Monthly",     mainHex: "#121212", gradientBgHex: "#FFF9F2"),
        .init(index: 2, title: "Indices",     mainHex: "#040505", gradientBgHex: "#FCEEDE"),
        .init(index: 3, title: "Analysis AI", mainHex: "#121212", gradientBgHex: "#FFF9F2"),
        .init(index: 4, title: "Retire",      mainHex: "#040505", gradientBgHex: "#FCEEDE"),
        .init(index: 5, title: "Credits",     mainHex: "#121212", gradientBgHex: "#FFF9F2")
    ]

    static func spec(forTab index: Int) -> GlassTabSpec {
        all.first(where: { $0.index == index }) ?? all[0]
    }
}

enum SleekBluePalette {
    // Adaptive Light & Dark Palette matched to MoneyPsychology:
    // Light: Warm Cream (#FCEEDE / #FFF9F2), Pure White (#FFFFFF), Obsidian Ink (#040505)
    // Dark:  Deep Charcoal (#141416 / #1E1E22), Warm Cream Ink (#FCEEDE), Muted Sand (#B9B0A6)
    static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark ? dark : light
        })
    }

    static let pureWhite = adaptive(
        light: UIColor.white,
        dark: UIColor(red: 0.110, green: 0.110, blue: 0.122, alpha: 1.0) // #1C1C1F Card Surface
    )
    static let crispIceBlue = adaptive(
        light: UIColor(red: 1.00, green: 0.976, blue: 0.949, alpha: 1.0), // #FFF9F2
        dark: UIColor(red: 0.071, green: 0.071, blue: 0.078, alpha: 1.0) // #121214 Canvas
    )
    static let softSkyTint = adaptive(
        light: UIColor(red: 0.988, green: 0.933, blue: 0.871, alpha: 1.0), // #FCEEDE
        dark: UIColor(red: 0.180, green: 0.173, blue: 0.165, alpha: 1.0)  // #2E2C2A Pill Surface
    )
    static let borderBlue = adaptive(
        light: UIColor(red: 0.910, green: 0.843, blue: 0.765, alpha: 1.0), // #E8D7C3
        dark: UIColor(red: 0.255, green: 0.243, blue: 0.228, alpha: 1.0)  // #413E3A Border
    )
    static let royalBlue = adaptive(
        light: UIColor(red: 0.016, green: 0.020, blue: 0.020, alpha: 1.0), // #040505
        dark: UIColor(red: 0.988, green: 0.933, blue: 0.871, alpha: 1.0)  // #FCEEDE
    )
    static let azureBlue = adaptive(
        light: UIColor(red: 0.118, green: 0.118, blue: 0.125, alpha: 1.0), // #1E1E20
        dark: UIColor(red: 0.910, green: 0.843, blue: 0.765, alpha: 1.0)  // #E8D7C3
    )
    static let darkBlueInk = adaptive(
        light: UIColor(red: 0.016, green: 0.020, blue: 0.020, alpha: 1.0), // #040505
        dark: UIColor(red: 0.988, green: 0.933, blue: 0.871, alpha: 1.0)  // #FCEEDE
    )
    static let navyMutedInk = adaptive(
        light: UIColor(red: 0.361, green: 0.337, blue: 0.314, alpha: 1.0), // #5C5650
        dark: UIColor(red: 0.725, green: 0.690, blue: 0.651, alpha: 1.0)  // #B9B0A6
    )
    static let positiveGreen = adaptive(
        light: UIColor(red: 31.0/255.0, green: 122.0/255.0, blue: 90.0/255.0, alpha: 1.0), // #1F7A5A
        dark: UIColor(red: 74.0/255.0, green: 201.0/255.0, blue: 155.0/255.0, alpha: 1.0)   // #4AC99B
    )
    static let negativeRed = adaptive(
        light: UIColor(red: 185.0/255.0, green: 28.0/255.0, blue: 28.0/255.0, alpha: 1.0), // #B91C1C
        dark: UIColor(red: 248.0/255.0, green: 113.0/255.0, blue: 113.0/255.0, alpha: 1.0)  // #F87171
    )
}

struct GlassThemeEngine {
    let mainHex: String
    let gradientBgHex: String
    let colorScheme: ColorScheme

    var mainColor: Color { Color(hex: mainHex) ?? SleekBluePalette.royalBlue }
    var gradientColor: Color { Color(hex: gradientBgHex) ?? SleekBluePalette.softSkyTint }

    var isDark: Bool { false }

    // Crisp White & Blue surfaces (no heavy blur/shadow lag)
    var glassFill: Color { SleekBluePalette.pureWhite }
    var heroGlassFill: Color { SleekBluePalette.pureWhite }
    var insetGlassFill: Color { SleekBluePalette.crispIceBlue }

    // Dark Blue inks so text and numbers are always sharp and legible on White/Blue
    var heroPrimaryInk: Color { SleekBluePalette.darkBlueInk }
    var heroSecondaryInk: Color { SleekBluePalette.darkBlueInk }
    var heroMutedInk: Color { SleekBluePalette.navyMutedInk }
    var heroDividerColor: Color { SleekBluePalette.borderBlue }

    var accentBadgeBg: Color { SleekBluePalette.softSkyTint }
    var accentBadgeInk: Color { SleekBluePalette.darkBlueInk }

    var glassBorder: LinearGradient {
        LinearGradient(
            colors: [SleekBluePalette.borderBlue, mainColor.opacity(0.35)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var insetBorder: LinearGradient {
        LinearGradient(
            colors: [SleekBluePalette.borderBlue.opacity(0.85), SleekBluePalette.softSkyTint],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var primaryInk: Color { SleekBluePalette.darkBlueInk }
    var secondaryInk: Color { SleekBluePalette.navyMutedInk }
    var accentInk: Color { SleekBluePalette.pureWhite }

    var ambientGlassGradient: LinearGradient {
        LinearGradient(colors: [SleekBluePalette.crispIceBlue, SleekBluePalette.crispIceBlue],
                       startPoint: .top, endPoint: .bottom)
    }

    var heroGlassGradient: LinearGradient {
        LinearGradient(
            colors: [
                SleekBluePalette.pureWhite,
                SleekBluePalette.crispIceBlue,
                SleekBluePalette.softSkyTint
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

struct GlassPanelModifier: ViewModifier {
    let theme: GlassThemeEngine
    var cornerRadius: CGFloat = 20

    func body(content: Content) -> some View {
        content.background(theme.glassFill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct GlassHeroModifier: ViewModifier {
    let theme: GlassThemeEngine
    var cornerRadius: CGFloat = 22

    func body(content: Content) -> some View {
        content.background(theme.heroGlassFill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct GlassInsetModifier: ViewModifier {
    let theme: GlassThemeEngine
    var cornerRadius: CGFloat = 12

    func body(content: Content) -> some View {
        content.background(theme.insetGlassFill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

extension View {
    func glassPanel(theme: GlassThemeEngine, cornerRadius: CGFloat = 20) -> some View {
        modifier(GlassPanelModifier(theme: theme, cornerRadius: cornerRadius))
    }

    func glassHero(theme: GlassThemeEngine, cornerRadius: CGFloat = 22) -> some View {
        modifier(GlassHeroModifier(theme: theme, cornerRadius: cornerRadius))
    }

    func glassInset(theme: GlassThemeEngine, cornerRadius: CGFloat = 12) -> some View {
        modifier(GlassInsetModifier(theme: theme, cornerRadius: cornerRadius))
    }
}
