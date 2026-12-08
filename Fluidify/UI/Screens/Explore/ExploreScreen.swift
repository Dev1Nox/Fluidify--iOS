import SwiftUI

struct ExploreScreen: View {
    var onOpenArtist: (String, String?) -> Void
    var onOpenAlbum: (Album) -> Void
    var onOpenPlaylist: (Playlist) -> Void
    var onSelectTrackOptions: (Track) -> Void

    @State private var query = ""
    @State private var selectedFilter: String? = nil // nil = Todo, songs, videos, albums, artists, playlists
    @State private var sections: [YtSearchSection] = []
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var showShazam = false
    @State private var showVoice = false
    @FocusState private var searchFocused: Bool

    @State private var settings = SettingsStore.shared
    @State private var audio = AudioEngine.shared

    private let filters: [(label: String, key: String?)] = [
        ("Todo", nil),
        ("Canciones", "songs"),
        ("Vídeos", "videos"),
        ("Álbumes", "albums"),
        ("Artistas", "artists"),
        ("Playlists", "playlists")
    ]

    private let genres: [(name: String, query: String, color: Color)] = [
        ("Éxitos España", "Top 50 España", Color(hex: 0x30D158)),
        ("Urbano & Reggaetón", "Reggaeton 2026 hits", Color(hex: 0xFF375F)),
        ("Pop Internacional", "Pop Hits 2026", Color(hex: 0x0A84FF)),
        ("Electrónica", "Electronic Dance Hits", Color(hex: 0x64D2FF)),
        ("Hip-Hop / Trap", "Hip Hop Trap Hits", Color(hex: 0xBF5AF2)),
        ("Rock & Indie", "Indie Rock Essentials", Color(hex: 0xFF9F0A)),
        ("Lo-Fi & Chill", "Lofi Chill Beats", Color(hex: 0x5E5CE6)),
        ("Flamenco & Fusión", "Flamenco Urbano", Color(hex: 0xFF453A))
    ]

    var body: some View {
        VStack(spacing: 0) {
            FluidifyTopBar(
                title: "Explorar",
                trailing: AnyView(
                    HStack(spacing: Space.sm) {
                        Button { showShazam = true } label: {
                            IconBadge(systemName: "shazam.logo.fill", color: FluidColors.accent, size: 36)
                        }
                        Button { showVoice = true } label: {
                            IconBadge(systemName: "mic.fill", color: FluidColors.secondaryCyan, size: 36)
                        }
                    }
                )
            )

            // iOS Search Bar
            HStack(spacing: Space.sm) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(FluidColors.onSurfaceVariant)
                    TextField("Canciones, artistas, álbumes...", text: $query)
                        .focused($searchFocused)
                        .submitLabel(.search)
                        .foregroundStyle(FluidColors.onSurface)
                        .onSubmit { performSearch() }
                    if !query.isEmpty {
                        Button {
                            query = ""
                            sections = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(FluidColors.onSurfaceMuted)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .fluidGlassCard(cornerRadius: 14)

                if searchFocused || !query.isEmpty {
                    Button("Cancelar") {
                        query = ""
                        sections = []
                        searchFocused = false
                    }
                    .font(FluidTypography.titleSmall)
                    .foregroundStyle(FluidColors.appleBlue)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: searchFocused)
            .padding(.horizontal, Space.lg)
            .padding(.vertical, Space.sm)

            // Filter Pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.sm) {
                    ForEach(filters, id: \.label) { f in
                        GlassPill(
                            title: f.label,
                            isSelected: selectedFilter == f.key
                        ) {
                            selectedFilter = f.key
                            if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                                performSearch()
                            }
                        }
                    }
                }
                .padding(.horizontal, Space.lg)
                .padding(.vertical, 4)
            }

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Space.lg) {
                    if isSearching {
                        ProgressView("Buscando en YouTube Music...")
                            .tint(FluidColors.accent)
                            .frame(maxWidth: .infinity)
                            .padding(.top, Space.xxl)
                    } else if let errorMessage {
                        EmptyStateView(
                            icon: "wifi.exclamationmark",
                            title: "Error de búsqueda",
                            subtitle: errorMessage,
                            actionTitle: "Reintentar",
                            action: performSearch
                        )
                    } else if !sections.isEmpty {
                        ForEach(sections) { section in
                            VStack(alignment: .leading, spacing: Space.sm) {
                                Text(section.title)
                                    .font(FluidTypography.headlineSmall)
                                    .foregroundStyle(FluidColors.onSurface)
                                    .padding(.horizontal, Space.lg)

                                ForEach(section.items) { item in
                                    searchItemRow(item, in: section)
                                        .padding(.horizontal, Space.lg)
                                }
                            }
                        }
                    } else {
                        // Recent Searches
                        if !settings.recentSearches.isEmpty {
                            VStack(alignment: .leading, spacing: Space.sm) {
                                HStack {
                                    Text("Búsquedas recientes")
                                        .font(FluidTypography.titleMedium)
                                        .foregroundStyle(FluidColors.onSurface)
                                    Spacer()
                                    Button("Limpiar") { settings.clearRecentSearches() }
                                        .font(FluidTypography.labelMedium)
                                        .foregroundStyle(FluidColors.accent)
                                }
                                .padding(.horizontal, Space.lg)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: Space.sm) {
                                        ForEach(settings.recentSearches, id: \.self) { recent in
                                            GlassPill(title: recent, icon: "clock") {
                                                query = recent
                                                performSearch()
                                            }
                                        }
                                    }
                                    .padding(.horizontal, Space.lg)
                                }
                            }
                        }

