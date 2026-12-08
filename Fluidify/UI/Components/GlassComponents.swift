import SwiftUI
import CoreImage.CIFilterBuiltins

struct GlassCard<Content: View>: View {
    var cornerRadius: CGFloat = FluidRadius.default
    var elevated: Bool = false
    var padding: CGFloat = Space.lg
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .fluidGlassCard(cornerRadius: cornerRadius, elevated: elevated)
    }
}

struct GlassPill: View {
    let title: String
    var icon: String? = nil
    var isSelected: Bool = false
    var action: () -> Void

    var body: some View {
        Button {
            CupertinoHaptics.selection()
            action()
        } label: {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                }
                Text(title)
                    .font(FluidTypography.labelMedium)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? FluidColors.onAccent : FluidColors.onSurface)
            .background {
                Capsule(style: .continuous)
                    .fill(isSelected ? FluidColors.accent : FluidColors.glassFillMid)
            }
            .overlay {
                if DesignThemeManager.shared.isLiquidGlass || DesignThemeManager.shared.isLegacy {
                    Capsule(style: .continuous)
                        .strokeBorder(
                            isSelected ? FluidColors.accent.opacity(0.6) : FluidColors.glassRim,
                            lineWidth: DesignThemeManager.shared.isLiquidGlass ? 0.6 : 1
                        )
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct PrimaryPlayButton: View {
    var isPlaying: Bool = false
    var size: CGFloat = 52
    var action: () -> Void

    var body: some View {
        Button {
            CupertinoHaptics.medium()
            action()
        } label: {
            ZStack {
                Circle()
                    .fill(FluidColors.accent)
                    .frame(width: size, height: size)
                    .shadow(color: FluidColors.accent.opacity(0.35), radius: 12, y: 4)
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: size * 0.40, weight: .bold))
                    .foregroundStyle(FluidColors.onAccent)
                    .offset(x: isPlaying ? 0 : 1.5)
            }
        }
        .buttonStyle(.plain)
    }
}

struct IconBadge: View {
    let systemName: String
    var color: Color = FluidColors.accent
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.16))
                .frame(width: size, height: size)
            Image(systemName: systemName)
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(color)
        }
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: Space.md) {
            IconBadge(systemName: icon, color: FluidColors.accent, size: 64)
            Text(title)
                .font(FluidTypography.headlineSmall)
                .foregroundStyle(FluidColors.onSurface)
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(FluidTypography.bodyMedium)
                .foregroundStyle(FluidColors.onSurfaceVariant)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Space.xl)
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(FluidTypography.labelLarge)
                        .foregroundStyle(FluidColors.onAccent)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(FluidColors.accent))
                }
                .padding(.top, Space.xs)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.xxl)
    }
}

struct FluidifyTopBar: View {
    let title: String
    var subtitle: String? = nil
    var trailing: AnyView? = nil

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(FluidTypography.headlineLarge)
                    .foregroundStyle(FluidColors.onSurface)
                if let subtitle {
                    Text(subtitle)
                        .font(FluidTypography.bodySmall)
                        .foregroundStyle(FluidColors.onSurfaceVariant)
                }
            }
            Spacer()
            if let trailing {
                trailing
            }
        }
        .padding(.horizontal, Space.lg)
        .padding(.top, Space.sm)
        .padding(.bottom, Space.xs)
    }
}

struct QRCodeView: View {
    let text: String
    var size: CGFloat = 180

    private let context = CIContext()
    private let filter = CIFilter.qrCodeGenerator()

    var body: some View {
        if let image = generateQR(from: text) {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
        }
    }

    private func generateQR(from string: String) -> UIImage? {
        filter.message = Data(string.utf8)
        guard let output = filter.outputImage,
              let cgimg = context.createCGImage(output, from: output.extent) else {
            return nil
        }
        return UIImage(cgImage: cgimg)
    }
}
