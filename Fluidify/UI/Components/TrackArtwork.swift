import SwiftUI
import AVKit

struct TrackArtwork: View {
    let urlString: String?
    var size: CGFloat = 52
    var cornerRadius: CGFloat = FluidRadius.sm

    var body: some View {
        Group {
            if let urlString, let url = URL(string: urlString) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    default:
                        fallbackArt
                    }
                }
            } else {
                fallbackArt
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private var fallbackArt: some View {
        ZStack {
            LinearGradient(
                colors: [FluidColors.accent.opacity(0.45), FluidColors.surfaceContainerHigh],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "music.note")
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(FluidColors.onSurface.opacity(0.8))
        }
    }
}

struct LoopingVideoPlayerView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PlayerUIView {
        PlayerUIView(url: url)
    }

    func updateUIView(_ uiView: PlayerUIView, context: Context) {
        uiView.updateURL(url)
    }

    final class PlayerUIView: UIView {
        private var playerLayer = AVPlayerLayer()
        private var queuePlayer: AVQueuePlayer?
        private var looper: AVPlayerLooper?
        private var currentURL: URL?

        init(url: URL) {
            super.init(frame: .zero)
            layer.addSublayer(playerLayer)
            playerLayer.videoGravity = .resizeAspectFill
            updateURL(url)
        }

        required init?(coder: NSCoder) { fatalError() }

        func updateURL(_ url: URL) {
            guard currentURL != url else { return }
            currentURL = url
            let item = AVPlayerItem(url: url)
            let qp = AVQueuePlayer(playerItem: item)
            qp.isMuted = true
            looper = AVPlayerLooper(player: qp, templateItem: item)
            queuePlayer = qp
            playerLayer.player = qp
            qp.play()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            playerLayer.frame = bounds
        }
    }
}
