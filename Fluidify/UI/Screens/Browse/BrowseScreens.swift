import SwiftUI

struct ArtistScreen: View {
    let artistName: String
    let artistId: String?
    var onOpenAlbum: (Album) -> Void
    var onSelectTrackOptions: (Track) -> Void

    @State private var artist: Artist?
    @State private var isLoading = true
    @State private var db = LocalDatabase.shared
    @State private var audio = AudioEngine.shared

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: Space.lg) {
                // Hero Banner
                ZStack(alignment: .bottomLeading) {
                    TrackArtwork(urlString: artist?.bannerUrl ?? artist?.imageUrl, size: UIScreen.main.bounds.width, cornerRadius: 0)
                        .frame(height: 260)
                        .clipped()

                    LinearGradient(
                        colors: [.clear, FluidColors.voidObsidian.opacity(0.85), FluidColors.voidObsidian],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        Text(artist?.name ?? artistName)
                            .font(FluidTypography.displaySmall)
                            .foregroundStyle(.white)
                        if let followers = artist?.followersCount {
                            Text(followers)
                                .font(FluidTypography.bodySmall)
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    .padding(Space.lg)
                }

                // Follow & Play Row
                if let artist {
                    let isFollowed = db.isArtistFollowed(artist.id)
                    HStack(spacing: Space.md) {
                        GlassPill(
                            title: isFollowed ? "Siguiendo" : "Seguir",
                            icon: isFollowed ? "checkmark" : "plus",
                            isSelected: isFollowed
                        ) {
                            db.toggleFollowArtist(ArtistSummary(id: artist.id, name: artist.name, imageUrl: artist.imageUrl))
                        }
                        Spacer()
                        if !artist.popularTracks.isEmpty {
                            PrimaryPlayButton(size: 50) {
                                audio.playQueue(artist.popularTracks, startIndex: 0)
                            }
                        }
                    }
                    .padding(.horizontal, Space.lg)
                }

                if isLoading {
                    ProgressView("Cargando perfil de artista...")
                        .tint(FluidColors.accent)
                        .frame(maxWidth: .infinity)
                        .padding(.top, Space.xl)
                } else if let artist {
                    if !artist.popularTracks.isEmpty {
                        Text("Canciones populares")
                            .font(FluidTypography.headlineSmall)
                            .foregroundStyle(FluidColors.onSurface)
                            .padding(.horizontal, Space.lg)

                        ForEach(Array(artist.popularTracks.enumerated()), id: \.element.id) { idx, track in
                            TrackRow(
                                track: track,
                                isCurrent: audio.state.currentTrack?.id == track.id,
                                onTap: { audio.playQueue(artist.popularTracks, startIndex: idx) },
                                onMore: { onSelectTrackOptions(track) }
                            )
                            .padding(.horizontal, Space.lg)
                        }
                    }

                    if !artist.albums.isEmpty {
                        albumCarousel("Álbumes", albums: artist.albums)
                    }
                    if !artist.singles.isEmpty {
                        albumCarousel("Sencillos y EP", albums: artist.singles)
                    }
                }
            }
            .padding(.bottom, 150)
        }
        .background(FluidColors.voidObsidian)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadArtist()
        }
    }

    @ViewBuilder
    private func albumCarousel(_ title: String, albums: [Album]) -> some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            Text(title)
                .font(FluidTypography.headlineSmall)
                .foregroundStyle(FluidColors.onSurface)
                .padding(.horizontal, Space.lg)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.md) {
                    ForEach(albums) { album in
                        Button {
                            onOpenAlbum(album)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                TrackArtwork(urlString: album.artworkUrl, size: 136, cornerRadius: FluidRadius.default)
                                Text(album.title)
                                    .font(FluidTypography.titleSmall)
                                    .foregroundStyle(FluidColors.onSurface)
                                    .lineLimit(1)
                                if let yr = album.year {
                                    Text(yr)
                                        .font(FluidTypography.bodySmall)
                                        .foregroundStyle(FluidColors.onSurfaceVariant)
                                        .lineLimit(1)
                                }
                            }
                            .frame(width: 136)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Space.lg)
            }
        }
    }

    private func loadArtist() async {
        isLoading = true
        defer { isLoading = false }
        var resolvedId = artistId
        if resolvedId == nil || resolvedId?.isEmpty == true {
            if let sections = try? await YouTubeMusicExtractor.shared.search(query: artistName, filter: "artists"),
               let first = sections.flatMap(\.items).first(where: { $0.kind == "artist" }) {
                resolvedId = first.id
            }
        }
        if let id = resolvedId, !id.hasPrefix("spotify:") {
            artist = try? await YouTubeMusicExtractor.shared.getArtist(browseId: id)
        }
    }
}

struct AlbumScreen: View {
    let album: Album
    var onSelectTrackOptions: (Track) -> Void

    @State private var loadedAlbum: Album?
    @State private var tracks: [Track] = []
    @State private var isLoading = true
    @State private var db = LocalDatabase.shared
    @State private var audio = AudioEngine.shared

