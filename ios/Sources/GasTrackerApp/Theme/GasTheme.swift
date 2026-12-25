import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public extension Color {
    /// Creates a Color from a 32-bit ARGB integer (e.g. `0xFFFF5A1F`).
    init(argb: Int64) {
        let u = UInt32(truncatingIfNeeded: argb)
        let a = Double((u >> 24) & 0xFF) / 255.0
        let r = Double((u >> 16) & 0xFF) / 255.0
        let g = Double((u >> 8) & 0xFF) / 255.0
        let b = Double(u & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }

    /// Darkens an sRGB color by multiplying RGB channels by `keep`.
    func darkened(keep: Double) -> Color {
        #if canImport(UIKit)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return Color(.sRGB, red: Double(r) * keep, green: Double(g) * keep, blue: Double(b) * keep, opacity: Double(a))
        #else
        return self.opacity(keep)
        #endif
    }
}

/// Complete Sport color tokens for light & dark mode — exact port of Android `GasColors`.
public struct GasColors: Equatable {
    public let isDark: Bool
    public let bg: Color
    public let card: Color
    public let ink: Color
    public let sub: Color
    public let line: Color
    public let acc: Color
    public let accInk: Color
    public let soft: Color
    public let accText: Color
    public let blk: Color
    public let blkInk: Color
    public let blkSub: Color
    public let warn: Color
    public let warnBg: Color

    public static func resolved(dark: Bool, paletteId: PaletteId) -> GasColors {
        let p = GasPalette.of(paletteId)
        if dark {
            return GasColors(
                isDark: true,
                bg: Color(hex: 0x0B0B0B),
                card: Color(hex: 0x171717),
                ink: Color(hex: 0xF5F5F2),
                sub: Color(hex: 0xA3A39B),
                line: Color(hex: 0x2A2A27),
                acc: p.accDark,
                accInk: p.accInkDark,
                soft: p.softDark,
                accText: p.accTextDark,
                blk: Color(hex: 0x1F1F1C),
                blkInk: .white,
                blkSub: Color(hex: 0xA3A39B),
                warn: Color(hex: 0xFFB86B),
                warnBg: Color(hex: 0x3A2A14)
            )
        } else {
            return GasColors(
                isDark: false,
                bg: .white,
                card: Color(hex: 0xF4F4F1),
                ink: Color(hex: 0x0E0E0E),
                sub: Color(hex: 0x66665F),
                line: Color(hex: 0xE3E3DD),
                acc: p.acc,
                accInk: p.accInk,
                soft: p.soft,
                accText: p.accText,
                blk: Color(hex: 0x0E0E0E),
                blkInk: .white,
                blkSub: Color(hex: 0xB4B4AC),
                warn: Color(hex: 0x8A4B00),
                warnBg: Color(hex: 0xFFF0C9)
            )
        }
    }
}

/// Exact 6 accent palettes ported from Android `Palettes`.
public struct GasPalette: Identifiable, Equatable {
    public let id: PaletteId
    public let acc: Color
    public let accInk: Color
    public let soft: Color
    public let accText: Color
    public let accDark: Color
    public let accInkDark: Color
    public let softDark: Color
    public let accTextDark: Color

    public static let all: [GasPalette] = [
        GasPalette(
            id: .sport,
            acc: Color(hex: 0xFF5A1F), accInk: Color(hex: 0x0E0E0E), soft: Color(hex: 0xFFE3D8), accText: Color(hex: 0xA82F0A),
            accDark: Color(hex: 0xFF6A33), accInkDark: Color(hex: 0x0B0B0B), softDark: Color(hex: 0x3A1D12), accTextDark: Color(hex: 0xFF8A5C)
        ),
        GasPalette(
            id: .fresh,
            acc: Color(hex: 0x0F9D7A), accInk: .white, soft: Color(hex: 0xD9F2E9), accText: Color(hex: 0x0A6B54),
            accDark: Color(hex: 0x2FD3A5), accInkDark: Color(hex: 0x04221A), softDark: Color(hex: 0x123629), accTextDark: Color(hex: 0x2FD3A5)
        ),
        GasPalette(
            id: .ocean,
            acc: Color(hex: 0x1F6FD1), accInk: .white, soft: Color(hex: 0xDCEAFB), accText: Color(hex: 0x1556A8),
            accDark: Color(hex: 0x5AA7FF), accInkDark: Color(hex: 0x07192F), softDark: Color(hex: 0x12294A), accTextDark: Color(hex: 0x8CC2FF)
        ),
        GasPalette(
            id: .lime,
            acc: Color(hex: 0x4D7C0F), accInk: .white, soft: Color(hex: 0xE6F2C9), accText: Color(hex: 0x3D6309),
            accDark: Color(hex: 0xC8F03C), accInkDark: Color(hex: 0x16200A), softDark: Color(hex: 0x28330F), accTextDark: Color(hex: 0xC8F03C)
        ),
        GasPalette(
            id: .berry,
            acc: Color(hex: 0x7048C9), accInk: .white, soft: Color(hex: 0xE9E0FA), accText: Color(hex: 0x5B35A8),
            accDark: Color(hex: 0xB79BFF), accInkDark: Color(hex: 0x1B1033), softDark: Color(hex: 0x2E2150), accTextDark: Color(hex: 0xCDB8FF)
        ),
        GasPalette(
            id: .graphite,
            acc: Color(hex: 0x0E0E0E), accInk: .white, soft: Color(hex: 0xE9E9E5), accText: Color(hex: 0x0E0E0E),
            accDark: Color(hex: 0xF5F5F2), accInkDark: Color(hex: 0x0B0B0B), softDark: Color(hex: 0x2A2A27), accTextDark: Color(hex: 0xF5F5F2)
        ),
    ]

    public static func of(_ id: PaletteId) -> GasPalette {
        all.first { $0.id == id } ?? all[0]
    }
}

private struct GasColorsKey: EnvironmentKey {
    static let defaultValue: GasColors = .resolved(dark: false, paletteId: .sport)
}

public extension EnvironmentValues {
    var gasColors: GasColors {
        get { self[GasColorsKey.self] }
        set { self[GasColorsKey.self] = newValue }
    }
}

/// Sport typography styles: bold tightly tracked geometric headlines and tabular numerals (`monospacedDigit`).
public enum GasType {
    public static let titleFont = Font.system(size: 38, weight: .heavy, design: .rounded)
    public static let titleTracking: CGFloat = -1.2

    public static let headingFont = Font.system(size: 21, weight: .heavy, design: .rounded)
    public static let headingTracking: CGFloat = -0.5

    public static let itemTitleFont = Font.system(size: 16, weight: .bold, design: .rounded)
    public static let bodyFont = Font.system(size: 14, weight: .medium)
    public static let bodyStrongFont = Font.system(size: 14, weight: .bold)
    public static let smallFont = Font.system(size: 12, weight: .medium)
    public static let tinyFont = Font.system(size: 11, weight: .semibold)
    public static let capsFont = Font.system(size: 11, weight: .semibold)
    public static let capsTracking: CGFloat = 0.7

    public static let numHeroFont = Font.system(size: 44, weight: .heavy, design: .rounded).monospacedDigit()
    public static let numBigFont = Font.system(size: 36, weight: .heavy, design: .rounded).monospacedDigit()
    public static let numMidFont = Font.system(size: 26, weight: .heavy, design: .rounded).monospacedDigit()
    public static let numInputFont = Font.system(size: 26, weight: .bold, design: .rounded).monospacedDigit()
    public static let numSmallFont = Font.system(size: 16, weight: .bold, design: .rounded).monospacedDigit()
    public static let monoFont = Font.system(size: 13, weight: .medium, design: .monospaced)
}

public extension ThemeMode {
    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
