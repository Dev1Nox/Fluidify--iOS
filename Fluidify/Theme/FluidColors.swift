import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    init(argbHex: UInt32) {
        let a = Double((argbHex >> 24) & 0xFF) / 255.0
        let r = Double((argbHex >> 16) & 0xFF) / 255.0
        let g = Double((argbHex >> 8) & 0xFF) / 255.0
        let b = Double(argbHex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

enum FluidColors {
    private static var tm: DesignThemeManager { DesignThemeManager.shared }

    static var voidObsidian: Color {
        tm.triMode(Color(hex: 0x000000), Color(hex: 0x0B0B0D), Color(hex: 0x0A0B10))
    }
    static var surface: Color {
        tm.triMode(Color(hex: 0x0A0A0A), Color(hex: 0x121214), Color(hex: 0x121318))
    }
    static var surfaceContainerLowest: Color {
        tm.triMode(Color(hex: 0x050505), Color(hex: 0x0E0E10), Color(hex: 0x0D0E13))
    }
    static var surfaceContainerLow: Color {
        tm.triMode(Color(hex: 0x111111), Color(hex: 0x161618), Color(hex: 0x1A1B21))
    }
    static var surfaceContainer: Color {
        tm.triMode(Color(hex: 0x161616), Color(hex: 0x1B1B1E), Color(hex: 0x1E1F25))
    }
    static var surfaceContainerHigh: Color {
        tm.triMode(Color(hex: 0x1C1C1E), Color(hex: 0x232326), Color(hex: 0x292A2F))
    }
    static var surfaceContainerHighest: Color {
        tm.triMode(Color(hex: 0x2C2C2E), Color(hex: 0x2C2C30), Color(hex: 0x34343A))
    }
    static var surfaceBright: Color {
        tm.triMode(Color(hex: 0x3A3A3C), Color(hex: 0x343439), Color(hex: 0x38393F))
    }

    static var onSurface: Color {
        tm.triMode(.white, Color(hex: 0xEDEDEF), .white)
    }
    static var onSurfaceVariant: Color {
        tm.triMode(Color(argbHex: 0x99EBEBF5), Color(hex: 0xA6A6AE), Color(hex: 0xBBCBB8))
    }
    static var onSurfaceMuted: Color {
        tm.triMode(Color(argbHex: 0x4DEBEBF5), Color(hex: 0x8A8A92), Color.white.opacity(0.60))
    }
    static var outline: Color {
        tm.triMode(Color.white.opacity(0.20), Color(hex: 0x6E6E76), Color(hex: 0x859583))
    }
    static var outlineVariant: Color {
        tm.triMode(Color.white.opacity(0.12), Color(hex: 0x2E2E33), Color(hex: 0x3C4A3C))
    }

    static var primaryEmerald: Color {
        tm.triMode(Color(hex: 0x30D158), Color(hex: 0x2ED47A), Color(hex: 0x1ED760))
    }
    static var primaryEmeraldBright: Color {
        tm.triMode(Color(hex: 0x63E67E), Color(hex: 0x6AE8A3), Color(hex: 0x4CF479))
    }
    static var secondaryCyan: Color {
        tm.triMode(Color(hex: 0x64D2FF), Color(hex: 0x22C3E6), Color(hex: 0x06B6D4))
    }
    static var tertiaryViolet: Color {
        tm.triMode(Color(hex: 0xBF5AF2), Color(hex: 0xA78BFA), Color(hex: 0xA855F7))
    }
    static var primaryCrimson: Color {
        tm.triMode(Color(hex: 0xFF453A), Color(hex: 0xFF4D6A), Color(hex: 0xFF2A55))
    }
    static var primaryAmber: Color {
        tm.triMode(Color(hex: 0xFF9F0A), Color(hex: 0xFFA726), Color(hex: 0xFF9F0A))
    }
    static var primaryRose: Color {
        tm.triMode(Color(hex: 0xFF375F), Color(hex: 0xF2699A), Color(hex: 0xF0507F))
    }
    static var primaryBlue: Color {
        tm.triMode(Color(hex: 0x0A84FF), Color(hex: 0x5B9BFF), Color(hex: 0x3B82F6))
    }

    static var accent: Color {
        switch tm.variant {
        case .emerald: return primaryEmerald
        case .cyan: return secondaryCyan
        case .violet: return tertiaryViolet
        case .crimson: return primaryCrimson
        case .amber: return primaryAmber
        case .rose: return primaryRose
        case .blue: return primaryBlue
        }
    }

    static var onAccent: Color {
        switch tm.variant {
        case .emerald: return tm.triMode(Color(hex: 0x003310), Color(hex: 0x04210F), Color(hex: 0x003913))
        case .cyan: return Color(hex: 0x003040)
        case .violet: return Color(hex: 0x1A0033)
        case .crimson: return Color(hex: 0x3D000D)
        case .amber: return Color(hex: 0x3D2200)
        case .rose: return Color(hex: 0x3D0020)
        case .blue: return Color(hex: 0x00132E)
        }
    }

    static var danger: Color { Color(hex: 0xFF6B6B) }
    static var warning: Color { primaryAmber }
    static var success: Color { primaryEmerald }
    static var alertDot: Color { tm.triMode(Color(hex: 0xFF3B30), Color(hex: 0xFF5A4F), Color(hex: 0xFF3B30)) }

    static var glassFillLow: Color {
        tm.triMode(Color.white.opacity(0.08), Color.white.opacity(0.03), Color.white.opacity(0.04))
    }
    static var glassFillMid: Color {
        tm.triMode(Color.white.opacity(0.12), Color.white.opacity(0.06), Color.white.opacity(0.08))
    }
    static var glassFillHigh: Color {
        tm.triMode(Color.white.opacity(0.17), Color.white.opacity(0.09), Color.white.opacity(0.12))
    }
    static var glassRim: Color {
        tm.triMode(Color.white.opacity(0.20), Color.white.opacity(0.10), Color.white.opacity(0.22))
    }

    static let liquidGlassFillUltraThin = Color.white.opacity(0.06)
    static let liquidGlassFill = Color.white.opacity(0.11)
    static let liquidGlassFillElevated = Color.white.opacity(0.18)
    static let liquidGlassFillThick = Color(argbHex: 0xE0121217)
    static let liquidGlassRim = Color.white.opacity(0.20)
    static let liquidGlassSeparator = Color(argbHex: 0x59545458)

    static let appleMusicPink = Color(hex: 0xFF2D55)
    static let appleBlue = Color(hex: 0x0A84FF)
}
