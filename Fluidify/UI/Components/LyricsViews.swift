import SwiftUI

struct SyncedLyricsView: View {
    let lines: [LyricLine]
    let currentMillis: Int64
    let showTranslation: Bool
    var onSeek: (Double) -> Void
    var onSelectLineForCard: ((LyricLine) -> Void)? = nil

    private var activeIndex: Int {
        var active = -1
        for (idx, line) in lines.enumerated() {
            if currentMillis >= line.timeMillis {
                active = idx
            } else {
                break
            }
        }
        return active
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(Array(lines.enumerated()), id: \.element.id) { idx, line in
                        let isActive = idx == activeIndex
                        VStack(alignment: .leading, spacing: 4) {
                            Text(line.text)
                                .font(.system(size: isActive ? 24 : 20, weight: isActive ? .bold : .semibold, design: .rounded))
                                .foregroundStyle(isActive ? Color.white : Color.white.opacity(idx < activeIndex ? 0.38 : 0.55))
                                .scaleEffect(isActive ? 1.02 : 1.0, anchor: .leading)
                                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: isActive)

                            if showTranslation, let tr = line.translatedText, !tr.isEmpty {
                                Text(tr)
                                    .font(FluidTypography.bodyMedium)
                                    .foregroundStyle(FluidColors.accent.opacity(isActive ? 0.95 : 0.55))
                            }
                        }
                        .id(idx)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            CupertinoHaptics.selection()
                            onSeek(Double(line.timeMillis) / 1000.0)
                        }
                        .onLongPressGesture {
                            CupertinoHaptics.medium()
                            onSelectLineForCard?(line)
                        }
                    }
                }
                .padding(.horizontal, Space.lg)
                .padding(.vertical, Space.xxl)
            }
            .onChange(of: activeIndex) { _, newVal in
                guard newVal >= 0 else { return }
                withAnimation(.easeInOut(duration: 0.45)) {
                    proxy.scrollTo(newVal, anchor: .center)
                }
            }
        }
    }
}

struct LyricCardSheet: View {
    let track: Track
    let line: LyricLine
    @Environment(\.dismiss) private var dismiss
    @State private var renderedImage: UIImage?

    var body: some View {
        NavigationStack {
            VStack(spacing: Space.xl) {
                cardPreview
                    .padding(.horizontal, Space.xl)

                if let renderedImage {
                    ShareLink(
                        item: Image(uiImage: renderedImage),
                        preview: SharePreview("\(track.title) — \(line.text)", image: Image(uiImage: renderedImage))
                    ) {
                        Label("Compartir tarjeta", systemImage: "square.and.arrow.up")
                            .font(FluidTypography.labelLarge)
                            .foregroundStyle(FluidColors.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Capsule().fill(FluidColors.accent))
                    }
                    .padding(.horizontal, Space.xl)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(FluidColors.voidObsidian)
            .navigationTitle("Tarjeta de letra")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .onAppear {
                let renderer = ImageRenderer(content: cardPreview.frame(width: 340))
                renderer.scale = 3.0
                renderedImage = renderer.uiImage
            }
        }
    }

    private var cardPreview: some View {
        VStack(alignment: .leading, spacing: Space.lg) {
            HStack(spacing: Space.md) {
                TrackArtwork(urlString: track.artworkUrl, size: 48, cornerRadius: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(FluidTypography.titleSmall)
                        .foregroundStyle(.white)
                    Text(track.artist)
                        .font(FluidTypography.bodySmall)
                        .foregroundStyle(.white.opacity(0.75))
                }
            }

            Text("“\(line.text)”")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Image(systemName: "waveform")
                    .foregroundStyle(FluidColors.accent)
                Text("Fluidify")
                    .font(FluidTypography.labelMedium)
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .padding(Space.xl)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [FluidColors.accent.opacity(0.55), Color(hex: 0x101014)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
        }
    }
}
