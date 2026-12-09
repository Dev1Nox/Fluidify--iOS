import SwiftUI

struct DynamicIslandOverlay: View {
    @State private var audio = AudioEngine.shared
    @State private var party = PartyManager.shared
    @State private var settings = SettingsStore.shared
    @State private var isExpanded = false

    var body: some View {
        if settings.isModEnabled("dynamic_island_hud"),
           let track = audio.state.currentTrack {
            HStack(spacing: 10) {
                TrackArtwork(urlString: track.artworkUrl, size: isExpanded ? 36 : 24, cornerRadius: 6)

                if isExpanded {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(track.title)
                            .font(FluidTypography.labelMedium)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(party.isHosting || party.isJoined ? "Jam activo • \(track.artist)" : track.artist)
                            .font(FluidTypography.labelSmall)
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(1)
                    }
                    Spacer()
                    Button {
                        audio.togglePlayPause()
                    } label: {
                        Image(systemName: audio.state.isPlaying ? "pause.fill" : "play.fill")
                            .foregroundStyle(FluidColors.accent)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(track.title)
                        .font(FluidTypography.labelSmall)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .frame(maxWidth: 140, alignment: .leading)
                    Image(systemName: audio.state.isPlaying ? "waveform" : "pause.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(FluidColors.accent)
                }
            }
            .padding(.horizontal, isExpanded ? 14 : 12)
            .padding(.vertical, isExpanded ? 10 : 6)
            .background(Capsule(style: .continuous).fill(Color.black.opacity(0.88)))
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.6)
            }
            .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
            .onTapGesture {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) {
                    isExpanded.toggle()
                }
            }
        }
    }
}
