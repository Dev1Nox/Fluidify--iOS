import Foundation

struct ArtistRef: Identifiable, Codable, Hashable {
    var id: String?
    var name: String

    init(name: String, id: String? = nil) {
        self.name = name
        self.id = id
    }
}

struct Track: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var artist: String
    var album: String? = nil
    var artworkUrl: String? = nil
    var durationSeconds: Int
    var sourceId: String? = nil
    var isFavorite: Bool = false
    var isHiFi: Bool = false
    var playCount: String? = nil
    var playCountLong: Int64 = 0
    var artistId: String? = nil
    var artists: [ArtistRef] = []
    var hasVideo: Bool = false
    var addedAt: Date? = nil
    var localFilePath: String? = nil

    var effectiveVideoId: String? {
        if let sourceId, !sourceId.isEmpty, !sourceId.hasPrefix("spotify:") {
            return sourceId
        }
        if !id.isEmpty, !id.hasPrefix("spotify:") {
            return id
        }
        return nil
    }

    var formattedDuration: String {
        let mins = durationSeconds / 60
        let secs = durationSeconds % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

enum VideoType: String, Codable, Hashable {
    case official = "OFFICIAL"
    case live = "LIVE"
}

struct Video: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var artist: String
    var artworkUrl: String? = nil
    var durationSeconds: Int
    var views: String? = nil
    var viewsLong: Int64 = 0
    var type: VideoType = .official
}

struct SocialLink: Identifiable, Codable, Hashable {
    var id: String { "\(platform)-\(url)" }
    var platform: String
    var url: String
}

enum AlbumType: String, Codable, Hashable {
    case album = "ALBUM"
    case single = "SINGLE"
    case ep = "EP"
    case compilation = "COMPILATION"
}

struct Album: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var artist: String
    var artworkUrl: String? = nil
    var trackCount: Int = 0
    var year: String? = nil
    var type: AlbumType = .album
    var isFeatured: Bool = false
    var playCountLong: Int64 = 0
}

struct Playlist: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var subtitle: String? = nil
    var description: String? = nil
    var ownerName: String? = nil
    var artworkUrl: String? = nil
    var artworkUrls: [String] = []
    var trackIds: [String] = []
    var tracks: [Track] = []
    var isArtistCurated: Bool = false
    var viewsText: String? = nil
    var viewsLong: Int64 = 0
}

struct ArtistSummary: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var imageUrl: String? = nil
    var monthlyListeners: String? = nil
    var followersCountLong: Int64 = 0
}

struct Artist: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var realName: String? = nil
    var imageUrl: String? = nil
    var bannerUrl: String? = nil
    var bio: String? = nil
    var genres: [String] = []
    var origin: String? = nil
    var followersCount: String? = nil
    var totalViews: String? = nil
    var startYear: String? = nil
    var socialLinks: [SocialLink] = []
    var isFollowed: Bool = false
    var popularTracks: [Track] = []
    var albums: [Album] = []
    var singles: [Album] = []
    var playlists: [Playlist] = []
    var featuredIn: [Playlist] = []
    var videos: [Video] = []
    var livePerformances: [Video] = []
    var relatedArtists: [ArtistSummary] = []
}

enum LibraryFilter: String, CaseIterable, Identifiable {
    case musica = "Música"
    case playlists = "Playlists"
    case albumes = "Álbumes"
    case descargas = "Descargas"
    case mix = "Mixes"

    var id: String { rawValue }
}

enum RepeatMode: String, Codable, CaseIterable {
    case off = "OFF"
    case all = "ALL"
    case one = "ONE"

    var next: RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }
}

struct LyricWord: Identifiable, Codable, Hashable {
    var id: String { "\(startMs)-\(text)" }
    var text: String
    var startMs: Int64
    var endMs: Int64
}

struct LyricLine: Identifiable, Codable, Hashable {
    var id: String { "\(timeMillis)-\(text.prefix(12))" }
    var timeMillis: Int64
    var text: String
    var endMillis: Int64? = nil
    var words: [LyricWord] = []
    var translatedText: String? = nil
}

struct PlaybackState: Equatable {
    var currentTrack: Track? = nil
    var queue: [Track] = []
    var currentIndex: Int = -1
    var isPlaying: Bool = false
    var isBuffering: Bool = false
    var positionSeconds: Double = 0
    var durationSeconds: Double = 0
    var shuffleEnabled: Bool = false
    var repeatMode: RepeatMode = .off
    var originalQueue: [Track] = []
    var errorMessage: String? = nil
    var playbackSpeed: Float = 1.0
    var isVideoMode: Bool = false
    var isVideoLoading: Bool = false
    var videoStreamURL: URL? = nil
    var pitchSemitones: Int = 0
}
