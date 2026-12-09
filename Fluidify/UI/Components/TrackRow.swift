import SwiftUI

struct TrackRow: View {
    let track: Track
    var isCurrent: Bool = false
    var showFavorite: Bool = true
    var onTap: () -> Void
    var onMore: (() -> Void)? = nil

    @State private var db = LocalDatabase.shared

    var body: some View {
        let isFav = db.isFavorite(track.id)

        Button {
            CupertinoHaptics.light()
            onTap()
        } label: {
            HStack(spacing: Space.md) {
                TrackArtwork(urlString: track.artworkUrl, size: 50, cornerRadius: FluidRadius.sm)

                VStack(alignment: .leading, spacing: 3) {
                    Text(track.title)
                        .font(FluidTypography.titleSmall)
                        .foregroundStyle(isCurrent ? FluidColors.accent : FluidColors.onSurface)
                        .lineLimit(1)

                    HStack(spacing: 4) {
                        if db.localFileURL(for: track.id) != nil {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(FluidColors.accent)
                        }
                        Text(track.artist)
                            .font(FluidTypography.bodySmall)
                            .foregroundStyle(FluidColors.onSurfaceVariant)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if track.durationSeconds > 0 {
                    Text(track.formattedDuration)
                        .font(FluidTypography.labelSmall)
                        .foregroundStyle(FluidColors.onSurfaceMuted)
                }

                if showFavorite {
                    Button {
                        CupertinoHaptics.light()
                        db.toggleFavorite(track)
                    } label: {
                        Image(systemName: isFav ? "heart.fill" : "heart")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(isFav ? FluidColors.appleMusicPink : FluidColors.onSurfaceVariant)
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                }

                if let onMore {
                    Button {
                        CupertinoHaptics.light()
                        onMore()
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(FluidColors.onSurfaceVariant)
                            .frame(width: 28, height: 32)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct TrackOptionsSheet: View {
    let track: Track
    var onOpenArtist: ((String, String?) -> Void)? = nil
    var onSendToFriend: ((Track) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var db = LocalDatabase.shared
    @State private var showPlaylistPicker = false
    @State private var isDownloading = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: Space.md) {
                        TrackArtwork(urlString: track.artworkUrl, size: 54, cornerRadius: 10)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(track.title)
                                .font(FluidTypography.titleMedium)
                                .foregroundStyle(FluidColors.onSurface)
                            Text(track.artist)
                                .font(FluidTypography.bodySmall)
                                .foregroundStyle(FluidColors.onSurfaceVariant)
                        }
                    }
                    .listRowBackground(Color.clear)
                }

                Section {
                    Button {
                        AudioEngine.shared.playNext(track)
                        dismiss()
                    } label: {
                        Label("Reproducir a continuación", systemImage: "text.line.first.and.arrowtriangle.forward")
                    }

                    Button {
                        AudioEngine.shared.addToQueue(track)
                        dismiss()
                    } label: {
                        Label("Añadir a la cola", systemImage: "text.append")
                    }

                    Button {
                        db.toggleFavorite(track)
                        dismiss()
                    } label: {
                        let isFav = db.isFavorite(track.id)
                        Label(isFav ? "Quitar de favoritas" : "Añadir a favoritas", systemImage: isFav ? "heart.slash" : "heart.fill")
                    }

                    Button {
                        showPlaylistPicker = true
                    } label: {
                        Label("Añadir a una playlist", systemImage: "plus.rectangle.on.folder")
                    }

                    Button {
                        if db.localFileURL(for: track.id) != nil {
                            db.removeDownload(track.id)
                            dismiss()
                        } else {
                            isDownloading = true
                            Task {
                                await AudioEngine.shared.downloadTrack(track)
                                isDownloading = false
                                dismiss()
                            }
                        }
                    } label: {
                        let downloaded = db.localFileURL(for: track.id) != nil
                        Label(
                            isDownloading ? "Descargando..." : (downloaded ? "Eliminar descarga" : "Descargar para escuchar sin conexión"),
                            systemImage: downloaded ? "trash" : "arrow.down.circle"
                        )
                    }

                    if let onOpenArtist {
                        Button {
                            dismiss()
                            onOpenArtist(track.artist, track.artistId)
                        } label: {
                            Label("Ir al artista", systemImage: "person.crop.circle")
                        }
                    }

                    if let onSendToFriend {
                        Button {
                            dismiss()
                            onSendToFriend(track)
                        } label: {
                            Label("Enviar a un amigo", systemImage: "paperplane")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(FluidColors.voidObsidian)
            .navigationTitle("Opciones")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showPlaylistPicker) {
                AddToPlaylistSheet(track: track)
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct AddToPlaylistSheet: View {
    let track: Track
    @Environment(\.dismiss) private var dismiss
    @State private var db = LocalDatabase.shared
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Crear nueva playlist") {
                    HStack {
                        TextField("Nombre de la playlist", text: $newName)
                        Button("Crear") {
                            let trimmed = newName.trimmingCharacters(in: .whitespaces)
                            guard !trimmed.isEmpty else { return }
                            let pl = db.createPlaylist(title: trimmed)
                            db.addTrack(track, toPlaylist: pl.id)
                            dismiss()
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                Section("Tus playlists") {
                    ForEach(db.playlists) { pl in
                        Button {
                            db.addTrack(track, toPlaylist: pl.id)
                            dismiss()
                        } label: {
                            HStack {
                                TrackArtwork(urlString: pl.artworkUrl, size: 40, cornerRadius: 8)
                                VStack(alignment: .leading) {
                                    Text(pl.title).foregroundStyle(FluidColors.onSurface)
                                    Text("\(pl.tracks.count) canciones")
                                        .font(FluidTypography.bodySmall)
                                        .foregroundStyle(FluidColors.onSurfaceVariant)
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(FluidColors.voidObsidian)
            .navigationTitle("Añadir a playlist")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium])
    }
}