    var body: some View {
        let displayAlbum = loadedAlbum ?? album
        let isLiked = db.isAlbumLiked(displayAlbum.id)

        ScrollView(showsIndicators: false) {
            VStack(spacing: Space.lg) {
                TrackArtwork(urlString: displayAlbum.artworkUrl, size: 220, cornerRadius: 20)
                    .shadow(color: .black.opacity(0.45), radius: 20, y: 10)
                    .padding(.top, Space.md)

                VStack(spacing: 4) {
                    Text(displayAlbum.title)
                        .font(FluidTypography.headlineMedium)
                        .foregroundStyle(FluidColors.onSurface)
                        .multilineTextAlignment(.center)
                    Text(displayAlbum.artist)
                        .font(FluidTypography.bodyLarge)
                        .foregroundStyle(FluidColors.onSurfaceVariant)
                }
                .padding(.horizontal, Space.lg)

                HStack(spacing: Space.lg) {
                    GlassPill(
                        title: isLiked ? "Guardado" : "Guardar",
                        icon: isLiked ? "heart.fill" : "heart",
                        isSelected: isLiked
                    ) {
                        db.toggleAlbumLike(displayAlbum)
                    }

                    PrimaryPlayButton(size: 52) {
                        if !tracks.isEmpty {
                            audio.playQueue(tracks, startIndex: 0)
                        }
                    }
                }

                if isLoading {
                    ProgressView("Cargando canciones...")
                        .tint(FluidColors.accent)
                        .padding(.top, Space.lg)
                } else {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, track in
                            TrackRow(
                                track: track,
                                isCurrent: audio.state.currentTrack?.id == track.id,
                                onTap: { audio.playQueue(tracks, startIndex: idx) },
                                onMore: { onSelectTrackOptions(track) }
                            )
                            .padding(.horizontal, Space.lg)
                        }
                    }
                }
            }
            .padding(.bottom, 150)
        }
        .background(FluidColors.voidObsidian)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            isLoading = true
            if let res = try? await YouTubeMusicExtractor.shared.getAlbum(browseId: album.id) {
                loadedAlbum = res.0
                tracks = res.1
            }
            isLoading = false
        }
    }
}

struct PlaylistScreen: View {
    let playlist: Playlist
    var onSelectTrackOptions: (Track) -> Void

    @State private var loadedPlaylist: Playlist?
    @State private var tracks: [Track] = []
    @State private var isLoading = false
    @State private var db = LocalDatabase.shared
    @State private var audio = AudioEngine.shared

    var body: some View {
        let displayPl = loadedPlaylist ?? playlist
        let isLocal = displayPl.id.hasPrefix("local-")
        let isLiked = db.isPlaylistLiked(displayPl.id)

        ScrollView(showsIndicators: false) {
            VStack(spacing: Space.lg) {
                TrackArtwork(urlString: displayPl.artworkUrl, size: 210, cornerRadius: 20)
                    .padding(.top, Space.md)

                VStack(spacing: 4) {
                    Text(displayPl.title)
                        .font(FluidTypography.headlineMedium)
                        .foregroundStyle(FluidColors.onSurface)
                        .multilineTextAlignment(.center)
                    if let owner = displayPl.ownerName {
                        Text(owner)
                            .font(FluidTypography.bodyMedium)
                            .foregroundStyle(FluidColors.onSurfaceVariant)
                    }
                }
                .padding(.horizontal, Space.lg)

                HStack(spacing: Space.md) {
                    if !isLocal {
                        GlassPill(
                            title: isLiked ? "Guardada" : "Guardar",
                            icon: isLiked ? "heart.fill" : "heart",
                            isSelected: isLiked
                        ) {
                            db.togglePlaylistLike(displayPl)
                        }
                    }
                    PrimaryPlayButton(size: 52) {
                        if !tracks.isEmpty {
                            audio.playQueue(tracks, startIndex: 0)
                        }
                    }
                }

                if isLoading {
                    ProgressView("Cargando playlist...")
                        .tint(FluidColors.accent)
                        .padding(.top, Space.lg)
                } else if tracks.isEmpty {
                    EmptyStateView(
                        icon: "music.note",
                        title: "Playlist vacía",
                        subtitle: "Añade canciones desde el menú de opciones de cualquier pista."
                    )
                } else {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, track in
                            TrackRow(
                                track: track,
                                isCurrent: audio.state.currentTrack?.id == track.id,
                                onTap: { audio.playQueue(tracks, startIndex: idx) },
                                onMore: { onSelectTrackOptions(track) }
                            )
                            .padding(.horizontal, Space.lg)
                        }
                    }
                }
            }
            .padding(.bottom, 150)
        }
        .background(FluidColors.voidObsidian)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if !playlist.tracks.isEmpty {
                tracks = playlist.tracks
            } else if !playlist.id.hasPrefix("local-") {
                isLoading = true
                if let res = try? await YouTubeMusicExtractor.shared.getPlaylist(playlistId: playlist.id) {
                    loadedPlaylist = res.0
                    tracks = res.1
                }
                isLoading = false
            }
        }
    }
}
