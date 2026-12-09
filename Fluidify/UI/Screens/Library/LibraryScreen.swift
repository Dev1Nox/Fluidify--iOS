import SwiftUI

struct LibraryScreen: View {
    var onOpenPlaylist: (Playlist) -> Void
    var onOpenAlbum: (Album) -> Void
    var onOpenArtist: (String, String?) -> Void
    var onOpenSharedPlaylists: () -> Void
    var onSelectTrackOptions: (Track) -> Void

    @State private var db = LocalDatabase.shared
    @State private var audio = AudioEngine.shared
    @State private var filter: LibraryFilter = .musica
    @State private var showCreatePlaylist = false
    @State private var newPlaylistName = ""

    var body: some View {
        VStack(spacing: 0) {
            FluidifyTopBar(
                title: "Biblioteca",
                trailing: AnyView(
                    HStack(spacing: Space.sm) {
                        Button(action: onOpenSharedPlaylists) {
                            IconBadge(systemName: "person.2.fill", color: FluidColors.secondaryCyan, size: 36)
                        }
                        Button { showCreatePlaylist = true } label: {
                            IconBadge(systemName: "plus", color: FluidColors.accent, size: 36)
                        }
                    }
                )
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.sm) {
                    ForEach(LibraryFilter.allCases) { f in
                        GlassPill(title: f.rawValue, isSelected: filter == f) {
                            filter = f
                        }
                    }
                }
                .padding(.horizontal, Space.lg)
                .padding(.vertical, Space.xs)
            }

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Space.lg) {
                    // Liked Songs Hero Card
                    Button {
                        if !db.favorites.isEmpty {
                            audio.playQueue(db.favorites, startIndex: 0)
                        }
                    } label: {
                        GlassCard(elevated: true) {
                            HStack(spacing: Space.md) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(
                                            LinearGradient(
                                                colors: [FluidColors.appleMusicPink, FluidColors.tertiaryViolet],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                        .frame(width: 56, height: 56)
                                    Image(systemName: "heart.fill")
                                        .font(.system(size: 24))
                                        .foregroundStyle(.white)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Tus canciones favoritas")
                                        .font(FluidTypography.titleMedium)
                                        .foregroundStyle(FluidColors.onSurface)
                                    Text("\(db.favorites.count) canciones")
                                        .font(FluidTypography.bodySmall)
                                        .foregroundStyle(FluidColors.onSurfaceVariant)
                                }
                                Spacer()
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 32))
                                    .foregroundStyle(FluidColors.accent)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, Space.lg)

                    switch filter {
                    case .musica:
                        if !db.followedArtists.isEmpty {
                            Text("Artistas que sigues")
                                .font(FluidTypography.headlineSmall)
                                .foregroundStyle(FluidColors.onSurface)
                                .padding(.horizontal, Space.lg)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: Space.md) {
                                    ForEach(db.followedArtists) { artist in
                                        Button {
                                            onOpenArtist(artist.name, artist.id)
                                        } label: {
                                            VStack(spacing: 6) {
                                                TrackArtwork(urlString: artist.imageUrl, size: 74, cornerRadius: 37)
                                                Text(artist.name)
                                                    .font(FluidTypography.labelMedium)
                                                    .foregroundStyle(FluidColors.onSurface)
                                                    .lineLimit(1)
                                            }
                                            .frame(width: 80)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, Space.lg)
                            }
                        }

                        if db.history.isEmpty && db.favorites.isEmpty {
                            EmptyStateView(
                                icon: "music.note.list",
                                title: "Biblioteca vacía",
                                subtitle: "Dale me gusta a canciones o escucha música para llenar tu biblioteca."
                            )
                        } else {
                            Text("Historial reciente")
                                .font(FluidTypography.headlineSmall)
                                .foregroundStyle(FluidColors.onSurface)
                                .padding(.horizontal, Space.lg)

                            ForEach(Array(db.history.enumerated()), id: \.element.id) { idx, track in
                                TrackRow(
                                    track: track,
                                    isCurrent: audio.state.currentTrack?.id == track.id,
                                    onTap: { audio.playQueue(db.history, startIndex: idx) },
                                    onMore: { onSelectTrackOptions(track) }
                                )
                                .padding(.horizontal, Space.lg)
                            }
                        }

                    case .playlists:
                        if db.playlists.isEmpty && db.likedPlaylists.isEmpty {
                            EmptyStateView(
                                icon: "folder.badge.plus",
                                title: "Sin playlists",
                                subtitle: "Crea una playlist con el botón + arriba a la derecha.",
                                actionTitle: "Crear playlist",
                                action: { showCreatePlaylist = true }
                            )
                        } else {
                            ForEach(db.playlists + db.likedPlaylists) { pl in
                                Button {
                                    onOpenPlaylist(pl)
                                } label: {
                                    HStack(spacing: Space.md) {
                                        TrackArtwork(urlString: pl.artworkUrl, size: 54, cornerRadius: 10)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(pl.title)
                                                .font(FluidTypography.titleSmall)
                                                .foregroundStyle(FluidColors.onSurface)
                                            Text("\(pl.tracks.count) canciones")
                                                .font(FluidTypography.bodySmall)
                                                .foregroundStyle(FluidColors.onSurfaceVariant)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .foregroundStyle(FluidColors.onSurfaceMuted)
                                    }
                                    .padding(.horizontal, Space.lg)
                                    .padding(.vertical, 4)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                    case .albumes:
                        if db.likedAlbums.isEmpty {
                            EmptyStateView(
                                icon: "square.stack",
                                title: "Sin álbumes guardados",
                                subtitle: "Guarda tus álbumes favoritos desde Explorar."
                            )
                        } else {
                            ForEach(db.likedAlbums) { album in
                                Button {
                                    onOpenAlbum(album)
                                } label: {
                                    HStack(spacing: Space.md) {
                                        TrackArtwork(urlString: album.artworkUrl, size: 54, cornerRadius: 10)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(album.title)
                                                .font(FluidTypography.titleSmall)
                                                .foregroundStyle(FluidColors.onSurface)
                                            Text(album.artist)
                                                .font(FluidTypography.bodySmall)
                                                .foregroundStyle(FluidColors.onSurfaceVariant)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .foregroundStyle(FluidColors.onSurfaceMuted)
                                    }
                                    .padding(.horizontal, Space.lg)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                    case .descargas:
                        if db.downloads.isEmpty {
                            EmptyStateView(
                                icon: "arrow.down.circle",
                                title: "Sin descargas",
                                subtitle: "Descarga canciones desde el menú de opciones para escucharlas sin conexión."
                            )
                        } else {
                            ForEach(Array(db.downloads.enumerated()), id: \.element.id) { idx, track in
                                TrackRow(
                                    track: track,
                                    isCurrent: audio.state.currentTrack?.id == track.id,
                                    onTap: { audio.playQueue(db.downloads, startIndex: idx) },
                                    onMore: { onSelectTrackOptions(track) }
                                )
                                .padding(.horizontal, Space.lg)
                            }
                        }

                    case .mix:
                        if db.favorites.isEmpty && db.history.isEmpty {
                            EmptyStateView(
                                icon: "sparkles",
                                title: "Mixes en camino",
                                subtitle: "Escucha algunas canciones para generar tus Mixes automáticos."
                            )
                        } else {
                            let mixTracks = Array((db.favorites + db.history).prefix(15))
                            GlassCard {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Daily Mix Fluidify")
                                            .font(FluidTypography.titleMedium)
                                            .foregroundStyle(FluidColors.onSurface)
                                        Text("\(mixTracks.count) canciones basadas en tus gustos")
                                            .font(FluidTypography.bodySmall)
                                            .foregroundStyle(FluidColors.onSurfaceVariant)
                                    }
                                    Spacer()
                                    PrimaryPlayButton(size: 46) {
                                        audio.playQueue(mixTracks, startIndex: 0)
                                    }
                                }
                            }
                            .padding(.horizontal, Space.lg)
                        }
                    }
                }
                .padding(.top, Space.sm)
                .padding(.bottom, 150)
            }
        }
        .background(FluidColors.voidObsidian)
        .alert("Nueva playlist", isPresented: $showCreatePlaylist) {
            TextField("Nombre", text: $newPlaylistName)
            Button("Cancelar", role: .cancel) { newPlaylistName = "" }
            Button("Crear") {
                let name = newPlaylistName.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty {
                    db.createPlaylist(title: name)
                }
                newPlaylistName = ""
            }
        }
    }
}
