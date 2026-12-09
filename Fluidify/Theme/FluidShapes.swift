import SwiftUI

enum Space {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let huge: CGFloat = 48
}

enum FluidRadius {
    private static var tm: DesignThemeManager { DesignThemeManager.shared }

    static var sm: CGFloat { tm.triMode(8, 6, 8) }
    static var `default`: CGFloat { tm.triMode(14, 12, 16) }
    static var md: CGFloat { tm.triMode(20, 16, 24) }
    static var lg: CGFloat { tm.triMode(24, 24, 32) }
    static var xl: CGFloat { tm.triMode(32, 32, 48) }
}