                        // Genres Grid
                        Text("Explorar géneros")
                            .font(FluidTypography.headlineSmall)
                            .foregroundStyle(FluidColors.onSurface)
                            .padding(.horizontal, Space.lg)

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Space.md) {
                            ForEach(genres, id: \.name) { g in
                                Button {
                                    query = g.query
                                    performSearch()
                                } label: {
                                    ZStack(alignment: .bottomLeading) {
                                        RoundedRectangle(cornerRadius: FluidRadius.default, style: .continuous)
                                            .fill(
                                                LinearGradient(
                                                    colors: [g.color.opacity(0.75), g.color.opacity(0.25)],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                )
                                            )
                                            .frame(height: 88)
                                            .liquidGlassRim(cornerRadius: FluidRadius.default)

                                        Text(g.name)
                                            .font(FluidTypography.titleSmall)
                                            .foregroundStyle(.white)
                                            .padding(Space.md)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, Space.lg)
                    }
                }
                .padding(.top, Space.sm)
                .padding(.bottom, 150)
            }
        }
        .background(FluidColors.voidObsidian)
        .sheet(isPresented: $showShazam) {
            SongRecognitionSheet { recognizedQuery in
                query = recognizedQuery
                performSearch()
            }
        }
        .sheet(isPresented: $showVoice) {
            VoiceSearchSheet { voiceQuery in
                query = voiceQuery
                performSearch()
            }
        }
    }

    @ViewBuilder
    private func searchItemRow(_ item: YtSearchItem, in section: YtSearchSection) -> some View {
        if item.isPlayable {
            let track = item.toTrack()
            TrackRow(
                track: track,
                isCurrent: audio.state.currentTrack?.id == track.id,
                onTap: {
                    let playable = section.items.filter(\.isPlayable).map { $0.toTrack() }
                    let idx = playable.firstIndex(where: { $0.id == track.id }) ?? 0
                    audio.playQueue(playable, startIndex: idx)
                },
                onMore: { onSelectTrackOptions(track) }
            )
        } else {
            Button {
                switch item.kind {
                case "artist":
                    onOpenArtist(item.title, item.id)
                case "album":
                    onOpenAlbum(Album(id: item.id, title: item.title, artist: item.subtitle, artworkUrl: item.thumbnailUrl))
                default:
                    onOpenPlaylist(Playlist(id: item.id, title: item.title, subtitle: item.subtitle, artworkUrl: item.thumbnailUrl))
                }
            } label: {
                HStack(spacing: Space.md) {
                    TrackArtwork(
                        urlString: item.thumbnailUrl,
                        size: 50,
                        cornerRadius: item.kind == "artist" ? 25 : FluidRadius.sm
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(FluidTypography.titleSmall)
                            .foregroundStyle(FluidColors.onSurface)
                            .lineLimit(1)
                        Text(item.subtitle)
                            .font(FluidTypography.bodySmall)
                            .foregroundStyle(FluidColors.onSurfaceVariant)
                            .lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(FluidColors.onSurfaceMuted)
                }
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
        }
    }

    private func performSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        searchFocused = false
        settings.addRecentSearch(trimmed)
        isSearching = true
        errorMessage = nil

        Task {
            do {
                let res = try await YouTubeMusicExtractor.shared.search(query: trimmed, filter: selectedFilter)
                await MainActor.run {
                    sections = res
                    isSearching = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isSearching = false
                }
            }
        }
    }
}
