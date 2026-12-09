import Foundation

struct AnimatedCoverEntry: Codable {
    let title: String?
    let artist: String?
    let videoUrl: String?
    let hlsUrl: String?
}

final class AnimatedArtworkService {
    static let shared = AnimatedArtworkService()
    private var entries: [String: URL] = [:]

    private init() {
        loadBundledCovers()
    }

    private func loadBundledCovers() {
        guard let url = Bundle.main.url(forResource: "animated_covers", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        for (key, value) in raw {
            if let str = value as? String, let mediaUrl = URL(string: str) {
                entries[key.lowercased()] = mediaUrl
            } else if let dict = value as? [String: Any],
                      let str = (dict["hlsUrl"] as? String) ?? (dict["videoUrl"] as? String) ?? (dict["url"] as? String),
                      let mediaUrl = URL(string: str) {
                entries[key.lowercased()] = mediaUrl
            }
        }
    }

    func animatedURL(for track: Track) -> URL? {
        guard SettingsStore.shared.animatedArtworkEnabled,
              SettingsStore.shared.isModEnabled("animated_covers") else {
            return nil
        }
        let key1 = "\(track.title) - \(track.artist)".lowercased()
        let key2 = track.title.lowercased()
        return entries[track.id.lowercased()] ?? entries[key1] ?? entries[key2]
    }
}
