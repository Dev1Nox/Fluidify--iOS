import Foundation
import Observation

enum CloudError: LocalizedError {
    case message(String)
    case authExpired

    var errorDescription: String? {
        switch self {
        case .message(let msg): return msg
        case .authExpired: return "La sesión ha caducado, vuelve a iniciar sesión."
        }
    }
}

@Observable
final class SupabaseClient {
    static let shared = SupabaseClient()

    var session: CloudSession? = nil
    var friends: [FriendProfile] = []
    var pendingRequests: [FriendRequestItem] = []
    var chats: [ChatThread] = []
    var announcements: [Announcement] = []
    var sharedPlaylists: [SharedPlaylist] = []
    var partyInvites: [PartyInvite] = []

    private let base: String
    private let apiKey: String
    private let http: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        return URLSession(configuration: cfg)
    }()

    private let sessionKey = "fluidify_cloud_session"

    private init() {
        let info = Bundle.main.infoDictionary
        self.base = (info?["FLUIDIFY_SUPABASE_URL"] as? String ?? "https://pkgrmnkzwniiasfuhybp.supabase.co").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        self.apiKey = info?["FLUIDIFY_SUPABASE_KEY"] as? String ?? "sb_publishable_VYWLsf88a9Zdpi5SrVhUPg_un8BoFEy"
        restoreSession()
    }

    private func restoreSession() {
        guard let data = UserDefaults.standard.data(forKey: sessionKey),
              let saved = try? JSONDecoder().decode(CloudSession.self, from: data) else {
            return
        }
        self.session = saved
    }

    private func saveSession(_ s: CloudSession?) {
        self.session = s
        if let s, let data = try? JSONEncoder().encode(s) {
            UserDefaults.standard.set(data, forKey: sessionKey)
        } else {
            UserDefaults.standard.removeObject(forKey: sessionKey)
        }
    }

    func normalizeUsername(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    func validateUsername(_ raw: String) -> String? {
        let u = normalizeUsername(raw)
        let ok = u.range(of: "^[a-z0-9_.]{3,20}$", options: .regularExpression) != nil
        return ok ? nil : "El usuario debe tener 3-20 caracteres: letras, números, punto o guion bajo"
    }

    private func emailFor(_ username: String) -> String {
        "\(normalizeUsername(username))@fluidify.app"
    }

    // MARK: - Auth
    func signUp(username: String, password: String) async throws -> CloudSession {
        if let err = validateUsername(username) { throw CloudError.message(err) }
        let body: [String: Any] = [
            "email": emailFor(username),
            "password": password,
            "data": ["username": normalizeUsername(username)]
        ]
        let json = try await authCall(endpoint: "\(base)/auth/v1/signup", body: body)
        guard json["access_token"] != nil else {
            throw CloudError.message("Registro creado, pero Supabase pide confirmar el email.")
        }
        let s = try parseSession(json, fallbackUsername: username)
        await MainActor.run { self.saveSession(s) }
        try? await ensureProfile(session: s)
        return s
    }

    func signIn(username: String, password: String) async throws -> CloudSession {
        let body: [String: Any] = [
            "email": emailFor(username),
            "password": password
        ]
        let json = try await authCall(endpoint: "\(base)/auth/v1/token?grant_type=password", body: body)
        let s = try parseSession(json, fallbackUsername: username)
        await MainActor.run { self.saveSession(s) }
        try? await ensureProfile(session: s)
        return s
    }

    func signOut() {
        saveSession(nil)
        friends = []
        pendingRequests = []
        chats = []
        sharedPlaylists = []
    }

    func validSession() async throws -> CloudSession {
        guard let current = session else { throw CloudError.authExpired }
        if !current.isExpired { return current }
        let body: [String: Any] = ["refresh_token": current.refreshToken]
        do {
            let json = try await authCall(endpoint: "\(base)/auth/v1/token?grant_type=refresh_token", body: body)
            let refreshed = try parseSession(json, fallbackUsername: current.username)
            await MainActor.run { self.saveSession(refreshed) }
            return refreshed
        } catch {
            await MainActor.run { self.saveSession(nil) }
            throw CloudError.authExpired
        }
    }

    private func ensureProfile(session: CloudSession) async throws {
        let payload: [String: Any] = [
            "id": session.userId,
            "username": normalizeUsername(session.username),
            "updated_at": ISO8601DateFormatter().string(from: Date())
        ]
        _ = try await restRequest(
            path: "/rest/v1/profiles",
            method: "POST",
            body: payload,
            headers: ["Prefer": "resolution=merge-duplicates"],
            session: session
        )
    }

    // MARK: - Cloud Backup Sync
    func uploadBackup() async throws {
        let s = try await validSession()
        guard let backupData = LocalDatabase.shared.exportBackupJSON(),
              let jsonObj = try? JSONSerialization.jsonObject(with: backupData) else { return }
        let payload: [String: Any] = [
            "user_id": s.userId,
            "data": jsonObj,
            "device_id": "iphone-\(s.userId.prefix(6))",
            "updated_at_ms": Int64(Date().timeIntervalSince1970 * 1000)
        ]
        _ = try await restRequest(
            path: "/rest/v1/user_backups",
            method: "POST",
            body: payload,
            headers: ["Prefer": "resolution=merge-duplicates"],
            session: s
        )
    }

    func downloadBackup() async throws -> Bool {
        let s = try await validSession()
        let data = try await restRequest(
            path: "/rest/v1/user_backups?select=data,updated_at_ms&user_id=eq.\(s.userId)",
            method: "GET",
            session: s
        )
        guard let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let first = arr.first,
              let inner = first["data"],
              let innerData = try? JSONSerialization.data(withJSONObject: inner) else {
            return false
        }
        return await MainActor.run {
            LocalDatabase.shared.importBackupJSON(innerData)
        }
    }

    // MARK: - Social: Friends, Activity, Chats, Shared Playlists
    func refreshSocialData() async {
        guard let s = try? await validSession() else { return }

        // Announcements
        if let annData = try? await restRequest(path: "/rest/v1/announcements?select=*&order=created_at.desc&limit=5", method: "GET", session: s),
           let arr = try? JSONSerialization.jsonObject(with: annData) as? [[String: Any]] {
            let parsed = arr.compactMap { row -> Announcement? in
                guard let id = row["id"] as? String ?? (row["id"] as? Int).map(String.init),
                      let title = row["title"] as? String else { return nil }
                return Announcement(
                    id: id,
                    title: title,
                    body: row["body"] as? String ?? row["message"] as? String ?? "",
                    level: row["level"] as? String ?? "info",
                    actionUrl: row["action_url"] as? String
                )
            }
            await MainActor.run { self.announcements = parsed }
        }

        // Friends
        if let fData = try? await restRequest(path: "/rest/v1/friends?select=*&or=(user_id.eq.\(s.userId),friend_id.eq.\(s.userId))", method: "GET", session: s),
           let rows = try? JSONSerialization.jsonObject(with: fData) as? [[String: Any]] {
            let friendIds = rows.compactMap { row -> String? in
                let u = row["user_id"] as? String
                let f = row["friend_id"] as? String
                return u == s.userId ? f : u
            }
            if !friendIds.isEmpty {
                let inClause = friendIds.joined(separator: ",")
                if let pData = try? await restRequest(path: "/rest/v1/profiles?select=*&id=in.(\(inClause))", method: "GET", session: s),
                   let pRows = try? JSONSerialization.jsonObject(with: pData) as? [[String: Any]] {
                    let profiles = pRows.compactMap { r -> FriendProfile? in
                        guard let id = r["id"] as? String, let uname = r["username"] as? String else { return nil }
                        return FriendProfile(
                            id: id,
                            username: uname,
                            displayName: r["display_name"] as? String,
                            avatarUrl: r["avatar_url"] as? String,
                            currentTrackTitle: r["current_track_title"] as? String,
                            currentTrackArtist: r["current_track_artist"] as? String,
                            currentTrackArtwork: r["current_track_artwork"] as? String,
                            currentTrackId: r["current_track_id"] as? String,
                            isListening: (r["is_listening"] as? Bool) ?? false,
                            streakDays: (r["streak_days"] as? Int) ?? 0
                        )
                    }
                    await MainActor.run { self.friends = profiles }
                }
            }
        }

        // Chats
        if let cData = try? await restRequest(path: "/rest/v1/chats?select=*&or=(user_a.eq.\(s.userId),user_b.eq.\(s.userId))&order=updated_at.desc", method: "GET", session: s),
           let cRows = try? JSONSerialization.jsonObject(with: cData) as? [[String: Any]] {
            let mapped = cRows.compactMap { r -> ChatThread? in
                guard let id = r["id"] as? String else { return nil }
                let userA = r["user_a"] as? String ?? ""
                let userB = r["user_b"] as? String ?? ""
                let peerId = userA == s.userId ? userB : userA
                let peerName = friends.first(where: { $0.id == peerId })?.username ?? (r["peer_username"] as? String) ?? "Amigo"
                return ChatThread(
                    id: id,
                    peerUserId: peerId,
                    peerUsername: peerName,
                    lastMessage: r["last_message"] as? String
                )
            }
            await MainActor.run { self.chats = mapped }
        }
    }

    func sendFriendRequest(username: String) async throws {
        let s = try await validSession()
        let clean = normalizeUsername(username)
        let data = try await restRequest(path: "/rest/v1/profiles?select=id,username&username=eq.\(clean)", method: "GET", session: s)
        guard let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let targetId = arr.first?["id"] as? String else {
            throw CloudError.message("No existe ningún usuario llamado @\(clean)")
        }
        let body: [String: Any] = [
            "from_user_id": s.userId,
            "from_username": s.username,
            "to_user_id": targetId,
            "status": "pending"
        ]
        _ = try await restRequest(path: "/rest/v1/friend_requests", method: "POST", body: body, session: s)
    }

    func fetchMessages(chatId: String) async -> [ChatMessage] {
        guard let s = try? await validSession(),
              let data = try? await restRequest(path: "/rest/v1/chat_messages?select=*&chat_id=eq.\(chatId)&order=created_at.asc", method: "GET", session: s),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return rows.compactMap { r in
            guard let id = r["id"] as? String, let senderId = r["sender_id"] as? String else { return nil }
            var sharedTrack: Track? = nil
            if let trackDict = r["shared_track"] as? [String: Any],
               let tid = trackDict["id"] as? String,
               let tTitle = trackDict["title"] as? String {
                sharedTrack = Track(
                    id: tid,
                    title: tTitle,
                    artist: trackDict["artist"] as? String ?? "",
                    artworkUrl: trackDict["artworkUrl"] as? String,
                    durationSeconds: trackDict["durationSeconds"] as? Int ?? 0,
                    sourceId: tid
                )
            }
            return ChatMessage(
                id: id,
                chatId: chatId,
                senderId: senderId,
                senderUsername: r["sender_username"] as? String,
                text: r["text"] as? String,
                imageUrl: r["image_url"] as? String,
                sharedTrack: sharedTrack,
                createdAt: Date()
            )
        }
    }

    func sendMessage(chatId: String, text: String?, sharedTrack: Track? = nil) async throws {
        let s = try await validSession()
        var body: [String: Any] = [
            "chat_id": chatId,
            "sender_id": s.userId,
            "sender_username": s.username
        ]
        if let text { body["text"] = text }
        if let sharedTrack {
            body["shared_track"] = [
                "id": sharedTrack.id,
                "title": sharedTrack.title,
                "artist": sharedTrack.artist,
                "artworkUrl": sharedTrack.artworkUrl ?? "",
                "durationSeconds": sharedTrack.durationSeconds
            ]
        }
        _ = try await restRequest(path: "/rest/v1/chat_messages", method: "POST", body: body, session: s)
    }

    func fetchLiveKitToken(roomName: String) async throws -> String {
        let s = try await validSession()
        let body: [String: Any] = ["roomName": roomName, "participantName": s.username]
        let data = try await restRequest(path: "/functions/v1/livekit-token", method: "POST", body: body, session: s)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = json["token"] as? String else {
            throw CloudError.message("No se pudo obtener el token de LiveKit.")
        }
        return token
    }

    // MARK: - Low-level HTTP
    private func authCall(endpoint: String, body: [String: Any]) async throws -> [String: Any] {
        guard let url = URL(string: endpoint) else { throw CloudError.message("URL inválida") }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(apiKey, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await http.data(for: req)
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        if let httpResp = resp as? HTTPURLResponse, httpResp.statusCode >= 400 {
            let msg = (json["error_description"] as? String) ?? (json["msg"] as? String) ?? "Error de autenticación (\(httpResp.statusCode))"
            throw CloudError.message(msg)
        }
        return json
    }

    private func restRequest(
        path: String,
        method: String,
        body: [String: Any]? = nil,
        headers: [String: String] = [:],
        session: CloudSession
    ) async throws -> Data {
        guard let url = URL(string: "\(base)\(path)") else { throw CloudError.message("URL inválida") }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue(apiKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        if let body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let (data, resp) = try await http.data(for: req)
        if let httpResp = resp as? HTTPURLResponse, httpResp.statusCode == 401 {
            throw CloudError.authExpired
        }
        return data
    }

    private func parseSession(_ json: [String: Any], fallbackUsername: String) throws -> CloudSession {
        guard let access = json["access_token"] as? String,
              let refresh = json["refresh_token"] as? String,
              let user = json["user"] as? [String: Any],
              let uid = user["id"] as? String else {
            throw CloudError.message("Sesión inválida de Supabase")
        }
        let expiresIn = (json["expires_in"] as? Int64) ?? 3600
        let meta = user["user_metadata"] as? [String: Any]
        let uname = (meta?["username"] as? String) ?? normalizeUsername(fallbackUsername)
        let expiresAt = Int64(Date().timeIntervalSince1970 * 1000) + expiresIn * 1000
        return CloudSession(accessToken: access, refreshToken: refresh, expiresAtMillis: expiresAt, userId: uid, username: uname)
    }
}
