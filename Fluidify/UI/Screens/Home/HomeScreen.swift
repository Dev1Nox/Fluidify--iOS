import SwiftUI

struct HomeScreen: View {
    var onOpenExplore: () -> Void
    var onOpenWrapped: () -> Void
    var onOpenWeekly: () -> Void
    var onOpenStreaks: () -> Void
    var onOpenParty: () -> Void
    var onOpenChats: () -> Void
    var onOpenAlarm: () -> Void
    var onOpenFriendProfile: (FriendProfile) -> Void
    var onSelectTrackOptions: (Track) -> Void

    @State private var db = LocalDatabase.shared
    @State private var cloud = SupabaseClient.shared
    @State private var audio = AudioEngine.shared

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 6..<12: return "Buenos días"
        case 12..<20: return "Buenas tardes"
        default: return "Buenas noches"
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: Space.xl) {
                // Header
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(greeting)
                            .font(FluidTypography.headlineLarge)
                            .foregroundStyle(FluidColors.onSurface)
                        if let session = cloud.session {
                            Text("@\(session.username)")
                                .font(FluidTypography.bodySmall)
                                .foregroundStyle(FluidColors.accent)
                        }
                    }
                    Spacer()

                    HStack(spacing: Space.sm) {
                        Button(action: onOpenStreaks) {
                            HStack(spacing: 4) {
                                Image(systemName: "flame.fill")
                                    .foregroundStyle(FluidColors.primaryAmber)
                                Text("\(db.streak.currentStreak)")
                                    .font(FluidTypography.labelMedium)
                                    .foregroundStyle(FluidColors.onSurface)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .fluidGlassCard(cornerRadius: 20)
                        }
                        .buttonStyle(.plain)

                        Button(action: onOpenChats) {
                            IconBadge(systemName: "bubble.left.and.bubble.right.fill", color: FluidColors.accent, size: 36)
                        }
                        .buttonStyle(.plain)

                        Button(action: onOpenParty) {
                            IconBadge(systemName: "radio.fill", color: FluidColors.secondaryCyan, size: 36)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Space.lg)
                .padding(.top, Space.sm)

                // Announcements from Supabase
                ForEach(cloud.announcements) { ann in
                    GlassCard(elevated: true) {
                        HStack(spacing: Space.md) {
                            IconBadge(systemName: "megaphone.fill", color: FluidColors.accent, size: 38)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(ann.title)
                                    .font(FluidTypography.titleSmall)
                                    .foregroundStyle(FluidColors.onSurface)
                                Text(ann.body)
                                    .font(FluidTypography.bodySmall)
                                    .foregroundStyle(FluidColors.onSurfaceVariant)
                            }
                        }
                    }
                    .padding(.horizontal, Space.lg)
                }

                // Quick Actions Row (Wrapped, Weekly, Alarm, Party)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.sm) {
                        GlassPill(title: "Wrapped", icon: "sparkles", action: onOpenWrapped)
                        GlassPill(title: "Resumen semanal", icon: "chart.bar.fill", action: onOpenWeekly)
                        GlassPill(title: "Alarma musical", icon: "alarm.fill", action: onOpenAlarm)
                        GlassPill(title: "Party / Jam", icon: "person.2.wave.2.fill", action: onOpenParty)
                    }
                    .padding(.horizontal, Space.lg)
                }

                // Friends Live Activity
                if !cloud.friends.isEmpty {
                    VStack(alignment: .leading, spacing: Space.sm) {
                        Text("Actividad de amigos")
                            .font(FluidTypography.headlineSmall)
                            .foregroundStyle(FluidColors.onSurface)
                            .padding(.horizontal, Space.lg)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: Space.md) {
                                ForEach(cloud.friends) { friend in
                                    Button {
                                        onOpenFriendProfile(friend)
                                    } label: {
                                        GlassCard(padding: Space.md) {
                                            VStack(alignment: .leading, spacing: 8) {
                                                HStack(spacing: 8) {
                                                    TrackArtwork(urlString: friend.currentTrackArtwork ?? friend.avatarUrl, size: 38, cornerRadius: 10)
                                                    VStack(alignment: .leading, spacing: 2) {
                                                        Text("@\(friend.username)")
                                                            .font(FluidTypography.labelMedium)
                                                            .foregroundStyle(FluidColors.onSurface)
                                                            .lineLimit(1)
                                                        Text(friend.isListening ? "Escuchando" : "Conectado")
                                                            .font(.system(size: 10, weight: .semibold))
                                                            .foregroundStyle(friend.isListening ? FluidColors.accent : FluidColors.onSurfaceMuted)
                                                    }
                                                }
                                                if let title = friend.currentTrackTitle {
                                                    Text(title)
                                                        .font(FluidTypography.labelSmall)
                                                        .foregroundStyle(FluidColors.onSurfaceVariant)
                                                        .lineLimit(1)
                                                }
                                            }
                                            .frame(width: 155, alignment: .leading)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, Space.lg)
                        }
                    }
                }

                // Real History / Favorites or Honest Empty State
                if db.history.isEmpty && db.favorites.isEmpty {
                    EmptyStateView(
                        icon: "music.quarternote.3",
                        title: "Tu inicio está listo",
                        subtitle: "Busca cualquier canción en Explorar. Aquí aparecerá tu historial real y tus favoritas.",
                        actionTitle: "Explorar música",
                        action: onOpenExplore
                    )
                    .padding(.top, Space.lg)
                } else {
                    if !db.history.isEmpty {
                        VStack(alignment: .leading, spacing: Space.sm) {
                            Text("Escuchado recientemente")
                                .font(FluidTypography.headlineSmall)
                                .foregroundStyle(FluidColors.onSurface)
                                .padding(.horizontal, Space.lg)

                            LazyVStack(spacing: 2) {
                                ForEach(Array(db.history.prefix(10).enumerated()), id: \.element.id) { idx, track in
                                    TrackRow(
                                        track: track,
                                        isCurrent: audio.state.currentTrack?.id == track.id,
                                        onTap: {
                                            audio.playQueue(Array(db.history.prefix(20)), startIndex: idx)
                                        },
                                        onMore: { onSelectTrackOptions(track) }
                                    )
                                    .padding(.horizontal, Space.lg)
                                }
                            }
                        }
                    }

                    if !db.favorites.isEmpty {
                        VStack(alignment: .leading, spacing: Space.sm) {
                            HStack {
                                Text("Tus favoritas")
                                    .font(FluidTypography.headlineSmall)
                                    .foregroundStyle(FluidColors.onSurface)
                                Spacer()
                                Button("Reproducir todo") {
                                    audio.playQueue(db.favorites, startIndex: 0)
                                }
                                .font(FluidTypography.labelMedium)
                                .foregroundStyle(FluidColors.accent)
                            }
                            .padding(.horizontal, Space.lg)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: Space.md) {
                                    ForEach(Array(db.favorites.prefix(12).enumerated()), id: \.element.id) { idx, track in
                                        Button {
                                            audio.playQueue(db.favorites, startIndex: idx)
                                        } label: {
                                            VStack(alignment: .leading, spacing: 6) {
                                                TrackArtwork(urlString: track.artworkUrl, size: 132, cornerRadius: FluidRadius.default)
                                                Text(track.title)
                                                    .font(FluidTypography.titleSmall)
                                                    .foregroundStyle(FluidColors.onSurface)
                                                    .lineLimit(1)
                                                Text(track.artist)
                                                    .font(FluidTypography.bodySmall)
                                                    .foregroundStyle(FluidColors.onSurfaceVariant)
                                                    .lineLimit(1)
                                            }
                                            .frame(width: 132)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, Space.lg)
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 150)
        }
        .background(FluidColors.voidObsidian)
        .task {
            await cloud.refreshSocialData()
        }
    }
}
