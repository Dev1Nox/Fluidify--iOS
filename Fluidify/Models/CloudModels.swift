import Foundation

struct CloudSession: Codable, Equatable {
    var accessToken: String
    var refreshToken: String
    var expiresAtMillis: Int64
    var userId: String
    var username: String

    var isExpired: Bool {
        Int64(Date().timeIntervalSince1970 * 1000) >= expiresAtMillis - 60_000
    }
}

struct FriendProfile: Identifiable, Codable, Hashable {
    var id: String
    var username: String
    var displayName: String?
    var avatarUrl: String?
    var currentTrackTitle: String?
    var currentTrackArtist: String?
    var currentTrackArtwork: String?
    var currentTrackId: String?
    var isListening: Bool = false
    var streakDays: Int = 0
    var updatedAt: Date?
}

struct FriendRequestItem: Identifiable, Codable, Hashable {
    var id: String
    var fromUserId: String
    var fromUsername: String
    var toUserId: String
    var status: String
    var createdAt: Date?
}

struct ChatThread: Identifiable, Codable, Hashable {
    var id: String
    var peerUserId: String
    var peerUsername: String
    var lastMessage: String?
    var lastMessageAt: Date?
    var unreadCount: Int = 0
}

struct ChatMessage: Identifiable, Codable, Hashable {
    var id: String
    var chatId: String
    var senderId: String
    var senderUsername: String?
    var text: String?
    var imageUrl: String?
    var sharedTrack: Track?
    var createdAt: Date
    var isRead: Bool = false
}

struct SharedPlaylist: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var ownerId: String
    var ownerUsername: String
    var memberCount: Int
    var tracks: [Track]
    var updatedAt: Date?
}

struct PartyInvite: Identifiable, Codable, Hashable {
    var id: String
    var hostUserId: String
    var hostName: String
    var hostIp: String
    var roomCode: String?
    var createdAt: Date?
}

struct CallInfo: Identifiable, Codable, Hashable {
    var id: String
    var callerId: String
    var callerUsername: String
    var calleeId: String
    var calleeUsername: String
    var roomName: String
    var status: String
    var isVideo: Bool
    var createdAt: Date?
}

enum CallState: Equatable {
    case idle
    case outgoing(CallInfo)
    case incoming(CallInfo)
    case connecting(CallInfo)
    case active(CallInfo)
    case ended(String)
}

struct ParticipantTile: Identifiable, Hashable {
    var id: String
    var name: String
    var isLocal: Bool
    var isMuted: Bool
    var hasVideo: Bool
}

struct StreakState: Codable, Equatable {
    var currentStreak: Int = 0
    var longestStreak: Int = 0
    var todayMinutes: Int = 0
    var dailyGoalMinutes: Int = 15
    var lastActiveDate: String = ""
    var freezesAvailable: Int = 1
    var historyDates: [String] = []
}

struct WeeklyRecap: Codable, Equatable {
    var weekLabel: String
    var totalMinutes: Int
    var totalPlays: Int
    var topTracks: [Track]
    var topArtists: [String]
    var peakDay: String
}

struct Announcement: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var body: String
    var level: String // "info", "warning", "update"
    var actionUrl: String?
    var createdAt: Date?
}
