import SwiftUI

enum FluidTypography {
    private static var tm: DesignThemeManager { DesignThemeManager.shared }

    private static func bodyFont(size: CGFloat, weight: Font.Weight) -> Font {
        switch tm.current {
        case .legacy:
            return .custom("PlusJakartaSans-Regular", size: size).weight(weight)
        case .grafito:
            return .custom("HankenGrotesk-Regular", size: size).weight(weight)
        case .liquidGlass:
            return .system(size: size, weight: weight, design: .default)
        }
    }

    private static func displayFont(size: CGFloat, weight: Font.Weight) -> Font {
        switch tm.current {
        case .legacy:
            return .custom("PlusJakartaSans-Regular", size: size).weight(weight)
        case .grafito:
            return .custom("BricolageGrotesque-Regular", size: size).weight(weight)
        case .liquidGlass:
            return .system(size: size, weight: weight, design: .rounded)
        }
    }

    static var displayLarge: Font { displayFont(size: 40, weight: .heavy) }
    static var displayMedium: Font { displayFont(size: 45, weight: .bold) }
    static var displaySmall: Font { displayFont(size: 32, weight: .bold) }
    static var headlineLarge: Font { displayFont(size: 24, weight: .bold) }
    static var headlineMedium: Font { displayFont(size: 28, weight: .bold) }
    static var headlineSmall: Font { displayFont(size: 20, weight: .semibold) }
    static var titleLarge: Font { displayFont(size: 22, weight: .semibold) }
    static var titleMedium: Font { bodyFont(size: 16, weight: .semibold) }
    static var titleSmall: Font { bodyFont(size: 14, weight: .semibold) }
    static var bodyLarge: Font { bodyFont(size: 16, weight: .regular) }
    static var bodyMedium: Font { bodyFont(size: 14, weight: .regular) }
    static var bodySmall: Font { bodyFont(size: 12, weight: .regular) }
    static var labelLarge: Font { bodyFont(size: 13, weight: .bold) }
    static var labelMedium: Font { bodyFont(size: 12, weight: .semibold) }
    static var labelSmall: Font { bodyFont(size: 11, weight: .bold) }
}
