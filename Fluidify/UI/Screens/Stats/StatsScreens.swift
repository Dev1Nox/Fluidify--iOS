import SwiftUI

struct WrappedScreen: View {
    @State private var db = LocalDatabase.shared
    @State private var storyImage: UIImage?

    var body: some View {
        let stats = db.computeWrappedStats()

        ScrollView {
            VStack(spacing: Space.xl) {
                storyCard(stats: stats)
                    .padding(.horizontal, Space.lg)

                if let storyImage {
                    ShareLink(
                        item: Image(uiImage: storyImage),
                        preview: SharePreview("Mi Fluidify Wrapped", image: Image(uiImage: storyImage))
                    ) {
                        Label("Exportar historia (1080×1920)", systemImage: "square.and.arrow.up")
                            .font(FluidTypography.labelLarge)
                            .foregroundStyle(FluidColors.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Capsule().fill(FluidColors.accent))
                    }
                    .padding(.horizontal, Space.lg)
                }
            }
            .padding(.vertical, Space.lg)
        }
        .background(FluidColors.voidObsidian)
        .navigationTitle("Tu Wrapped")
        .onAppear {
            let renderer = ImageRenderer(content: storyCard(stats: stats).frame(width: 360, height: 640))
            renderer.scale = 3.0
            storyImage = renderer.uiImage
        }
    }

    private func storyCard(stats: WrappedStats) -> some View {
        VStack(alignment: .leading, spacing: Space.lg) {
            HStack {
                Text("FLUIDIFY WRAPPED")
                    .font(FluidTypography.labelLarge)
                    .foregroundStyle(FluidColors.accent)
                Spacer()
                Text("Top \(stats.topPercentile)%")
                    .font(FluidTypography.labelMedium)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(FluidColors.accent.opacity(0.22)))
                    .foregroundStyle(FluidColors.accent)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("\(stats.totalMinutes)")
                    .font(.system(size: 52, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Text("minutos escuchados • \(stats.totalPlays) reproducciones")
                    .font(FluidTypography.bodyMedium)
                    .foregroundStyle(.white.opacity(0.75))
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Tu personalidad musical")
                    .font(FluidTypography.labelMedium)
                    .foregroundStyle(.white.opacity(0.6))
                Text(stats.personality.rawValue)
                    .font(FluidTypography.headlineMedium)
                    .foregroundStyle(.white)
                Text(stats.personality.subtitle)
                    .font(FluidTypography.bodySmall)
                    .foregroundStyle(.white.opacity(0.75))
            }

            if !stats.topTracks.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Top canciones")
                        .font(FluidTypography.labelMedium)
                        .foregroundStyle(.white.opacity(0.6))
                    ForEach(Array(stats.topTracks.enumerated()), id: \.element.id) { idx, t in
                        HStack {
                            Text("#\(idx + 1)")
                                .font(FluidTypography.labelLarge)
                                .foregroundStyle(FluidColors.accent)
                                .frame(width: 28, alignment: .leading)
                            Text("\(t.title) — \(t.artist)")
                                .font(FluidTypography.bodySmall)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                    }
                }
            }

            Spacer(minLength: 10)
        }
        .padding(Space.xl)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [FluidColors.accent.opacity(0.35), Color(hex: 0x09090C)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
        }
    }
}

struct WeeklyScreen: View {
    @State private var db = LocalDatabase.shared

    var body: some View {
        let recap = db.computeWeeklyRecap()

        ScrollView {
            VStack(spacing: Space.lg) {
                GlassCard(elevated: true) {
                    VStack(alignment: .leading, spacing: Space.md) {
                        Text(recap.weekLabel)
                            .font(FluidTypography.labelLarge)
                            .foregroundStyle(FluidColors.accent)
                        Text("\(recap.totalMinutes) minutos")
                            .font(FluidTypography.displaySmall)
                            .foregroundStyle(FluidColors.onSurface)
                        Text("\(recap.totalPlays) canciones • Día pico: \(recap.peakDay)")
                            .font(FluidTypography.bodyMedium)
                            .foregroundStyle(FluidColors.onSurfaceVariant)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if !recap.topTracks.isEmpty {
                    VStack(alignment: .leading, spacing: Space.sm) {
                        Text("Lo más escuchado")
                            .font(FluidTypography.headlineSmall)
                            .foregroundStyle(FluidColors.onSurface)
                        ForEach(Array(recap.topTracks.enumerated()), id: \.element.id) { idx, track in
                            TrackRow(track: track) {
                                AudioEngine.shared.playQueue(recap.topTracks, startIndex: idx)
                            }
                        }
                    }
                }
            }
            .padding(Space.lg)
        }
        .background(FluidColors.voidObsidian)
        .navigationTitle("Resumen semanal")
    }
}

struct StreakScreen: View {
    @State private var db = LocalDatabase.shared

    var body: some View {
        let s = db.streak
        ScrollView {
            VStack(spacing: Space.xl) {
                GlassCard(elevated: true) {
                    VStack(spacing: Space.md) {
                        IconBadge(systemName: "flame.fill", color: FluidColors.primaryAmber, size: 80)
                        Text("\(s.currentStreak) días")
                            .font(FluidTypography.displayLarge)
                            .foregroundStyle(FluidColors.onSurface)
                        Text("Racha actual • Récord: \(s.longestStreak) días")
                            .font(FluidTypography.bodyMedium)
                            .foregroundStyle(FluidColors.onSurfaceVariant)

                        ProgressView(value: Double(min(s.todayMinutes, s.dailyGoalMinutes)), total: Double(max(s.dailyGoalMinutes, 1)))
                            .tint(FluidColors.primaryAmber)
                        Text("Hoy: \(s.todayMinutes) / \(s.dailyGoalMinutes) min para mantener la racha")
                            .font(FluidTypography.labelMedium)
                            .foregroundStyle(FluidColors.onSurfaceVariant)
                    }
                    .frame(maxWidth: .infinity)
                }

                GlassCard {
                    HStack {
                        IconBadge(systemName: "snowflake", color: FluidColors.secondaryCyan, size: 42)
                        VStack(alignment: .leading) {
                            Text("Protectores de racha")
                                .font(FluidTypography.titleSmall)
                                .foregroundStyle(FluidColors.onSurface)
                            Text("Disponibles: \(s.freezesAvailable)")
                                .font(FluidTypography.bodySmall)
                                .foregroundStyle(FluidColors.onSurfaceVariant)
                        }
                        Spacer()
                    }
                }
            }
            .padding(Space.lg)
        }
        .background(FluidColors.voidObsidian)
        .navigationTitle("Rachas")
    }
}
