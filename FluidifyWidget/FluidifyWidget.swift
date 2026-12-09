import WidgetKit
import SwiftUI

struct FluidifyWidgetEntry: TimelineEntry {
    let date: Date
    let title: String
    let artist: String
    let artworkUrl: String?
    let isPlaying: Bool
    let isFavorite: Bool
    let progress: Double
    let accentHex: UInt32
}

struct WidgetSnapshot: Codable {
    var title: String
    var artist: String
    var artworkUrl: String?
    var isPlaying: Bool
    var isFavorite: Bool
    var progress: Double
    var accentHex: UInt32
}

struct FluidifyTimelineProvider: TimelineProvider {
    private let appGroupId = "group.com.dev1nox.fluidify"
    private let snapshotKey = "widget_playback_snapshot"

    private static func defaultEntry() -> FluidifyWidgetEntry {
        FluidifyWidgetEntry(
            date: Date(),
            title: "Fluidify",
            artist: "Tu música en iPhone",
            artworkUrl: nil,
            isPlaying: false,
            isFavorite: false,
            progress: 0.35,
            accentHex: 0x30D158
        )
    }

    func placeholder(in context: Context) -> FluidifyWidgetEntry {
        Self.defaultEntry()
    }

    func getSnapshot(in context: Context, completion: @escaping (FluidifyWidgetEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FluidifyWidgetEntry>) -> Void) {
        let entry = loadEntry()
        let next = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date()
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func loadEntry() -> FluidifyWidgetEntry {
        guard let defaults = UserDefaults(suiteName: appGroupId),
              let data = defaults.data(forKey: snapshotKey),
              let s = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else {
            return Self.defaultEntry()
        }

        return FluidifyWidgetEntry(
            date: Date(),
            title: s.title,
            artist: s.artist,
            artworkUrl: s.artworkUrl,
            isPlaying: s.isPlaying,
            isFavorite: s.isFavorite,
            progress: s.progress,
            accentHex: s.accentHex
        )
    }
}

struct FluidifyWidgetView: View {
    var entry: FluidifyWidgetEntry
    @Environment(\.widgetFamily) private var family

    private var accent: Color {
        let r = Double((entry.accentHex >> 16) & 0xFF) / 255.0
        let g = Double((entry.accentHex >> 8) & 0xFF) / 255.0
        let b = Double(entry.accentHex & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }

    var body: some View {
        ZStack {
            Color.black
            LinearGradient(
                colors: [accent.opacity(0.32), Color(red: 0.06, green: 0.06, blue: 0.08)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(accent.opacity(0.25))
                            .frame(width: family == .systemSmall ? 44 : 52, height: family == .systemSmall ? 44 : 52)
                        Image(systemName: "music.note")
                            .foregroundStyle(.white)
                    }

                    if family != .systemSmall {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.title)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(entry.artist)
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.7))
                                .lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: entry.isFavorite ? "heart.fill" : "heart")
                            .foregroundStyle(entry.isFavorite ? accent : Color.white.opacity(0.6))
                    }
                }

                if family == .systemSmall {
                    Text(entry.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(entry.artist)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }

                Spacer()

                HStack {
                    Image(systemName: "backward.fill")
                    Spacer()
                    Image(systemName: entry.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(accent)
                    Spacer()
                    Image(systemName: "forward.fill")
                }
                .foregroundStyle(.white.opacity(0.85))

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.15))
                        Capsule().fill(accent).frame(width: geo.size.width * min(max(entry.progress, 0), 1))
                    }
                }
                .frame(height: 3)
            }
            .padding(14)
        }
        .containerBackground(.black, for: .widget)
    }
}

@main
struct FluidifyWidget: Widget {
    let kind: String = "FluidifyWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FluidifyTimelineProvider()) { entry in
            FluidifyWidgetView(entry: entry)
        }
        .configurationDisplayName("Fluidify")
        .description("Controla tu música de Fluidify desde la pantalla de inicio.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
