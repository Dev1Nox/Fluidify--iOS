import SwiftUI
import AVKit

struct PlayerScreen: View {
    var onOpenArtist: (String, String?) -> Void
    var onOpenEqualizer: () -> Void
    var onSendToFriend: (Track) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var audio = AudioEngine.shared
    @State private var db = LocalDatabase.shared

    @State private var showLyrics = false
    @State private var lyrics: [LyricLine] = []
    @State private var isLoadingLyrics = false
    @State private var showTranslation = false
    @State private var showQueue = false
    @State private var showSleepTimer = false
    @State private var showSpeedSheet = false
    @State private var selectedLyricCard: LyricLine?
    @State private var isDraggingSlider = false
    @State private var dragPosition: Double = 0

    var body: some View {
        let track = audio.state.currentTrack
        let isFav = track.map { db.isFavorite($0.id) } ?? false

        ZStack {
            // Dynamic Aura Backdrop
            ZStack {
                FluidColors.voidObsidian
                if let art = track?.artworkUrl, let url = URL(string: art) {
                    AsyncImage(url: url) { phase in
                        if case .success(let img) = phase {
                            img
                                .resizable()
                                .scaledToFill()
                                .blur(radius: 75)
                                .opacity(0.45)
                        }
                    }
                    .ignoresSafeArea()
                }
                LinearGradient(
                    colors: [
                        FluidColors.accent.opacity(0.22),
                        FluidColors.voidObsidian.opacity(0.75),
                        FluidColors.voidObsidian
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            }

            VStack(spacing: 0) {
                // Top Handle & Header
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 40, height: 40)
                    }

                    Spacer()

                    if let track {
                        VStack(spacing: 2) {
                            Text("REPRODUCIENDO DESDE")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(1.1)
                                .foregroundStyle(.white.opacity(0.55))
                            Text(track.album ?? "Fluidify")
                                .font(FluidTypography.labelMedium)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    if let track, track.effectiveVideoId != nil {
                        Button {
                            audio.toggleVideoMode()
                        } label: {
                            if audio.state.isVideoLoading {
                                ProgressView().tint(.white).frame(width: 40, height: 40)
                            } else {
                                Image(systemName: audio.state.isVideoMode ? "music.note" : "video.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(audio.state.isVideoMode ? FluidColors.accent : .white.opacity(0.85))
                                    .frame(width: 40, height: 40)
                            }
                        }
                    } else {
                        Color.clear.frame(width: 40, height: 40)
                    }
                }
                .padding(.horizontal, Space.lg)
                .padding(.top, Space.sm)

                if showLyrics, let track {
                    // Lyrics View
                    VStack(spacing: Space.sm) {
                        HStack {
                            Text("Letras")
                                .font(FluidTypography.titleMedium)
                                .foregroundStyle(.white)
                            Spacer()
                            GlassPill(
                                title: showTranslation ? "Original" : "Traducir",
                                icon: "translate",
                                isSelected: showTranslation
                            ) {
                                showTranslation.toggle()
                                if showTranslation && lyrics.first?.translatedText == nil {
                                    Task {
                                        lyrics = await LyricsService.shared.translate(lines: lyrics)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, Space.lg)

                        if isLoadingLyrics {
                            Spacer()
                            ProgressView("Buscando letra...").tint(FluidColors.accent)
                            Spacer()
                        } else if lyrics.isEmpty {
                            Spacer()
                            EmptyStateView(
                                icon: "quote.bubble",
                                title: "Sin letra disponible",
                                subtitle: "No se encontró letra sincronizada para esta canción."
                            )
                            Spacer()
                        } else {
                            SyncedLyricsView(
                                lines: lyrics,
                                currentMillis: Int64(audio.state.positionSeconds * 1000),
                                showTranslation: showTranslation,
                                onSeek: { audio.seek(to: $0) },
                                onSelectLineForCard: { line in selectedLyricCard = line }
                            )
                        }
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    Spacer()

                    // Floating Artwork / Video / Animated Cover
                    Group {
                        if audio.state.isVideoMode, let vUrl = audio.state.videoStreamURL {
                            VideoPlayer(player: AVPlayer(url: vUrl))
                                .aspectRatio(16/9, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        } else if let track, let animUrl = AnimatedArtworkService.shared.animatedURL(for: track) {
                            LoopingVideoPlayerView(url: animUrl)
                                .aspectRatio(1, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        } else {
                            TrackArtwork(urlString: track?.artworkUrl, size: 310, cornerRadius: 24)
                        }
                    }
                    .scaleEffect(audio.state.isPlaying ? 1.0 : 0.86)
                    .shadow(color: .black.opacity(audio.state.isPlaying ? 0.55 : 0.25), radius: audio.state.isPlaying ? 28 : 12, y: 14)
                    .animation(.spring(response: 0.42, dampingFraction: 0.78), value: audio.state.isPlaying)
                    .padding(.horizontal, Space.xl)

                    Spacer()
                }

                // Track Title, Artist, Favorite
                if let track {
                    HStack(alignment: .center, spacing: Space.md) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(track.title)
                                .font(FluidTypography.headlineSmall)
                                .foregroundStyle(.white)
                                .lineLimit(1)

                            Button {
                                dismiss()
                                onOpenArtist(track.artist, track.artistId)
                            } label: {
                                Text(track.artist)
                                    .font(FluidTypography.bodyLarge)
                                    .foregroundStyle(.white.opacity(0.65))
                                    .lineLimit(1)
                            }
                            .buttonStyle(.plain)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Button {
                            CupertinoHaptics.medium()
                            db.toggleFavorite(track)
                        } label: {
                            Image(systemName: isFav ? "heart.fill" : "heart")
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(isFav ? FluidColors.appleMusicPink : .white.opacity(0.75))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, Space.xl)
                    .padding(.bottom, Space.md)
                }

                // Scrubber
                let duration = max(audio.state.durationSeconds, 1)
                let currentPos = isDraggingSlider ? dragPosition : audio.state.positionSeconds
                VStack(spacing: 6) {
                    Slider(
                        value: Binding(
                            get: { min(currentPos, duration) },
                            set: { newVal in
                                isDraggingSlider = true
                                dragPosition = newVal
                            }
                        ),
                        in: 0...duration,
                        onEditingChanged: { editing in
                            if !editing {
                                audio.seek(to: dragPosition)
                                isDraggingSlider = false
                            }
                        }
                    )
                    .tint(FluidColors.accent)

                    HStack {
                        Text(formatTime(currentPos))
                            .font(FluidTypography.labelSmall)
                            .foregroundStyle(.white.opacity(0.5))
                        Spacer()
                        if let rem = audio.sleepTimerRemainingSeconds {
                            Text("Temporizador \(formatTime(Double(rem)))")
                                .font(FluidTypography.labelSmall)
                                .foregroundStyle(FluidColors.accent)
                            Spacer()
                        }
                        Text(formatTime(duration))
                            .font(FluidTypography.labelSmall)
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                .padding(.horizontal, Space.xl)
                .padding(.bottom, Space.md)

                // Transport Controls
                HStack(spacing: 0) {
                    Button {
                        CupertinoHaptics.selection()
                        audio.toggleShuffle()
                    } label: {
                        Image(systemName: "shuffle")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(audio.state.shuffleEnabled ? FluidColors.accent : .white.opacity(0.65))
                            .padding(10)
                            .background {
                                if audio.state.shuffleEnabled {
                                    Capsule().fill(FluidColors.accent.opacity(0.18))
                                }
                            }
                    }
                    .frame(maxWidth: .infinity)

                    Button {
                        CupertinoHaptics.light()
                        audio.previous()
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity)

                    PrimaryPlayButton(isPlaying: audio.state.isPlaying, size: 68) {
                        audio.togglePlayPause()
                    }
                    .frame(maxWidth: .infinity)

                    Button {
                        CupertinoHaptics.light()
                        audio.next()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity)

                    Button {
                        CupertinoHaptics.selection()
                        audio.cycleRepeat()
                    } label: {
                        Image(systemName: audio.state.repeatMode == .one ? "repeat.1" : "repeat")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(audio.state.repeatMode != .off ? FluidColors.accent : .white.opacity(0.65))
                            .padding(10)
                            .background {
                                if audio.state.repeatMode != .off {
                                    Capsule().fill(FluidColors.accent.opacity(0.18))
                                }
                            }
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, Space.lg)
                .padding(.bottom, Space.lg)

                // Bottom Utility Bar
                HStack(spacing: 0) {
                    Button {
                        CupertinoHaptics.selection()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            showLyrics.toggle()
                        }
                        if showLyrics, let track {
                            loadLyrics(for: track)
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "quote.bubble.fill")
                            Text("Letra").font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(showLyrics ? FluidColors.accent : .white.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity)

                    Button {
                        showQueue = true
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "list.bullet")
                            Text("Cola").font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(.white.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity)

                    Button {
                        dismiss()
                        onOpenEqualizer()
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "slider.vertical.3")
                            Text("EQ").font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(.white.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity)

                    Button {
                        showSpeedSheet = true
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "gauge.with.dots.needle.67percent")
                            Text(String(format: "%.2gx", audio.state.playbackSpeed)).font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(audio.state.playbackSpeed != 1.0 ? FluidColors.accent : .white.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity)

                    Button {
                        showSleepTimer = true
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "moon.zzz.fill")
                            Text("Timer").font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(audio.sleepTimerRemainingSeconds != nil ? FluidColors.accent : .white.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity)

                    if let track {
                        Button {
                            dismiss()
                            onSendToFriend(track)
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: "paperplane.fill")
                                Text("Enviar").font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundStyle(.white.opacity(0.7))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, Space.md)
                .padding(.bottom, Space.lg)
            }
        }
        .onChange(of: audio.state.currentTrack?.id) { _, _ in
            if showLyrics, let track = audio.state.currentTrack {
                loadLyrics(for: track)
            }
        }
        .sheet(isPresented: $showQueue) {
            QueueSheetView()
        }
        .sheet(item: $selectedLyricCard) { line in
            if let track {
                LyricCardSheet(track: track, line: line)
            }
        }
        .confirmationDialog("Temporizador de apagado", isPresented: $showSleepTimer) {
            Button("15 minutos") { audio.startSleepTimer(minutes: 15) }
            Button("30 minutos") { audio.startSleepTimer(minutes: 30) }
            Button("45 minutos") { audio.startSleepTimer(minutes: 45) }
            Button("60 minutos") { audio.startSleepTimer(minutes: 60) }
            if audio.sleepTimerRemainingSeconds != nil {
                Button("Desactivar temporizador", role: .destructive) { audio.startSleepTimer(minutes: 0) }
            }
            Button("Cancelar", role: .cancel) {}
        }
        .confirmationDialog("Velocidad de reproducción", isPresented: $showSpeedSheet) {
            ForEach([Float(0.75), 0.9, 1.0, 1.1, 1.25, 1.5], id: \.self) { spd in
                Button(String(format: "%.2gx", spd)) { audio.setPlaybackSpeed(spd) }
            }
            Button("Cancelar", role: .cancel) {}
        }
    }

    private func loadLyrics(for track: Track) {
        isLoadingLyrics = true
        lyrics = []
        Task {
            let fetched = await LyricsService.shared.fetchLyrics(for: track)
            await MainActor.run {
                lyrics = fetched
                isLoadingLyrics = false
            }
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct QueueSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var audio = AudioEngine.shared

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(audio.state.queue.enumerated()), id: \.offset) { idx, track in
                    TrackRow(
                        track: track,
                        isCurrent: idx == audio.state.currentIndex,
                        showFavorite: false
                    ) {
                        audio.playQueue(audio.state.queue, startIndex: idx)
                    }
                    .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .background(FluidColors.voidObsidian)
            .navigationTitle("Cola de reproducción (\(audio.state.queue.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
