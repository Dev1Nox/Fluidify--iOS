import Foundation
import WidgetKit

struct WidgetPlaybackSnapshot: Codable {
    var title: String
    var artist: String
    var artworkUrl: String?
    var isPlaying: Bool
    var isFavorite: Bool
    var progress: Double
    var accentHex: UInt32
}

enum WidgetBridge {
    static let appGroupId = "group.com.dev1nox.fluidify"
    private static let snapshotKey = "widget_playback_snapshot"

    static func update(
        track: Track?,
        isPlaying: Bool,
        isFavorite: Bool,
        progress: Double
    ) {
        guard let defaults = UserDefaults(suiteName: appGroupId) else { return }
        let hex: UInt32 = switch DesignThemeManager.shared.variant {
        case .emerald: 0x30D158
        case .cyan: 0x64D2FF
        case .violet: 0xBF5AF2
        case .crimson: 0xFF453A
        case .amber: 0xFF9F0A
        case .rose: 0xFF375F
        case .blue: 0x0A84FF
        }

        let snapshot = WidgetPlaybackSnapshot(
            title: track?.title ?? "Fluidify",
            artist: track?.artist ?? "Toca para explorar música",
            artworkUrl: track?.artworkUrl,
            isPlaying: isPlaying,
            isFavorite: isFavorite,
            progress: min(max(progress, 0), 1),
            accentHex: hex
        )

        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: snapshotKey)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    static func read() -> WidgetPlaybackSnapshot {
        guard let defaults = UserDefaults(suiteName: appGroupId),
              let data = defaults.data(forKey: snapshotKey),
              let decoded = try? JSONDecoder().decode(WidgetPlaybackSnapshot.self, from: data) else {
            return WidgetPlaybackSnapshot(
                title: "Fluidify",
                artist: "Sin reproducción activa",
                artworkUrl: nil,
                isPlaying: false,
                isFavorite: false,
                progress: 0,
                accentHex: 0x30D158
            )
        }
        return decoded
    }
}
