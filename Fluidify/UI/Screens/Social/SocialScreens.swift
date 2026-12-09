import SwiftUI

struct AccountScreen: View {
    var onOpenFriends: () -> Void
    @State private var cloud = SupabaseClient.shared
    @State private var username = ""
    @State private var password = ""
    @State private var isRegister = false
    @State private var isLoading = false
    @State private var errorMsg: String?

    var body: some View {
        ScrollView {
            VStack(spacing: Space.xl) {
                if let session = cloud.session {
                    GlassCard(elevated: true) {
                        VStack(spacing: Space.md) {
                            IconBadge(systemName: "person.crop.circle.fill", color: FluidColors.accent, size: 72)
                            Text("@\(session.username)")
                                .font(FluidTypography.headlineMedium)
                                .foregroundStyle(FluidColors.onSurface)
                            Text("Cuenta sincronizada con Fluidify Cloud")
                                .font(FluidTypography.bodySmall)
                                .foregroundStyle(FluidColors.onSurfaceVariant)

                            QRCodeView(text: "fluidify://friend/\(session.username)", size: 160)
                        }
                        .frame(maxWidth: .infinity)
                    }

                    Button(action: onOpenFriends) {
                        GlassCard {
                            HStack {
                                IconBadge(systemName: "person.2.fill", color: FluidColors.secondaryCyan, size: 40)
                                Text("Amigos y solicitudes")
                                    .font(FluidTypography.titleSmall)
                                    .foregroundStyle(FluidColors.onSurface)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(FluidColors.onSurfaceMuted)
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    Button(role: .destructive) {
                        cloud.signOut()
                    } label: {
                        Text("Cerrar sesión")
                            .font(FluidTypography.labelLarge)
                            .foregroundStyle(FluidColors.danger)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .fluidGlassCard(cornerRadius: 20)
                    }
                } else {
                    GlassCard(elevated: true) {
                        VStack(spacing: Space.md) {
                            Text(isRegister ? "Crear cuenta" : "Iniciar sesión")
                                .font(FluidTypography.headlineSmall)
                                .foregroundStyle(FluidColors.onSurface)

                            TextField("Nombre de usuario", text: $username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 12).fill(FluidColors.glassFillLow))

                            SecureField("Contraseña", text: $password)
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 12).fill(FluidColors.glassFillLow))

                            if let errorMsg {
                                Text(errorMsg)
                                    .font(FluidTypography.bodySmall)
                                    .foregroundStyle(FluidColors.danger)
                            }

                            Button {
                                submitAuth()
                            } label: {
                                if isLoading {
                                    ProgressView().tint(FluidColors.onAccent)
                                } else {
                                    Text(isRegister ? "Registrarse" : "Entrar")
                                        .font(FluidTypography.titleSmall)
                                        .foregroundStyle(FluidColors.onAccent)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Capsule().fill(FluidColors.accent))
                            .disabled(isLoading)

                            Button(isRegister ? "¿Ya tienes cuenta? Inicia sesión" : "¿Nuevo aquí? Crear cuenta") {
                                isRegister.toggle()
                                errorMsg = nil
                            }
                            .font(FluidTypography.labelMedium)
                            .foregroundStyle(FluidColors.accent)
                        }
                    }
                }
            }
            .padding(Space.lg)
        }
        .background(FluidColors.voidObsidian)
        .navigationTitle("Cuenta")
    }

    private func submitAuth() {
        isLoading = true
        errorMsg = nil
        Task {
            do {
                if isRegister {
                    _ = try await cloud.signUp(username: username, password: password)
                } else {
                    _ = try await cloud.signIn(username: username, password: password)
                }
                await cloud.refreshSocialData()
            } catch {
                errorMsg = error.localizedDescription
            }
            isLoading = false
        }
    }
}

struct FriendsScreen: View {
    var onOpenFriendProfile: (FriendProfile) -> Void
    @State private var cloud = SupabaseClient.shared
    @State private var addUsername = ""
    @State private var statusMsg: String?

