import Foundation

struct MusicAlarm: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var hour: Int
    var minute: Int
    var isEnabled: Bool = true
    var repeatWeekdays: Set<Int> = [] // 1 = Sun ... 7 = Sat
    var track: Track? = nil
    var label: String = "Alarma Fluidify"
    var fadeInSeconds: Int = 15

    var formattedTime: String {
        String(format: "%02d:%02d", hour, minute)
    }
}

enum WrappedPersonality: String, Codable, CaseIterable {
    case nightOwl = "Búho Nocturno"
    case explorer = "Explorador Sónico"
    case loyalist = "Fiel de Corazón"
    case rhythmChaser = "Cazador de Ritmos"

    var subtitle: String {
        switch self {
        case .nightOwl: return "Tus mejores sesiones llegan cuando cae la noche."
        case .explorer: return "Siempre descubriendo artistas y géneros nuevos."
        case .loyalist: return "Cuando amas un tema, lo llevas en bucle."
        case .rhythmChaser: return "Energía constante en cada trayecto del día."
        }
    }
}

struct ArtistPlayStat: Codable, Equatable, Hashable, Identifiable {
    var id: String { name }
    var name: String
    var plays: Int
}

struct WrappedStats: Codable, Equatable {
    var totalMinutes: Int
    var totalPlays: Int
    var uniqueTracks: Int
    var uniqueArtists: Int
    var topPercentile: Int
    var topTracks: [Track]
    var topArtists: [ArtistPlayStat] = []
    var personality: WrappedPersonality
}

struct EqualizerPreset: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var bandsDb: [Float] // 5 bands: 60Hz, 230Hz, 910Hz, 3.6kHz, 14kHz
    var isCustom: Bool = false

    static let builtIn: [EqualizerPreset] = [
        EqualizerPreset(id: "flat", name: "Plano", bandsDb: [0, 0, 0, 0, 0]),
        EqualizerPreset(id: "bass", name: "Bass Boost", bandsDb: [6, 4, 0, 1, 2]),
        EqualizerPreset(id: "vocal", name: "Vocal", bandsDb: [-2, 0, 4, 5, 2]),
        EqualizerPreset(id: "electronic", name: "Electrónica", bandsDb: [5, 2, -1, 3, 5]),
        EqualizerPreset(id: "rock", name: "Rock", bandsDb: [4, 2, -1, 3, 4]),
        EqualizerPreset(id: "pop", name: "Pop", bandsDb: [2, 3, 2, 1, 2]),
        EqualizerPreset(id: "late_night", name: "Noche", bandsDb: [-3, 1, 2, 1, -2])
    ]
}

struct FluidifyMod: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var description: String
    var isEnabled: Bool
    var category: String
}

struct YtSearchItem: Identifiable, Hashable {
    var id: String
    var kind: String // "song", "video", "episode", "album", "artist", "playlist"
    var title: String
    var subtitle: String
    var thumbnailUrl: String?
    var artist: String = ""
    var artistId: String? = nil
    var artists: [ArtistRef] = []
    var album: String? = nil
    var durationSeconds: Int = 0
    var views: String? = nil

    var isPlayable: Bool {
        kind == "song" || kind == "video" || kind == "episode"
    }

    func toTrack() -> Track {
        Track(
            id: id,
            title: title,
            artist: artist.isEmpty ? subtitle : artist,
            album: album,
            artworkUrl: thumbnailUrl,
            durationSeconds: durationSeconds,
            sourceId: id,
            playCount: views,
            artistId: artistId ?? artists.first?.id,
            artists: artists
        )
    }
}

struct YtSearchSection: Identifiable {
    var id: String { "\(title)-\(isTop)" }
    var title: String
    var isTop: Bool
    var moreFilter: String?
    var items: [YtSearchItem]
}
