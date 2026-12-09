import SwiftUI

enum AppRoute: Hashable {
    case artist(name: String, id: String?)
    case album(Album)
    case playlist(Playlist)
    case wrapped
    case weekly
    case streaks
    case party
    case chats
    case chat(ChatThread)
    case account
    case friends
    case friendProfile(FriendProfile)
    case sharedPlaylists
    case equalizer
    case alarm
    case mods
    case admin
}

@main
struct FluidifyApp: App {
    @State private var settings = SettingsStore.shared

    var body: some Scene {
        WindowGroup {
            Group {
                if !settings.onboardingCompleted {
                    OnboardingScreen()
                } else {
                    RootContentView()
                }
            }
            .preferredColorScheme(.dark)
            .tint(FluidColors.accent)
        }
    }
}

struct RootContentView: View {
    @State private var selectedTab: FluidTab = .home
    @State private var navPath = NavigationPath()
    @State private var showPlayer = false
    @State private var optionsTrack: Track?
    @State private var sendFriendTrack: Track?

    @State private var audio = AudioEngine.shared
    @State private var call = CallManager.shared
    @State private var alarmScheduler = AlarmScheduler.shared
    @State private var settings = SettingsStore.shared

    var body: some View {
        ZStack {
            NavigationStack(path: $navPath) {
                Group {
                    switch selectedTab {
                    case .home:
                        HomeScreen(
                            onOpenExplore: { selectedTab = .explore },
                            onOpenWrapped: { navPath.append(AppRoute.wrapped) },
                            onOpenWeekly: { navPath.append(AppRoute.weekly) },
                            onOpenStreaks: { navPath.append(AppRoute.streaks) },
                            onOpenParty: { navPath.append(AppRoute.party) },
                            onOpenChats: { navPath.append(AppRoute.chats) },
                            onOpenAlarm: { navPath.append(AppRoute.alarm) },
                            onOpenFriendProfile: { navPath.append(AppRoute.friendProfile($0)) },
                            onSelectTrackOptions: { optionsTrack = $0 }
                        )
                    case .explore:
                        ExploreScreen(
                            onOpenArtist: { name, id in navPath.append(AppRoute.artist(name: name, id: id)) },
                            onOpenAlbum: { navPath.append(AppRoute.album($0)) },
                            onOpenPlaylist: { navPath.append(AppRoute.playlist($0)) },
                            onSelectTrackOptions: { optionsTrack = $0 }
                        )
                    case .library:
                        LibraryScreen(
                            onOpenPlaylist: { navPath.append(AppRoute.playlist($0)) },
                            onOpenAlbum: { navPath.append(AppRoute.album($0)) },
                            onOpenArtist: { name, id in navPath.append(AppRoute.artist(name: name, id: id)) },
                            onOpenSharedPlaylists: { navPath.append(AppRoute.sharedPlaylists) },
                            onSelectTrackOptions: { optionsTrack = $0 }
                        )
                    case .settings:
                        SettingsScreen(
                            onOpenAccount: { navPath.append(AppRoute.account) },
                            onOpenEqualizer: { navPath.append(AppRoute.equalizer) },
                            onOpenAlarm: { navPath.append(AppRoute.alarm) },
                            onOpenMods: { navPath.append(AppRoute.mods) },
                            onOpenTour: { settings.onboardingCompleted = false },
                            onOpenAdmin: { navPath.append(AppRoute.admin) }
                        )
                    }
                }
                .navigationDestination(for: AppRoute.self) { route in
                    switch route {
                    case .artist(let name, let id):
                        ArtistScreen(
                            artistName: name,
                            artistId: id,
                            onOpenAlbum: { navPath.append(AppRoute.album($0)) },
                            onSelectTrackOptions: { optionsTrack = $0 }
                        )
                    case .album(let album):
                        AlbumScreen(album: album, onSelectTrackOptions: { optionsTrack = $0 })
                    case .playlist(let playlist):
                        PlaylistScreen(playlist: playlist, onSelectTrackOptions: { optionsTrack = $0 })
                    case .wrapped:
                        WrappedScreen()
                    case .weekly:
                        WeeklyScreen()
                    case .streaks:
                        StreakScreen()
                    case .party:
                        PartyScreen()
                    case .chats:
                        ChatsScreen { navPath.append(AppRoute.chat($0)) }
                    case .chat(let thread):
                        ChatScreen(chat: thread)
                    case .account:
                        AccountScreen { navPath.append(AppRoute.friends) }
                    case .friends:
                        FriendsScreen { navPath.append(AppRoute.friendProfile($0)) }
                    case .friendProfile(let friend):
                        FriendProfileScreen(friend: friend)
                    case .sharedPlaylists:
                        SharedPlaylistsScreen()
                    case .equalizer:
                        EqualizerScreen()
                    case .alarm:
                        AlarmScreen()
                    case .mods:
                        ModsPage()
                    case .admin:
                        AdminScreen()
                    }
                }
            }

            // Top Dynamic Island Overlay
            VStack {
                DynamicIslandOverlay()
                    .padding(.top, 4)
                Spacer()
            }

            // Bottom MiniPlayer + Floating Pill Nav
            VStack(spacing: Space.sm) {
                Spacer()

                if let err = audio.state.errorMessage {
                    Text(err)
                        .font(FluidTypography.labelMedium)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(FluidColors.danger.opacity(0.92)))
                        .onTapGesture { audio.state.errorMessage = nil }
                }

                FluidifyMiniPlayer {
                    showPlayer = true
                }
                .padding(.horizontal, Space.md)

                FluidifyBottomNavBar(selectedTab: $selectedTab)
                    .padding(.horizontal, Space.lg)
                    .padding(.bottom, Space.xs)
            }

            // Active Call Overlay
            if call.state != .idle {
                CallOverlayView()
                    .transition(.opacity)
            }

            // Active Ringing Alarm Overlay
            if let ringing = alarmScheduler.activeRingingAlarm {
                ZStack {
                    FluidColors.voidObsidian.opacity(0.96).ignoresSafeArea()
                    VStack(spacing: Space.xl) {
                        IconBadge(systemName: "alarm.fill", color: FluidColors.accent, size: 88)
                        Text(ringing.formattedTime)
                            .font(FluidTypography.displayLarge)
                            .foregroundStyle(.white)
                        Text(ringing.label)
                            .font(FluidTypography.headlineSmall)
                            .foregroundStyle(FluidColors.onSurfaceVariant)
                        HStack(spacing: Space.lg) {
                            GlassPill(title: "Posponer 5 min") {
                                alarmScheduler.snoozeRinging(minutes: 5)
                            }
                            GlassPill(title: "Detener", isSelected: true) {
                                alarmScheduler.dismissRinging()
                            }
                        }
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showPlayer) {
            PlayerScreen(
                onOpenArtist: { name, id in navPath.append(AppRoute.artist(name: name, id: id)) },
                onOpenEqualizer: { navPath.append(AppRoute.equalizer) },
                onSendToFriend: { sendFriendTrack = $0 }
            )
        }
        .sheet(item: $optionsTrack) { track in
            TrackOptionsSheet(
                track: track,
                onOpenArtist: { name, id in navPath.append(AppRoute.artist(name: name, id: id)) },
                onSendToFriend: { sendFriendTrack = $0 }
            )
        }
        .sheet(item: $sendFriendTrack) { track in
            SendToFriendSheet(track: track)
        }
    }
}