    var body: some View {
        List {
            Section("Añadir amigo") {
                HStack {
                    TextField("Usuario (ej. juan_99)", text: $addUsername)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Enviar") {
                        Task {
                            do {
                                try await cloud.sendFriendRequest(username: addUsername)
                                statusMsg = "Solicitud enviada a @\(addUsername)"
                                addUsername = ""
                            } catch {
                                statusMsg = error.localizedDescription
                            }
                        }
                    }
                    .disabled(addUsername.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if let statusMsg {
                    Text(statusMsg).font(FluidTypography.bodySmall).foregroundStyle(FluidColors.accent)
                }
            }

            Section("Amigos (\(cloud.friends.count))") {
                if cloud.friends.isEmpty {
                    Text("Aún no tienes amigos añadidos.")
                        .foregroundStyle(FluidColors.onSurfaceVariant)
                } else {
                    ForEach(cloud.friends) { friend in
                        Button {
                            onOpenFriendProfile(friend)
                        } label: {
                            HStack(spacing: Space.md) {
                                IconBadge(systemName: "person.fill", color: FluidColors.accent, size: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("@\(friend.username)")
                                        .font(FluidTypography.titleSmall)
                                        .foregroundStyle(FluidColors.onSurface)
                                    if let title = friend.currentTrackTitle {
                                        Text("Escuchando: \(title)")
                                            .font(FluidTypography.bodySmall)
                                            .foregroundStyle(FluidColors.accent)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(FluidColors.onSurfaceMuted)
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(FluidColors.voidObsidian)
        .navigationTitle("Amigos")
        .task { await cloud.refreshSocialData() }
    }
}

struct FriendProfileScreen: View {
    let friend: FriendProfile
    @State private var callManager = CallManager.shared

    var body: some View {
        ScrollView {
            VStack(spacing: Space.xl) {
                IconBadge(systemName: "person.crop.circle.fill", color: FluidColors.accent, size: 88)
                Text("@\(friend.username)")
                    .font(FluidTypography.headlineMedium)
                    .foregroundStyle(FluidColors.onSurface)

                HStack(spacing: Space.md) {
                    GlassPill(title: "Llamar", icon: "phone.fill", isSelected: true) {
                        callManager.startCall(to: friend, isVideo: false)
                    }
                    GlassPill(title: "Videollamada", icon: "video.fill") {
                        callManager.startCall(to: friend, isVideo: true)
                    }
                }

                if let title = friend.currentTrackTitle {
                    GlassCard {
                        HStack(spacing: Space.md) {
                            TrackArtwork(urlString: friend.currentTrackArtwork, size: 54, cornerRadius: 10)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Escuchando ahora")
                                    .font(FluidTypography.labelSmall)
                                    .foregroundStyle(FluidColors.accent)
                                Text(title)
                                    .font(FluidTypography.titleSmall)
                                    .foregroundStyle(FluidColors.onSurface)
                                if let artist = friend.currentTrackArtist {
                                    Text(artist)
                                        .font(FluidTypography.bodySmall)
                                        .foregroundStyle(FluidColors.onSurfaceVariant)
                                }
                            }
                            Spacer()
                        }
                    }
                    .padding(.horizontal, Space.lg)
                }
            }
            .padding(.top, Space.xl)
        }
        .background(FluidColors.voidObsidian)
        .navigationTitle("@\(friend.username)")
    }
}

struct ChatsScreen: View {
    var onOpenChat: (ChatThread) -> Void
    @State private var cloud = SupabaseClient.shared

    var body: some View {
        List {
            if cloud.session == nil {
                EmptyStateView(
                    icon: "bubble.left.and.bubble.right",
                    title: "Inicia sesión",
                    subtitle: "Necesitas una cuenta de Fluidify para chatear con tus amigos."
                )
                .listRowBackground(Color.clear)
            } else if cloud.chats.isEmpty {
                EmptyStateView(
                    icon: "bubble.left",
                    title: "Sin chats todavía",
                    subtitle: "Comparte una canción o añade amigos para empezar a hablar."
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach(cloud.chats) { chat in
                    Button {
                        onOpenChat(chat)
                    } label: {
                        HStack(spacing: Space.md) {
                            IconBadge(systemName: "person.fill", color: FluidColors.accent, size: 42)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("@\(chat.peerUsername)")
                                    .font(FluidTypography.titleSmall)
                                    .foregroundStyle(FluidColors.onSurface)
                                if let last = chat.lastMessage {
                                    Text(last)
                                        .font(FluidTypography.bodySmall)
                                        .foregroundStyle(FluidColors.onSurfaceVariant)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(FluidColors.onSurfaceMuted)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(FluidColors.voidObsidian)
        .navigationTitle("Chats")
        .task { await cloud.refreshSocialData() }
    }
}

struct ChatScreen: View {
    let chat: ChatThread
    @State private var cloud = SupabaseClient.shared
    @State private var messages: [ChatMessage] = []
    @State private var draft = ""

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: Space.sm) {
                    ForEach(messages) { msg in
                        let isMine = msg.senderId == cloud.session?.userId
                        HStack {
                            if isMine { Spacer() }
                            VStack(alignment: .leading, spacing: 6) {
                                if let track = msg.sharedTrack {
                                    Button {
                                        AudioEngine.shared.playTrack(track)
                                    } label: {
                                        HStack(spacing: 8) {
                                            TrackArtwork(urlString: track.artworkUrl, size: 40, cornerRadius: 8)
                                            VStack(alignment: .leading) {
                                                Text(track.title).font(FluidTypography.labelMedium).foregroundStyle(.white)
                                                Text(track.artist).font(FluidTypography.labelSmall).foregroundStyle(.white.opacity(0.7))
                                            }
                                            Image(systemName: "play.circle.fill").foregroundStyle(FluidColors.accent)
                                        }
                                        .padding(8)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.25)))
                                    }
                                    .buttonStyle(.plain)
                                }
                                if let text = msg.text, !text.isEmpty {
                                    Text(text)
                                        .font(FluidTypography.bodyMedium)
                                        .foregroundStyle(isMine ? FluidColors.onAccent : FluidColors.onSurface)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(isMine ? FluidColors.accent : FluidColors.surfaceContainerHigh)
                            )
                            if !isMine { Spacer() }
                        }
                    }
                }
                .padding(Space.md)
            }

            HStack(spacing: Space.sm) {
                TextField("Mensaje...", text: $draft)
                    .padding(10)
                    .fluidGlassCard(cornerRadius: 20)
                Button {
                    let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { return }
                    draft = ""
                    Task {
                        try? await cloud.sendMessage(chatId: chat.id, text: text)
                        messages = await cloud.fetchMessages(chatId: chat.id)
                    }
                } label: {
                    IconBadge(systemName: "paperplane.fill", color: FluidColors.accent, size: 38)
                }
            }
            .padding(Space.md)
        }
        .background(FluidColors.voidObsidian)
        .navigationTitle("@\(chat.peerUsername)")
        .task {
            messages = await cloud.fetchMessages(chatId: chat.id)
        }
    }
}

struct SharedPlaylistsScreen: View {
    @State private var cloud = SupabaseClient.shared

    var body: some View {
        List {
            if cloud.sharedPlaylists.isEmpty {
                EmptyStateView(
                    icon: "person.2.fill",
                    title: "Sin playlists compartidas",
                    subtitle: "Crea o únete a playlists colaborativas con tus amigos."
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach(cloud.sharedPlaylists) { pl in
                    VStack(alignment: .leading) {
                        Text(pl.title).font(FluidTypography.titleSmall)
                        Text("Por @\(pl.ownerUsername) • \(pl.tracks.count) canciones")
                            .font(FluidTypography.bodySmall)
                            .foregroundStyle(FluidColors.onSurfaceVariant)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(FluidColors.voidObsidian)
        .navigationTitle("Playlists compartidas")
    }
}

struct PartyScreen: View {
    @State private var party = PartyManager.shared

    var body: some View {
        ScrollView {
            VStack(spacing: Space.xl) {
                GlassCard(elevated: true) {
                    VStack(spacing: Space.md) {
                        IconBadge(systemName: "person.2.wave.2.fill", color: FluidColors.secondaryCyan, size: 64)
                        Text("Modo Party / Jam")
                            .font(FluidTypography.headlineSmall)
                            .foregroundStyle(FluidColors.onSurface)
                        Text("Escucha música sincronizada en tiempo real con amigos cercanos vía red local / Bluetooth.")
                            .font(FluidTypography.bodySmall)
                            .foregroundStyle(FluidColors.onSurfaceVariant)
                            .multilineTextAlignment(.center)

                        if party.isHosting {
                            Text("SALA ACTIVA • CÓDIGO \(party.roomCode)")
                                .font(FluidTypography.labelLarge)
                                .foregroundStyle(FluidColors.accent)
                            Text("Conectados: \(party.connectedPeers.count)")
                                .font(FluidTypography.bodySmall)
                                .foregroundStyle(FluidColors.onSurfaceVariant)
                            Button("Detener fiesta") { party.stopAll() }
                                .foregroundStyle(FluidColors.danger)
                        } else if party.isJoined {
                            Text("Conectado al Jam")
                                .font(FluidTypography.labelLarge)
                                .foregroundStyle(FluidColors.accent)
                            Button("Salir del Jam") { party.stopAll() }
                                .foregroundStyle(FluidColors.danger)
                        } else {
                            HStack(spacing: Space.md) {
                                GlassPill(title: "Crear fiesta", icon: "antenna.radiowaves.left.and.right", isSelected: true) {
                                    party.startHosting()
                                }
                                GlassPill(title: "Buscar cercana", icon: "magnifyingglass") {
                                    party.startBrowsing()
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                if !party.discoveredHosts.isEmpty {
                    VStack(alignment: .leading, spacing: Space.sm) {
                        Text("Fiestas cercanas")
                            .font(FluidTypography.titleMedium)
                            .foregroundStyle(FluidColors.onSurface)
                        ForEach(party.discoveredHosts, id: \.displayName) { peer in
                            Button {
                                party.joinHost(peer)
                            } label: {
                                GlassCard {
                                    HStack {
                                        Text(peer.displayName)
                                            .font(FluidTypography.titleSmall)
                                            .foregroundStyle(FluidColors.onSurface)
                                        Spacer()
                                        Text("Unirme")
                                            .font(FluidTypography.labelMedium)
                                            .foregroundStyle(FluidColors.accent)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(Space.lg)
        }
        .background(FluidColors.voidObsidian)
        .navigationTitle("Party / Jam")
    }
}

struct CallOverlayView: View {
    @State private var call = CallManager.shared

    var body: some View {
        switch call.state {
        case .idle:
            EmptyView()
        case .outgoing(let info), .connecting(let info), .active(let info):
            ZStack {
                FluidColors.voidObsidian.ignoresSafeArea()
                VStack(spacing: Space.xl) {
                    Spacer()
                    IconBadge(systemName: info.isVideo ? "video.fill" : "phone.fill", color: FluidColors.accent, size: 88)
                    Text("@\(info.calleeUsername)")
                        .font(FluidTypography.displaySmall)
                        .foregroundStyle(.white)
                    Text(statusText)
                        .font(FluidTypography.bodyLarge)
                        .foregroundStyle(.white.opacity(0.7))

                    Spacer()

                    HStack(spacing: Space.xl) {
                        Button { call.toggleMute() } label: {
                            IconBadge(systemName: call.isMuted ? "mic.slash.fill" : "mic.fill", color: call.isMuted ? FluidColors.danger : .white, size: 54)
                        }
                        Button { call.toggleSpeaker() } label: {
                            IconBadge(systemName: call.isSpeakerOn ? "speaker.wave.3.fill" : "speaker.fill", color: call.isSpeakerOn ? FluidColors.accent : .white, size: 54)
                        }
                        Button { call.toggleCamera() } label: {
                            IconBadge(systemName: call.isCameraOn ? "video.fill" : "video.slash.fill", color: call.isCameraOn ? FluidColors.accent : .white, size: 54)
                        }
                        Button { call.hangUp() } label: {
                            ZStack {
                                Circle().fill(FluidColors.danger).frame(width: 60, height: 60)
                                Image(systemName: "phone.down.fill").foregroundStyle(.white).font(.title3)
                            }
                        }
                    }
                    .padding(.bottom, Space.xxl)
                }
            }
        case .incoming(let info):
            ZStack {
                FluidColors.voidObsidian.ignoresSafeArea()
                VStack(spacing: Space.xl) {
                    Spacer()
                    IconBadge(systemName: "phone.arrow.down.left.fill", color: FluidColors.accent, size: 88)
                    Text("@\(info.callerUsername) te llama")
                        .font(FluidTypography.headlineMedium)
                        .foregroundStyle(.white)
                    Spacer()
                    HStack(spacing: 48) {
                        Button { call.declineIncoming() } label: {
                            ZStack {
                                Circle().fill(FluidColors.danger).frame(width: 68, height: 68)
                                Image(systemName: "phone.down.fill").foregroundStyle(.white).font(.title2)
                            }
                        }
                        Button { call.acceptIncoming(info) } label: {
                            ZStack {
                                Circle().fill(FluidColors.success).frame(width: 68, height: 68)
                                Image(systemName: "phone.fill").foregroundStyle(.white).font(.title2)
                            }
                        }
                    }
                    .padding(.bottom, Space.xxl)
                }
            }
        case .ended(let msg):
            VStack {
                Text(msg).foregroundStyle(.white)
                Button("Cerrar") { call.hangUp() }
            }
            .padding()
            .fluidGlassCard()
        }
    }

    private var statusText: String {
        switch call.state {
        case .outgoing: return "Llamando..."
        case .connecting: return "Conectando..."
        case .active: return "En llamada"
        default: return ""
        }
    }
}
