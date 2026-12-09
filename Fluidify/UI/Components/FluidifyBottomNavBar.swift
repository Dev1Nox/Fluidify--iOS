import SwiftUI

enum FluidTab: String, CaseIterable, Identifiable {
    case home = "Inicio"
    case explore = "Buscar"
    case library = "Biblioteca"
    case settings = "Ajustes"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .explore: return "magnifyingglass"
        case .library: return "music.note.list"
        case .settings: return "gearshape.fill"
        }
    }
}

struct FluidifyBottomNavBar: View {
    @Binding var selectedTab: FluidTab
    var settingsBadge: Bool = false
    @Namespace private var bubbleNS

    var body: some View {
        let tm = DesignThemeManager.shared

        HStack(spacing: 0) {
            ForEach(FluidTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    CupertinoHaptics.selection()
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.68)) {
                        selectedTab = tab
                    }
                } label: {
                    ZStack {
                        if isSelected && tm.isLiquidGlass {
                            Capsule(style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            FluidColors.accent.opacity(0.32),
                                            FluidColors.accent.opacity(0.14)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .overlay {
                                    Capsule(style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.6)
                                }
                                .matchedGeometryEffect(id: "navBubble", in: bubbleNS)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .frame(height: 52)
                        }

                        VStack(spacing: 3) {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 18, weight: isSelected ? .bold : .medium))
                                if tab == .settings && settingsBadge {
                                    Circle()
                                        .fill(FluidColors.alertDot)
                                        .frame(width: 7, height: 7)
                                        .offset(x: 4, y: -2)
                                }
                            }
                            Text(tab.rawValue)
                                .font(.system(size: 10, weight: isSelected ? .bold : .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? FluidColors.accent : FluidColors.onSurfaceVariant)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, tm.isLiquidGlass ? 10 : 6)
        .padding(.vertical, 6)
        .frame(height: 64)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            Capsule(style: .continuous)
                .fill(tm.triMode(Color(argbHex: 0xD9101015), FluidColors.surfaceContainerHigh, FluidColors.surfaceContainerHigh.opacity(0.94)))
                .background(Capsule(style: .continuous).fill(.ultraThinMaterial).opacity(tm.isLiquidGlass ? 0.75 : 0))
        }
        .clipShape(Capsule(style: .continuous))
        .overlay {
            if tm.isLiquidGlass {
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.38), Color.white.opacity(0.08)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.6
                    )
            } else if tm.isLegacy {
                Capsule(style: .continuous)
                    .strokeBorder(FluidColors.accent.opacity(0.18), lineWidth: 1)
            }
        }
        .shadow(color: Color.black.opacity(0.45), radius: 18, y: 8)
    }
}

struct FluidifyMiniPlayer: View {
    var onTap: () -> Void
    @State private var audio = AudioEngine.shared

    var body: some View {
        if let track = audio.state.currentTrack {
            let progress = audio.state.durationSeconds > 0
                ? min(max(audio.state.positionSeconds / audio.state.durationSeconds, 0), 1)
                : 0

            VStack(spacing: 0) {
                HStack(spacing: Space.md) {
                    TrackArtwork(urlString: track.artworkUrl, size: 44, cornerRadius: 10)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(FluidTypography.titleSmall)
                            .foregroundStyle(FluidColors.onSurface)
                            .lineLimit(1)
                        Text(track.artist)
                            .font(FluidTypography.bodySmall)
                            .foregroundStyle(FluidColors.onSurfaceVariant)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if audio.state.isBuffering {
                        ProgressView()
                            .tint(FluidColors.accent)
                            .frame(width: 34, height: 34)
                    } else {
                        Button {
                            CupertinoHaptics.light()
                            audio.togglePlayPause()
                        } label: {
                            Image(systemName: audio.state.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 19, weight: .bold))
                                .foregroundStyle(FluidColors.onSurface)
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        CupertinoHaptics.light()
                        audio.next()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(FluidColors.onSurfaceVariant)
                            .frame(width: 34, height: 36)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, Space.md)
                .padding(.vertical, 8)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color.white.opacity(0.12))
                        Rectangle()
                            .fill(FluidColors.accent)
                            .frame(width: geo.size.width * progress)
                    }
                }
                .frame(height: 2.5)
            }
            .fluidGlassCard(cornerRadius: FluidRadius.md, elevated: true)
            .contentShape(Rectangle())
            .onTapGesture {
                CupertinoHaptics.light()
                onTap()
            }
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onEnded { val in
                        if val.translation.height < -30 {
                            onTap()
                        } else if val.translation.width < -50 {
                            audio.next()
                        } else if val.translation.width > 50 {
                            audio.previous()
                        }
                    }
            )
        }
    }
}
