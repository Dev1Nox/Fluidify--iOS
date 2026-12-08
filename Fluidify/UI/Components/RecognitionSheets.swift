import SwiftUI

struct SongRecognitionSheet: View {
    var onPlayQuery: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var shazam = ShazamService.shared
    @State private var pulse = false

    var body: some View {
        NavigationStack {
            VStack(spacing: Space.xl) {
                Spacer()
                ZStack {
                    if shazam.isListening {
                        Circle()
                            .stroke(FluidColors.accent.opacity(0.35), lineWidth: 2)
                            .frame(width: pulse ? 210 : 120, height: pulse ? 210 : 120)
                            .opacity(pulse ? 0 : 1)
                            .animation(.easeOut(duration: 1.4).repeatForever(autoreverses: false), value: pulse)
                    }

                    Circle()
                        .fill(FluidColors.accent.opacity(0.18))
                        .frame(width: 120, height: 120)

                    Image(systemName: "shazam.logo.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(FluidColors.accent)
                }

                if let title = shazam.recognizedTitle {
                    VStack(spacing: Space.sm) {
                        TrackArtwork(urlString: shazam.recognizedArtworkUrl, size: 96, cornerRadius: 16)
                        Text(title)
                            .font(FluidTypography.headlineSmall)
                            .foregroundStyle(FluidColors.onSurface)
                        if let artist = shazam.recognizedArtist {
                            Text(artist)
                                .font(FluidTypography.bodyMedium)
                                .foregroundStyle(FluidColors.onSurfaceVariant)
                        }
                        Button {
                            let query = "\(title) \(shazam.recognizedArtist ?? "")"
                            dismiss()
                            onPlayQuery(query)
                        } label: {
                            Text("Buscar y reproducir en Fluidify")
                                .font(FluidTypography.labelLarge)
                                .foregroundStyle(FluidColors.onAccent)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 12)
                                .background(Capsule().fill(FluidColors.accent))
                        }
                        .padding(.top, Space.sm)
                    }
                } else if let err = shazam.errorMessage {
                    Text(err)
                        .font(FluidTypography.bodyMedium)
                        .foregroundStyle(FluidColors.danger)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                } else {
                    Text(shazam.isListening ? "Escuchando música cercana..." : "Toca para empezar a escuchar")
                        .font(FluidTypography.titleMedium)
                        .foregroundStyle(FluidColors.onSurfaceVariant)
                }

                Spacer()

                Button {
                    if shazam.isListening {
                        shazam.stopRecognition()
                    } else {
                        shazam.startRecognition()
                        pulse = true
                    }
                } label: {
                    Text(shazam.isListening ? "Detener" : "Escuchar de nuevo")
                        .font(FluidTypography.labelLarge)
                        .foregroundStyle(FluidColors.onSurface)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .fluidGlassCard(cornerRadius: 24)
                }
                .padding(.horizontal, Space.xl)
                .padding(.bottom, Space.lg)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(FluidColors.voidObsidian)
            .navigationTitle("Reconocer canción")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cerrar") {
                        shazam.stopRecognition()
                        dismiss()
                    }
                }
            }
            .onAppear {
                shazam.startRecognition()
                pulse = true
            }
            .onDisappear {
                shazam.stopRecognition()
            }
        }
        .presentationDetents([.medium])
    }
}

struct VoiceSearchSheet: View {
    var onSearchText: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var voice = VoiceSearchService.shared

    var body: some View {
        NavigationStack {
            VStack(spacing: Space.xl) {
                Spacer()
                IconBadge(systemName: "mic.fill", color: voice.isRecording ? FluidColors.appleMusicPink : FluidColors.accent, size: 84)
                Text(voice.transcript.isEmpty ? "Di el nombre de una canción o artista..." : voice.transcript)
                    .font(FluidTypography.headlineSmall)
                    .foregroundStyle(FluidColors.onSurface)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Space.xl)

                if let err = voice.errorMessage {
                    Text(err)
                        .font(FluidTypography.bodySmall)
                        .foregroundStyle(FluidColors.danger)
                }

                Spacer()

                if !voice.transcript.isEmpty {
                    Button {
                        let q = voice.transcript
                        voice.stopListening()
                        dismiss()
                        onSearchText(q)
                    } label: {
                        Text("Buscar \"\(voice.transcript)\"")
                            .font(FluidTypography.labelLarge)
                            .foregroundStyle(FluidColors.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Capsule().fill(FluidColors.accent))
                    }
                    .padding(.horizontal, Space.xl)
                }
            }
            .padding(.bottom, Space.xl)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(FluidColors.voidObsidian)
            .navigationTitle("Búsqueda por voz")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cerrar") {
                        voice.stopListening()
                        dismiss()
                    }
                }
            }
            .onAppear { voice.startListening() }
            .onDisappear { voice.stopListening() }
        }
        .presentationDetents([.medium])
    }
}

struct SendToFriendSheet: View {
    let track: Track
    @Environment(\.dismiss) private var dismiss
    @State private var cloud = SupabaseClient.shared
    @State private var sentMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if cloud.session == nil {
                    Text("Inicia sesión en Cuenta para enviar canciones a tus amigos.")
                        .foregroundStyle(FluidColors.onSurfaceVariant)
                } else if cloud.chats.isEmpty {
                    Text("Todavía no tienes chats activos.")
                        .foregroundStyle(FluidColors.onSurfaceVariant)
                } else {
                    ForEach(cloud.chats) { chat in
                        Button {
                            Task {
                                try? await cloud.sendMessage(chatId: chat.id, text: "Te comparto esta canción:", sharedTrack: track)
                                sentMessage = "Enviado a @\(chat.peerUsername)"
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { dismiss() }
                            }
                        } label: {
                            HStack {
                                IconBadge(systemName: "person.fill", size: 36)
                                Text("@\(chat.peerUsername)")
                                    .foregroundStyle(FluidColors.onSurface)
                                Spacer()
                                Image(systemName: "paperplane.fill")
                                    .foregroundStyle(FluidColors.accent)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(FluidColors.voidObsidian)
            .navigationTitle("Enviar canción")
            .navigationBarTitleDisplayMode(.inline)
            .overlay(alignment: .bottom) {
                if let sentMessage {
                    Text(sentMessage)
                        .font(FluidTypography.labelMedium)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(FluidColors.accent))
                        .foregroundStyle(FluidColors.onAccent)
                        .padding(.bottom, 20)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
