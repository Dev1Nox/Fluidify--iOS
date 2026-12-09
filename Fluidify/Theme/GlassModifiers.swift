import SwiftUI
import UIKit

enum CupertinoHaptics {
    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    static func medium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    static func heavy() {
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

struct LiquidGlassSpecularModifier: ViewModifier {
    var cornerRadius: CGFloat
    var enabled: Bool = DesignThemeManager.shared.isLiquidGlass

    func body(content: Content) -> some View {
        if enabled {
            content.overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.22),
                                Color.white.opacity(0.06),
                                Color.clear,
                                Color.clear,
                                Color.white.opacity(0.05)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .allowsHitTesting(false)
            }
        } else {
            content
        }
    }
}

struct LiquidGlassRimModifier: ViewModifier {
    var cornerRadius: CGFloat
    var strokeWidth: CGFloat = 0.6

    func body(content: Content) -> some View {
        let tm = DesignThemeManager.shared
        if tm.isLiquidGlass {
            content.overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.40),
                                Color.white.opacity(0.16),
                                Color.white.opacity(0.06)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: strokeWidth
                    )
                    .allowsHitTesting(false)
            }
        } else if tm.isLegacy {
            content.overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(FluidColors.glassRim, lineWidth: 1)
                    .allowsHitTesting(false)
            }
        } else {
            content
        }
    }
}

struct FluidGlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = FluidRadius.default
    var elevated: Bool = false

    func body(content: Content) -> some View {
        let tm = DesignThemeManager.shared
        let bg: Color = tm.triMode(
            elevated ? FluidColors.liquidGlassFillElevated : FluidColors.liquidGlassFill,
            elevated ? FluidColors.surfaceContainerHigh : FluidColors.surfaceContainer,
            elevated ? FluidColors.glassFillHigh : FluidColors.glassFillMid
        )
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(bg)
                    .background(.ultraThinMaterial.opacity(tm.isLiquidGlass ? 0.55 : 0))
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .modifier(LiquidGlassSpecularModifier(cornerRadius: cornerRadius))
            .modifier(LiquidGlassRimModifier(cornerRadius: cornerRadius))
            .shadow(
                color: tm.isLiquidGlass ? Color.black.opacity(0.35) : .clear,
                radius: tm.isLiquidGlass ? (elevated ? 18 : 10) : 0,
                y: tm.isLiquidGlass ? 6 : 0
            )
    }
}

extension View {
    func fluidGlassCard(cornerRadius: CGFloat = FluidRadius.default, elevated: Bool = false) -> some View {
        modifier(FluidGlassCardModifier(cornerRadius: cornerRadius, elevated: elevated))
    }

    func liquidGlassSpecular(cornerRadius: CGFloat = FluidRadius.default) -> some View {
        modifier(LiquidGlassSpecularModifier(cornerRadius: cornerRadius))
    }

    func liquidGlassRim(cornerRadius: CGFloat = FluidRadius.default, strokeWidth: CGFloat = 0.6) -> some View {
        modifier(LiquidGlassRimModifier(cornerRadius: cornerRadius, strokeWidth: strokeWidth))
    }
}
