import Foundation
import Observation

struct LocalBackupPayload: Codable {
    var version: Int = 1
    var exportedAt: Date = Date()
    var favorites: [Track]
    var history: [Track]
    var playlists: [Playlist]
    var likedAlbums: [Album]
    var likedPlaylists: [Playlist]
    var followedArtists: [ArtistSummary]
    var alarms: [MusicAlarm]
    var streak: StreakState
}

@Observable
final class LocalDatabase {
    static let shared = LocalDatabase()

    var favorites: [Track] = []
    var history: [Track] = []
    var playlists: [Playlist] = []
    var likedAlbums: [Album] = []
    var likedPlaylists: [Playlist] = []
    var followedArtists: [ArtistSummary] = []
    var downloads: [Track] = []
    var alarms: [MusicAlarm] = []
    var streak: StreakState = StreakState()
    var playCounts: [String: Int] = [:]

    private let fileManager = FileManager.default
    private var baseDir: URL {
        let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("FluidifyDB", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    var downloadsDir: URL {
        let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Downloads", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private init() {
        loadAll()
    }

    private func load<T: Decodable>(_ filename: String, default fallback: T) -> T {
        let url = baseDir.appendingPathComponent(filename)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(T.self, from: data) else {
            return fallback
        }
        return decoded
    }

    private func save<T: Encodable>(_ value: T, to filename: String) {
        let url = baseDir.appendingPathComponent(filename)
        if let data = try? JSONEncoder().encode(value) {
            try? data.write(to: url, options: .atomic)
        }
    }

    func loadAll() {
        favorites = load("favorites.json", default: [])
        history = load("history.json", default: [])
        playlists = load("playlists.json", default: [])
        likedAlbums = load("liked_albums.json", default: [])
        likedPlaylists = load("liked_playlists.json", default: [])
        followedArtists = load("followed_artists.json", default: [])
        downloads = load("downloads.json", default: [])
        alarms = load("alarms.json", default: [])
        streak = load("streak.json", default: StreakState())
        playCounts = load("play_counts.json", default: [:])
    }

    // MARK: - Favorites
    func isFavorite(_ trackId: String) -> Bool {
        favorites.contains { $0.id == trackId }
    }

    @discardableResult
    func toggleFavorite(_ track: Track) -> Bool {
        if let idx = favorites.firstIndex(where: { $0.id == track.id }) {
            favorites.remove(at: idx)
            save(favorites, to: "favorites.json")
            return false
        } else {
            var copy = track
            copy.isFavorite = true
            copy.addedAt = Date()
            favorites.insert(copy, at: 0)
            save(favorites, to: "favorites.json")
            return true
        }
    }

    // MARK: - History & Stats
    func recordPlay(_ track: Track) {
        var copy = track
        copy.addedAt = Date()
        history.removeAll { $0.id == track.id }
        history.insert(copy, at: 0)
        if history.count > 200 {
            history = Array(history.prefix(200))
        }
        save(history, to: "history.json")

        playCounts[track.id, default: 0] += 1
        save(playCounts, to: "play_counts.json")

        updateStreak(minutesToAdd: max(1, track.durationSeconds / 60))
    }

    func clearHistory() {
        history = []
        save(history, to: "history.json")
    }

    // MARK: - Playlists
    @discardableResult
    func createPlaylist(title: String, description: String? = nil) -> Playlist {
        let pl = Playlist(
            id: "local-\(UUID().uuidString)",
            title: title,
            subtitle: "Playlist personal",
            description: description,
            ownerName: "Tú",
            tracks: []
        )
        playlists.insert(pl, at: 0)
        save(playlists, to: "playlists.json")
        return pl
    }

    func deletePlaylist(_ playlistId: String) {
        playlists.removeAll { $0.id == playlistId }
        save(playlists, to: "playlists.json")
    }

    func addTrack(_ track: Track, toPlaylist playlistId: String) {
        guard let idx = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        if !playlists[idx].tracks.contains(where: { $0.id == track.id }) {
            playlists[idx].tracks.append(track)
            playlists[idx].trackIds.append(track.id)
            if playlists[idx].artworkUrl == nil {
                playlists[idx].artworkUrl = track.artworkUrl
            }
            if let art = track.artworkUrl, !playlists[idx].artworkUrls.contains(art) {
                playlists[idx].artworkUrls.append(art)
            }
            save(playlists, to: "playlists.json")
        }
    }

    func removeTrack(_ trackId: String, fromPlaylist playlistId: String) {
        guard let idx = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        playlists[idx].tracks.removeAll { $0.id == trackId }
        playlists[idx].trackIds.removeAll { $0 == trackId }
        save(playlists, to: "playlists.json")
    }

    // MARK: - Albums / Playlists / Artists Likes
    func isAlbumLiked(_ id: String) -> Bool { likedAlbums.contains { $0.id == id } }
    func toggleAlbumLike(_ album: Album) {
        if let idx = likedAlbums.firstIndex(where: { $0.id == album.id }) {
            likedAlbums.remove(at: idx)
        } else {
            likedAlbums.insert(album, at: 0)
        }
        save(likedAlbums, to: "liked_albums.json")
    }

    func isPlaylistLiked(_ id: String) -> Bool { likedPlaylists.contains { $0.id == id } }
    func togglePlaylistLike(_ playlist: Playlist) {
        if let idx = likedPlaylists.firstIndex(where: { $0.id == playlist.id }) {
            likedPlaylists.remove(at: idx)
        } else {
            likedPlaylists.insert(playlist, at: 0)
        }
        save(likedPlaylists, to: "liked_playlists.json")
    }

    func isArtistFollowed(_ id: String) -> Bool { followedArtists.contains { $0.id == id } }
    func toggleFollowArtist(_ artist: ArtistSummary) {
        if let idx = followedArtists.firstIndex(where: { $0.id == artist.id }) {
            followedArtists.remove(at: idx)
        } else {
            followedArtists.insert(artist, at: 0)
        }
        save(followedArtists, to: "followed_artists.json")
    }

    // MARK: - Downloads
    func registerDownload(_ track: Track, localPath: String) {
        var copy = track
        copy.localFilePath = localPath
        downloads.removeAll { $0.id == track.id }
        downloads.insert(copy, at: 0)
        save(downloads, to: "downloads.json")
    }

    func removeDownload(_ trackId: String) {
        if let item = downloads.first(where: { $0.id == trackId }), let path = item.localFilePath {
            try? fileManager.removeItem(atPath: path)
        }
        downloads.removeAll { $0.id == trackId }
        save(downloads, to: "downloads.json")
    }

    func localFileURL(for trackId: String) -> URL? {
        guard let item = downloads.first(where: { $0.id == trackId }),
              let path = item.localFilePath,
              fileManager.fileExists(atPath: path) else {
            return nil
        }
        return URL(fileURLWithPath: path)
    }

    // MARK: - Alarms
    func saveAlarms(_ newAlarms: [MusicAlarm]) {
        alarms = newAlarms
        save(alarms, to: "alarms.json")
    }

    // MARK: - Streaks
    func updateStreak(minutesToAdd: Int) {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let today = formatter.string(from: Date())

        if streak.lastActiveDate != today {
            if let lastDate = formatter.date(from: streak.lastActiveDate),
               let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date()),
               Calendar.current.isDate(lastDate, inSameDayAs: yesterday) {
                streak.currentStreak += 1
            } else if streak.lastActiveDate.isEmpty {
                streak.currentStreak = 1
            } else {
                if streak.freezesAvailable > 0 {
                    streak.freezesAvailable -= 1
                    streak.currentStreak += 1
                } else {
                    streak.currentStreak = 1
                }
            }
            streak.todayMinutes = 0
            streak.lastActiveDate = today
            if !streak.historyDates.contains(today) {
                streak.historyDates.append(today)
            }
        }

        streak.todayMinutes += minutesToAdd
        streak.longestStreak = max(streak.longestStreak, streak.currentStreak)
        save(streak, to: "streak.json")
    }

    // MARK: - Wrapped & Weekly
    func computeWrappedStats() -> WrappedStats {
        let totalPlays = playCounts.values.reduce(0, +)
        let totalMinutes = max(streak.todayMinutes, history.reduce(0) { $0 + max(1, $1.durationSeconds / 60) } * max(1, totalPlays / max(1, history.count)))
        let sortedTracks = history.sorted { (playCounts[$0.id] ?? 1) > (playCounts[$1.id] ?? 1) }

        var artistCounts: [String: Int] = [:]
        for t in history {
            let count = playCounts[t.id] ?? 1
            artistCounts[t.artist, default: 0] += count
        }
        let topArtists = artistCounts
            .sorted { $0.value > $1.value }
            .prefix(5)
            .map { ArtistPlayStat(name: $0.key, plays: $0.value) }

        let hour = Calendar.current.component(.hour, from: Date())
        let personality: WrappedPersonality
        if hour >= 22 || hour <= 4 {
            personality = .nightOwl
        } else if Set(history.map(\.artist)).count > 12 {
            personality = .explorer
        } else if (playCounts.values.max() ?? 0) > 5 {
            personality = .loyalist
        } else {
            personality = .rhythmChaser
        }

        return WrappedStats(
            totalMinutes: totalMinutes,
            totalPlays: max(totalPlays, history.count),
            uniqueTracks: Set(history.map(\.id)).count,
            uniqueArtists: Set(history.map(\.artist)).count,
            topPercentile: totalPlays > 50 ? 1 : (totalPlays > 20 ? 5 : 15),
            topTracks: Array(sortedTracks.prefix(5)),
            topArtists: topArtists,
            personality: personality
        )
    }

    func computeWeeklyRecap() -> WeeklyRecap {
        let stats = computeWrappedStats()
        return WeeklyRecap(
            weekLabel: "Esta semana",
            totalMinutes: stats.totalMinutes,
            totalPlays: stats.totalPlays,
            topTracks: stats.topTracks,
            topArtists: stats.topArtists.map(\.name),
            peakDay: "Viernes"
        )
    }

    // MARK: - Backup
    func exportBackupJSON() -> Data? {
        let payload = LocalBackupPayload(
            favorites: favorites,
            history: history,
            playlists: playlists,
            likedAlbums: likedAlbums,
            likedPlaylists: likedPlaylists,
            followedArtists: followedArtists,
            alarms: alarms,
            streak: streak
        )
        return try? JSONEncoder().encode(payload)
    }

    func importBackupJSON(_ data: Data) -> Bool {
        guard let payload = try? JSONDecoder().decode(LocalBackupPayload.self, from: data) else {
            return false
        }
        favorites = payload.favorites
        history = payload.history
        playlists = payload.playlists
        likedAlbums = payload.likedAlbums
        likedPlaylists = payload.likedPlaylists
        followedArtists = payload.followedArtists
        alarms = payload.alarms
        streak = payload.streak
        save(favorites, to: "favorites.json")
        save(history, to: "history.json")
        save(playlists, to: "playlists.json")
        save(likedAlbums, to: "liked_albums.json")
        save(likedPlaylists, to: "liked_playlists.json")
        save(followedArtists, to: "followed_artists.json")
        save(alarms, to: "alarms.json")
        save(streak, to: "streak.json")
        return true
    }
}
