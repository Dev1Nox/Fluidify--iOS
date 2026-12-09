import Foundation

struct StreamInfo {
    let url: URL
    let title: String
    let artist: String
    let artistId: String?
    let durationSeconds: Int
    let thumbnailUrl: String?
    let httpHeaders: [String: String]
}

struct VideoStreamInfo {
    let url: URL
    let width: Int
    let height: Int
    let httpHeaders: [String: String]
}

enum ExtractorError: LocalizedError {
    case invalidResponse
    case noPlayableStream(String)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "Respuesta inválida de YouTube Music"
        case .noPlayableStream(let msg): return msg
        case .network(let msg): return msg
        }
    }
}

actor YouTubeMusicExtractor {
    static let shared = YouTubeMusicExtractor()

    private struct CachedStream {
        let info: StreamInfo
        let expiresAt: Date
    }

    private var streamCache: [String: CachedStream] = [:]
    private let streamTTL: TimeInterval = 90 * 60

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 18
        config.timeoutIntervalForResource = 30
        return URLSession(configuration: config)
    }()

    // MARK: - InnerTube Contexts (mismos clientes que usa yt-dlp en Android)
    private static let iosUA = "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)"
    private static let vrUA = "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip"
    private static let androidUA = "com.google.android.youtube/20.10.38 (Linux; U; Android 11) gzip"
    private static let tvUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"

    private struct PlayerClient {
        let name: String
        let context: [String: Any]
        let userAgent: String
    }

    private struct PickedStream {
        let info: StreamInfo
        let lowQuality: Bool
    }

    private var webRemixContext: [String: Any] {
        [
            "client": [
                "clientName": "WEB_REMIX",
                "clientVersion": "1.20260101.01.00",
                "hl": "es",
                "gl": "ES"
            ]
        ]
    }

    private func makePlayerClient(_ name: String) -> PlayerClient {
        switch name {
        case "tv_embedded":
            return PlayerClient(name: name, context: [
                "client": [
                    "clientName": "TVHTML5_SIMPLY_EMBEDDED_PLAYER",
                    "clientVersion": "2.0",
                    "hl": "es", "gl": "ES"
                ],
                "thirdParty": ["embedUrl": "https://www.youtube.com/"]
            ], userAgent: Self.tvUA)
        case "android_sdkless":
            return PlayerClient(name: name, context: [
                "client": [
                    "clientName": "ANDROID",
                    "clientVersion": "20.10.38",
                    "osName": "Android", "osVersion": "11",
                    "hl": "es", "gl": "ES"
                ]
            ], userAgent: Self.androidUA)
        case "android":
            return PlayerClient(name: name, context: [
                "client": [
                    "clientName": "ANDROID",
                    "clientVersion": "20.10.38",
                    "androidSdkVersion": 30,
                    "osName": "Android", "osVersion": "11",
                    "hl": "es", "gl": "ES"
                ]
            ], userAgent: Self.androidUA)
        case "android_vr":
            return PlayerClient(name: name, context: [
                "client": [
                    "clientName": "ANDROID_VR",
                    "clientVersion": "1.65.10",
                    "deviceMake": "Oculus", "deviceModel": "Quest 3",
                    "androidSdkVersion": 32,
                    "osName": "Android", "osVersion": "12L",
                    "hl": "es", "gl": "ES"
                ]
            ], userAgent: Self.vrUA)
        default: // ios
            return PlayerClient(name: "ios", context: [
                "client": [
                    "clientName": "IOS",
                    "clientVersion": "20.10.4",
                    "deviceMake": "Apple", "deviceModel": "iPhone16,2",
                    "osName": "iPhone", "osVersion": "18.3.2.22D82",
                    "hl": "es", "gl": "ES"
                ]
            ], userAgent: Self.iosUA)
        }
    }

    /// Android: tv_embedded -> android_sdkless -> android. Se añaden ios y android_vr como extra en iPhone.
    private func orderedClients(attempt: Int) -> [PlayerClient] {
        let names = ["tv_embedded", "android_sdkless", "android", "ios", "android_vr"]
        let shift = attempt % names.count
        let rotated = Array(names[shift...] + names[..<shift])
        return rotated.map { makePlayerClient($0) }
    }

    private var iosPlayerContext: [String: Any] { makePlayerClient("ios").context }
    private var androidVRContext: [String: Any] { makePlayerClient("android_vr").context }

    func invalidateCache(videoId: String? = nil) {
        if let videoId {
            streamCache = streamCache.filter { !$0.key.hasPrefix(videoId + "|") }
        } else {
            streamCache.removeAll()
        }
    }

    // MARK: - Search
    func search(query: String, filter: String? = nil) async throws -> [YtSearchSection] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var body: [String: Any] = [
            "context": webRemixContext,
            "query": trimmed
        ]
        if let filter, let params = filterParams(for: filter) {
            body["params"] = params
        }

        let json = try await postInnerTube(endpoint: "https://music.youtube.com/youtubei/v1/search?prettyPrint=false", body: body)
        var sections = parseSearchSections(json)

        // Optional Spotify metadata enrichment if user configured keys
        if filter == nil || filter == "songs" {
            let spotifyItems = await searchOptionalSpotify(query: trimmed)
            if !spotifyItems.isEmpty {
                sections.append(YtSearchSection(title: "Spotify (Metadatos)", isTop: false, moreFilter: nil, items: spotifyItems))
            }
        }
        return sections
    }

    private func filterParams(for filter: String) -> String? {
        switch filter {
        case "songs": return "EgWKAQIIAWoKEAMQBBAJEAoQBQ%3D%3D"
        case "videos": return "EgWKAQIQAWoKEAMQBBAJEAoQBQ%3D%3D"
        case "albums": return "EgWKAQIYAWoKEAMQBBAJEAoQBQ%3D%3D"
        case "artists": return "EgWKAQIgAWoKEAMQBBAJEAoQBQ%3D%3D"
        case "playlists": return "EgWKAQIoAWoKEAMQBBAJEAoQBQ%3D%3D"
        default: return nil
        }
    }

    // MARK: - Stream Resolution
    func getStreamInfo(
        videoId: String,
        attempt: Int = 0,
        fallbackQuery: String = "",
        targetDuration: Int = 0,
        hifi: Bool = true,
        dataSaving: Bool = false
    ) async throws -> StreamInfo {
        let cacheKey = "\(videoId)|\(hifi)|\(dataSaving)"
        if attempt == 0, let cached = streamCache[cacheKey], cached.expiresAt > Date() {
            return cached.info
        }

        func remember(_ info: StreamInfo) -> StreamInfo {
            streamCache[cacheKey] = CachedStream(info: info, expiresAt: Date().addingTimeInterval(streamTTL))
            return info
        }

        // Fase 1-2: cadena de clientes (como yt-dlp en Android)
        let direct = await resolveDirect(videoId: videoId, attempt: attempt, hifi: hifi, dataSaving: dataSaving)
        if let good = direct.good { return remember(good) }

        if let info = try? await fetchPipedStream(videoId: videoId) { return remember(info) }

        // Fase 4: versión completa alternativa (Topic/Audio, Archive.org, Audius)
        var query = fallbackQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty { query = await fetchOembedQuery(videoId: videoId) }
        if !query.isEmpty,
           let alt = await resolveAlternative(query: query, excluding: videoId, targetDuration: targetDuration, hifi: hifi, dataSaving: dataSaving) {
            return remember(alt)
        }

        // Último recurso: flujo muxed de baja calidad (itag 18). Suena, aunque sea el vídeo.
        if let low = direct.low { return low }

        throw ExtractorError.noPlayableStream("Canción bloqueada o sin versión completa disponible.")
    }

    /// Prueba cada cliente en orden. Devuelve el primer flujo bueno y, aparte, uno de baja calidad como reserva.
    private func resolveDirect(videoId: String, attempt: Int, hifi: Bool, dataSaving: Bool) async -> (good: StreamInfo?, low: StreamInfo?) {
        var low: StreamInfo?
        for client in orderedClients(attempt: attempt) {
            guard let picked = try? await fetchPlayerStream(videoId: videoId, client: client, hifi: hifi, dataSaving: dataSaving) else { continue }
            if !picked.lowQuality { return (picked.info, low) }
            if low == nil { low = picked.info }
        }
        return (nil, low)
    }

    /// Calienta la caché con la URL de la siguiente canción para que el cambio sea inmediato.
    func prefetch(videoId: String, hifi: Bool = true, dataSaving: Bool = false) async {
        _ = try? await getStreamInfo(videoId: videoId, hifi: hifi, dataSaving: dataSaving)
    }

    // MARK: - Alternativas (port de _resolve_unrestricted_alt)
    private static func normLeet(_ text: String) -> String {
        let folded = text.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        let map: [Character: Character] = ["0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t"]
        return String(folded.map { map[$0] ?? $0 })
    }

    private static func asciiWords(_ s: String) -> [String] {
        s.split(whereSeparator: { !($0.isASCII && ($0.isLetter || $0.isNumber)) }).map(String.init)
    }

    private static func stripBrackets(_ s: String) -> String {
        s.replacingOccurrences(of: "\\([^)]*\\)|\\[[^\\]]*\\]", with: " ", options: .regularExpression)
    }

    private static func isNoisyAlt(_ title: String, _ query: String) -> Bool {
        let t = title.lowercased()
        let q = query.lowercased()
        let bad = [
            "karaoke", "8d audio", "slowed", "nightcore", "reaction", "reacción",
            "instrumental", "sped up", "earrape", "made popular by", "in the style of",
            "originally performed", "tribute", "cover version",
            "remix", "version", "edit", "extended", "radio mix", "club mix"
        ]
        for b in bad where t.contains(b) && !q.contains(b) { return true }
        return false
    }

    private static func songMatchScore(_ query: String, _ title: String, _ artist: String = "") -> (Int, Int) {
        let noise: Set<String> = [
            "official", "audio", "video", "music", "letra", "lyrics", "lyric",
            "version", "unrated", "explicit", "hd", "4k", "topic", "ft", "feat",
            "de", "la", "el", "los", "las", "con", "by", "y", "and", "the", "remix"
        ]
        let qNorm = normLeet(stripBrackets(query))
        let tokens = asciiWords(qNorm).filter { $0.count >= 2 && !noise.contains($0) }
        if tokens.isEmpty { return (0, 0) }
        let titleWords = Set(asciiWords(normLeet(title)))
        let allWords = titleWords.union(asciiWords(normLeet(artist)))
        let titleHits = tokens.filter { titleWords.contains($0) }.count
        let totalHits = tokens.filter { allWords.contains($0) }.count
        return (titleHits, totalHits)
    }

    private func fetchJSONQuick(_ urlString: String, timeout: TimeInterval = 2.5) async -> [String: Any]? {
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = timeout
        req.setValue("Fluidify/1.0", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, _) = try? await session.data(for: req) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private func fetchOembedQuery(videoId: String) async -> String {
        guard let encoded = "https://www.youtube.com/watch?v=\(videoId)".addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let json = await fetchJSONQuick("https://www.youtube.com/oembed?url=\(encoded)&format=json", timeout: 2.0) else { return "" }
        let title = (json["title"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        let author = (json["author_name"] as? String ?? "")
            .replacingOccurrences(of: "(\\s*-\\s*Topic|VEVO)$", with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespaces)
        if author.isEmpty || title.lowercased().contains(author.lowercased()) || title.contains(" - ") { return title }
        return "\(author) \(title)"
    }

    private func resolveAlternative(query: String, excluding videoId: String, targetDuration: Int, hifi: Bool, dataSaving: Bool) async -> StreamInfo? {
        var cleanQ = Self.stripBrackets(query)
        if let r = cleanQ.range(of: "\\b(?:ft\\.?|feat\\.?)\\b.*$", options: [.regularExpression, .caseInsensitive]) {
            cleanQ.removeSubrange(r)
        }
        cleanQ = cleanQ.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanQ.isEmpty { cleanQ = query.trimmingCharacters(in: .whitespacesAndNewlines) }
        if cleanQ.isEmpty { return nil }

        var variants = [cleanQ]
        let leet = Self.normLeet(cleanQ)
        if leet != cleanQ.lowercased() { variants.append(leet) }

        // 1. Versiones Audio / Topic en YouTube Music, puntuadas por título y duración
        var scored: [String: (Int, Int)] = [:]   // id -> (rank, -durDiff)
        for sq in variants.prefix(2) {
            guard let sections = try? await search(query: sq, filter: "songs") else { continue }
            for item in sections.flatMap({ $0.items }).prefix(6) {
                guard item.isPlayable, item.id != videoId, !item.id.hasPrefix("spotify:") else { continue }
                if Self.isNoisyAlt(item.title, query) { continue }
                let (th, tot) = Self.songMatchScore(query, item.title, item.artist.isEmpty ? item.subtitle : item.artist)
                if th < 1 { continue }
                let dur = item.durationSeconds
                if targetDuration > 20, dur > 0, abs(dur - targetDuration) > 55 { continue }
                let diff = (targetDuration > 0 && dur > 0) ? abs(dur - targetDuration) : 0
                let rank = (th * 10 + tot, -diff)
                if let old = scored[item.id], !(rank.0 > old.0 || (rank.0 == old.0 && rank.1 > old.1)) { continue }
                scored[item.id] = rank
            }
        }
        let candidates = scored.sorted { a, b in
            a.value.0 != b.value.0 ? a.value.0 > b.value.0 : a.value.1 > b.value.1
        }.map { $0.key }

        for vid in candidates.prefix(3) {
            let r = await resolveDirect(videoId: vid, attempt: 0, hifi: hifi, dataSaving: dataSaving)
            if let good = r.good { return good }
        }

        // 2. Plataformas abiertas: Archive.org y Audius
        if let arch = await tryArchiveOrg(cleanQ: cleanQ, query: query, targetDuration: targetDuration) { return arch }
        if let aud = await tryAudius(cleanQ: cleanQ, query: query, targetDuration: targetDuration) { return aud }
        return nil
    }

    private func tryArchiveOrg(cleanQ: String, query: String, targetDuration: Int) async -> StreamInfo? {
        var comps = URLComponents(string: "https://archive.org/advancedsearch.php")
        comps?.queryItems = [
            URLQueryItem(name: "q", value: "(\(cleanQ)) AND mediatype:audio"),
            URLQueryItem(name: "output", value: "json"),
            URLQueryItem(name: "rows", value: "6")
        ]
        guard let searchURL = comps?.url?.absoluteString,
              let data = await fetchJSONQuick(searchURL),
              let docs = (data["response"] as? [String: Any])?["docs"] as? [[String: Any]] else { return nil }

        for doc in docs {
            guard let ident = doc["identifier"] as? String else { continue }
            let title = doc["title"] as? String ?? ""
            var creator = ""
            if let c = doc["creator"] as? String { creator = c }
            else if let cs = doc["creator"] as? [String] { creator = cs.joined(separator: ", ") }
            if Self.isNoisyAlt(title, query) { continue }
            let (th, tot) = Self.songMatchScore(query, title, creator)
            if th < 1 || (tot < 2 && query.split(separator: " ").count >= 2) { continue }

            guard let encIdent = ident.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                  let meta = await fetchJSONQuick("https://archive.org/metadata/\(encIdent)"),
                  let files = meta["files"] as? [[String: Any]] else { continue }
            // AVPlayer reproduce mp3/m4a/flac (no ogg)
            guard let file = files.first(where: {
                      let n = ($0["name"] as? String ?? "").lowercased()
                      return n.hasSuffix(".mp3") || n.hasSuffix(".m4a") || n.hasSuffix(".flac")
                  }),
                  let name = file["name"] as? String,
                  let encName = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                  let url = URL(string: "https://archive.org/download/\(encIdent)/\(encName)") else { continue }
            return StreamInfo(url: url, title: title, artist: creator, artistId: nil,
                              durationSeconds: targetDuration,
                              thumbnailUrl: "https://archive.org/services/img/\(encIdent)",
                              httpHeaders: [:])
        }
        return nil
    }

    private func tryAudius(cleanQ: String, query: String, targetDuration: Int) async -> StreamInfo? {
        var comps = URLComponents(string: "https://discoveryprovider.audius.co/v1/tracks/search")
        comps?.queryItems = [URLQueryItem(name: "query", value: cleanQ)]
        guard let searchURL = comps?.url?.absoluteString,
              let data = await fetchJSONQuick(searchURL, timeout: 2.2),
              let tracks = data["data"] as? [[String: Any]] else { return nil }

        for tr in tracks.prefix(5) {
            guard let tid = tr["id"] as? String else { continue }
            let title = tr["title"] as? String ?? ""
            let artist = (tr["user"] as? [String: Any])?["name"] as? String ?? ""
            let dur = tr["duration"] as? Int ?? 0
            if Self.isNoisyAlt(title, query) { continue }
            let (th, _) = Self.songMatchScore(query, title, artist)
            if th < 1 { continue }
            if targetDuration > 20, dur > 0, abs(dur - targetDuration) > 60 { continue }
            guard let url = URL(string: "https://discoveryprovider.audius.co/v1/tracks/\(tid)/stream") else { continue }
            let art = tr["artwork"] as? [String: Any]
            return StreamInfo(url: url, title: title, artist: artist, artistId: nil,
                              durationSeconds: dur,
                              thumbnailUrl: (art?["480x480"] as? String) ?? (art?["150x150"] as? String),
                              httpHeaders: [:])
        }
        return nil
    }

    func getVideoStreamInfo(videoId: String) async throws -> VideoStreamInfo {
        let body: [String: Any] = [
            "context": iosPlayerContext,
            "videoId": videoId,
            "contentCheckOk": true,
            "racyCheckOk": true
        ]
        let json = try await postInnerTube(
            endpoint: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false",
            body: body,
            userAgent: Self.iosUA
        )

        if let streamingData = json["streamingData"] as? [String: Any] {
            if let hls = streamingData["hlsManifestUrl"] as? String, let url = URL(string: hls) {
                return VideoStreamInfo(url: url, width: 1280, height: 720, httpHeaders: [:])
            }
            let formats = (streamingData["formats"] as? [[String: Any]]) ?? []
            for fmt in formats.reversed() {
                if let urlStr = fmt["url"] as? String, let url = URL(string: urlStr) {
                    return VideoStreamInfo(
                        url: url,
                        width: fmt["width"] as? Int ?? 1280,
                        height: fmt["height"] as? Int ?? 720,
                        httpHeaders: [:]
                    )
                }
            }
        }
        throw ExtractorError.noPlayableStream("No hay vídeo disponible para esta pista.")
    }

    private func fetchPlayerStream(videoId: String, client: PlayerClient, hifi: Bool, dataSaving: Bool) async throws -> PickedStream {
        let body: [String: Any] = [
            "context": client.context,
            "videoId": videoId,
            "contentCheckOk": true,
            "racyCheckOk": true
        ]
        let json = try await postInnerTube(
            endpoint: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false",
            body: body,
            userAgent: client.userAgent,
            origin: nil
        )

        if let status = (json["playabilityStatus"] as? [String: Any])?["status"] as? String, status != "OK" {
            throw ExtractorError.noPlayableStream("YouTube (\(client.name)): \(status)")
        }
        guard let streamingData = json["streamingData"] as? [String: Any] else {
            throw ExtractorError.invalidResponse
        }

        let details = json["videoDetails"] as? [String: Any]
        let title = details?["title"] as? String ?? "Sin título"
        let artist = details?["author"] as? String ?? "Artista desconocido"
        let channelId = details?["channelId"] as? String
        let duration = Int(details?["lengthSeconds"] as? String ?? "0") ?? 0
        let thumbs = (details?["thumbnail"] as? [String: Any])?["thumbnails"] as? [[String: Any]]
        let thumbUrl = thumbs?.last?["url"] as? String
        let headers = ["User-Agent": client.userAgent]

        func make(_ urlStr: String, low: Bool) -> PickedStream? {
            guard let url = URL(string: urlStr) else { return nil }
            return PickedStream(
                info: StreamInfo(url: url, title: title, artist: artist, artistId: channelId,
                                 durationSeconds: duration, thumbnailUrl: thumbUrl, httpHeaders: headers),
                lowQuality: low
            )
        }

        // Audio puro AAC/m4a (AVPlayer no reproduce webm/opus). abr ≈ bitrate / 1000
        func abr(_ f: [String: Any]) -> Double {
            let b = (f["averageBitrate"] as? Double) ?? (f["bitrate"] as? Double) ?? Double(f["bitrate"] as? Int ?? 0)
            return b / 1000.0
        }
        let adaptive = (streamingData["adaptiveFormats"] as? [[String: Any]]) ?? []
        let audio = adaptive.filter {
            ($0["mimeType"] as? String)?.contains("audio/mp4") == true && ($0["url"] as? String) != nil
        }
        if !audio.isEmpty {
            let chosen: [String: Any]
            if dataSaving {
                let low = audio.filter { abr($0) > 0 && abr($0) <= 98 }
                chosen = low.max(by: { abr($0) < abr($1) }) ?? audio.min(by: { abr($0) < abr($1) })!
            } else if hifi {
                chosen = audio.max(by: { abr($0) < abr($1) })!
            } else {
                let mid = audio.filter { abr($0) > 0 && abr($0) <= 165 }
                chosen = mid.max(by: { abr($0) < abr($1) }) ?? audio.max(by: { abr($0) < abr($1) })!
            }
            if let urlStr = chosen["url"] as? String, let picked = make(urlStr, low: false) {
                return picked
            }
        }

        if let hls = streamingData["hlsManifestUrl"] as? String, let picked = make(hls, low: false) {
            return picked
        }

        // Muxed (itag 18 = 360p con audio): es el síntoma de puerta de edad -> calidad baja
        let progressive = (streamingData["formats"] as? [[String: Any]]) ?? []
        if let first = progressive.first(where: { ($0["url"] as? String) != nil }),
           let urlStr = first["url"] as? String,
           let picked = make(urlStr, low: true) {
            return picked
        }

        throw ExtractorError.noPlayableStream("Sin formato de audio directo (\(client.name))")
    }

    private func fetchPipedStream(videoId: String) async throws -> StreamInfo {
        let instances = [
            "https://pipedapi.kavin.rocks",
            "https://pipedapi.adminforge.de"
        ]
        for base in instances {
            guard let url = URL(string: "\(base)/streams/\(videoId)") else { continue }
            var req = URLRequest(url: url)
            req.timeoutInterval = 8
            guard let (data, resp) = try? await session.data(for: req),
                  (resp as? HTTPURLResponse)?.statusCode == 200,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }

            let audioStreams = (json["audioStreams"] as? [[String: Any]]) ?? []
            let m4a = audioStreams
                .filter { ($0["mimeType"] as? String)?.contains("mp4") == true && $0["url"] != nil }
                .sorted { ($0["bitrate"] as? Int ?? 0) > ($1["bitrate"] as? Int ?? 0) }
            if let best = m4a.first ?? audioStreams.first,
               let streamStr = best["url"] as? String,
               let streamUrl = URL(string: streamStr) {
                return StreamInfo(
                    url: streamUrl,
                    title: json["title"] as? String ?? "Sin título",
                    artist: json["uploader"] as? String ?? "Artista",
                    artistId: nil,
                    durationSeconds: json["duration"] as? Int ?? 0,
                    thumbnailUrl: json["thumbnailUrl"] as? String,
                    httpHeaders: [:]
                )
            }
        }
        throw ExtractorError.noPlayableStream("Piped fallback failed")
    }

    // MARK: - Browse Artist / Album / Playlist
    func getArtist(browseId: String) async throws -> Artist {
        let cid = browseId.hasPrefix("MPLA") ? String(browseId.dropFirst(4)) : browseId
        let body: [String: Any] = ["context": webRemixContext, "browseId": cid]
        let json = try await postInnerTube(endpoint: "https://music.youtube.com/youtubei/v1/browse?prettyPrint=false", body: body)

        let header = (json["header"] as? [String: Any])?.values.first as? [String: Any] ?? [:]
        let name = extractRunsText(header["title"]) ?? "Artista"
        let thumbs = ((header["thumbnail"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any]
        let imageUrl = (thumbs?["thumbnails"] as? [[String: Any]])?.last?["url"] as? String
        let subCount = extractRunsText(((header["subscriptionButton"] as? [String: Any])?["subscribeButtonRenderer"] as? [String: Any])?["subscriberCountText"])

        var popularTracks: [Track] = []
        var albums: [Album] = []
        var singles: [Album] = []

        let sections = extractBrowseSections(json)
        for sec in sections {
            if let shelf = sec["musicShelfRenderer"] as? [String: Any] {
                let items = (shelf["contents"] as? [[String: Any]]) ?? []
                for item in items {
                    if let parsed = parseMusicResponsiveItem(item, defaultKind: "song"), parsed.isPlayable {
                        popularTracks.append(parsed.toTrack())
                    }
                }
            } else if let carousel = sec["musicCarouselShelfRenderer"] as? [String: Any] {
                let title = (extractRunsText((carousel["header"] as? [String: Any])?["musicCarouselShelfBasicHeaderRenderer"] as? [String: Any]? ?? nil) ?? "").lowercased()
                let contents = (carousel["contents"] as? [[String: Any]]) ?? []
                for item in contents {
                    if let twoRow = item["musicTwoRowItemRenderer"] as? [String: Any] {
                        let itemTitle = extractRunsText(twoRow["title"]) ?? ""
                        let itemBrowseId = (((twoRow["navigationEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any])?["browseId"] as? String) ?? ""
                        let art = extractTwoRowThumb(twoRow)
                        let sub = extractRunsText(twoRow["subtitle"])
                        if title.contains("sencillo") || title.contains("single") || title.contains("ep") {
                            singles.append(Album(id: itemBrowseId, title: itemTitle, artist: name, artworkUrl: art, year: sub, type: .single))
                        } else if !itemBrowseId.isEmpty {
                            albums.append(Album(id: itemBrowseId, title: itemTitle, artist: name, artworkUrl: art, year: sub, type: .album))
                        }
                    }
                }
            }
        }

        return Artist(
            id: cid,
            name: name,
            imageUrl: imageUrl,
            bannerUrl: imageUrl,
            followersCount: subCount,
            popularTracks: popularTracks,
            albums: albums,
            singles: singles
        )
    }

    func getAlbum(browseId: String) async throws -> (Album, [Track]) {
        let body: [String: Any] = ["context": webRemixContext, "browseId": browseId]
        let json = try await postInnerTube(endpoint: "https://music.youtube.com/youtubei/v1/browse?prettyPrint=false", body: body)

        let header = extractResponsiveHeader(json)
        let title = extractRunsText(header["title"]) ?? "Álbum"
        let subtitle = extractRunsText(header["subtitle"]) ?? ""
        let art = extractHeaderThumbnail(header)

        var tracks: [Track] = []
        for sec in extractBrowseSections(json) {
            if let shelf = sec["musicShelfRenderer"] as? [String: Any] {
                let contents = (shelf["contents"] as? [[String: Any]]) ?? []
                for item in contents {
                    if let parsed = parseMusicResponsiveItem(item, defaultKind: "song") {
                        var t = parsed.toTrack()
                        if t.artworkUrl == nil { t.artworkUrl = art }
                        if t.album == nil { t.album = title }
                        tracks.append(t)
                    }
                }
            }
        }

        let album = Album(id: browseId, title: title, artist: subtitle, artworkUrl: art, trackCount: tracks.count)
        return (album, tracks)
    }

    func getPlaylist(playlistId: String) async throws -> (Playlist, [Track]) {
        let bid = playlistId.hasPrefix("VL") ? playlistId : "VL\(playlistId)"
        let body: [String: Any] = ["context": webRemixContext, "browseId": bid]
        let json = try await postInnerTube(endpoint: "https://music.youtube.com/youtubei/v1/browse?prettyPrint=false", body: body)

        let header = extractResponsiveHeader(json)
        let title = extractRunsText(header["title"]) ?? "Playlist"
        let subtitle = extractRunsText(header["subtitle"])
        let art = extractHeaderThumbnail(header)

        var tracks: [Track] = []
        for sec in extractBrowseSections(json) {
            if let shelf = sec["musicPlaylistShelfRenderer"] as? [String: Any] ?? sec["musicShelfRenderer"] as? [String: Any] {
                let contents = (shelf["contents"] as? [[String: Any]]) ?? []
                for item in contents {
                    if let parsed = parseMusicResponsiveItem(item, defaultKind: "song"), parsed.isPlayable {
                        tracks.append(parsed.toTrack())
                    }
                }
            }
        }

        let pl = Playlist(id: playlistId, title: title, subtitle: subtitle, ownerName: subtitle, artworkUrl: art, tracks: tracks)
        return (pl, tracks)
    }

    // MARK: - HTTP & Parsing Helpers
    private func postInnerTube(endpoint: String, body: [String: Any], userAgent: String = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36", origin: String? = "https://music.youtube.com") async throws -> [String: Any] {
        guard let url = URL(string: endpoint) else { throw ExtractorError.invalidResponse }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if let origin { req.setValue(origin, forHTTPHeaderField: "Origin") }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, _) = try await session.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ExtractorError.invalidResponse
        }
        return json
    }

    private func parseSearchSections(_ json: [String: Any]) -> [YtSearchSection] {
        var result: [YtSearchSection] = []
        let tabs = (((json["contents"] as? [String: Any])?["tabbedSearchResultsRenderer"] as? [String: Any])?["tabs"] as? [[String: Any]]) ?? []
        let sectionList = ((((tabs.first?["tabRenderer"] as? [String: Any])?["content"] as? [String: Any])?["sectionListRenderer"] as? [String: Any])?["contents"] as? [[String: Any]]) ?? []

        for sec in sectionList {
            if let card = sec["musicCardShelfRenderer"] as? [String: Any] {
                let title = extractRunsText(card["title"]) ?? ""
                let sub = extractRunsText(card["subtitle"]) ?? ""
                let nav = (card["onTap"] as? [String: Any]) ?? [:]
                let watchId = (nav["watchEndpoint"] as? [String: Any])?["videoId"] as? String
                let browseId = (nav["browseEndpoint"] as? [String: Any])?["browseId"] as? String
                let kind = watchId != nil ? "song" : (browseId?.hasPrefix("UC") == true ? "artist" : "album")
                let thumb = (((card["thumbnail"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any])?["thumbnails"] as? [[String: Any]]
                let item = YtSearchItem(
                    id: watchId ?? browseId ?? UUID().uuidString,
                    kind: kind,
                    title: title,
                    subtitle: sub,
                    thumbnailUrl: thumb?.last?["url"] as? String,
                    artist: sub
                )
                result.append(YtSearchSection(title: "Resultado principal", isTop: true, moreFilter: nil, items: [item]))
            } else if let shelf = sec["musicShelfRenderer"] as? [String: Any] {
                let title = extractRunsText(shelf["title"]) ?? "Resultados"
                let contents = (shelf["contents"] as? [[String: Any]]) ?? []
                let lower = title.lowercased()
                let defaultKind = lower.contains("álbum") || lower.contains("album") ? "album"
                    : lower.contains("artista") || lower.contains("artist") ? "artist"
                    : lower.contains("lista") || lower.contains("playlist") ? "playlist"
                    : lower.contains("vídeo") || lower.contains("video") ? "video"
                    : "song"

                let items = contents.compactMap { parseMusicResponsiveItem($0, defaultKind: defaultKind) }
                if !items.isEmpty {
                    result.append(YtSearchSection(title: title, isTop: false, moreFilter: nil, items: items))
                }
            }
        }
        return result
    }

    private func parseMusicResponsiveItem(_ raw: [String: Any], defaultKind: String) -> YtSearchItem? {
        guard let renderer = raw["musicResponsiveListItemRenderer"] as? [String: Any] else { return nil }
        let flexColumns = (renderer["flexColumns"] as? [[String: Any]]) ?? []
        let title = extractFlexColumnText(flexColumns.first) ?? "Sin título"
        let subtitle = flexColumns.dropFirst().compactMap { extractFlexColumnText($0) }.joined(separator: " • ")

        let thumbArr = (((renderer["thumbnail"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any])?["thumbnails"] as? [[String: Any]]
        let thumb = thumbArr?.last?["url"] as? String

        let playlistItemData = renderer["playlistItemData"] as? [String: Any]
        let videoId = playlistItemData?["videoId"] as? String
            ?? (((renderer["overlay"] as? [String: Any])?["musicItemThumbnailOverlayRenderer"] as? [String: Any])?["content"] as? [String: Any])
                .flatMap { ($0["musicPlayButtonRenderer"] as? [String: Any])?["playNavigationEndpoint"] as? [String: Any] }
                .flatMap { ($0["watchEndpoint"] as? [String: Any])?["videoId"] as? String }

        let browseId = (((renderer["navigationEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any])?["browseId"] as? String)

        let id = videoId ?? browseId ?? UUID().uuidString
        let kind: String
        if videoId != nil {
            kind = defaultKind == "video" ? "video" : "song"
        } else if let browseId {
            if browseId.hasPrefix("UC") { kind = "artist" }
            else if browseId.hasPrefix("MPRE") { kind = "album" }
            else { kind = "playlist" }
        } else {
            kind = defaultKind
        }

        // Extract duration & artist refs from flexColumns[1]
        var durationSec = 0
        var artists: [ArtistRef] = []
        if flexColumns.count > 1,
           let runs = ((flexColumns[1]["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] as? [String: Any])?["runs"] as? [[String: Any]] {
            for r in runs {
                let text = r["text"] as? String ?? ""
                if let ep = ((r["navigationEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any])?["browseId"] as? String,
                   ep.hasPrefix("UC") {
                    artists.append(ArtistRef(name: text, id: ep))
                } else if let secs = parseDuration(text) {
                    durationSec = secs
                }
            }
        }

        let artistDisplay = artists.map(\.name).joined(separator: ", ")
        return YtSearchItem(
            id: id,
            kind: kind,
            title: title,
            subtitle: subtitle,
            thumbnailUrl: thumb,
            artist: artistDisplay.isEmpty ? subtitle : artistDisplay,
            artistId: artists.first?.id,
            artists: artists,
            durationSeconds: durationSec
        )
    }

    private func extractBrowseSections(_ json: [String: Any]) -> [[String: Any]] {
        let contents = json["contents"] as? [String: Any]
        if let single = (((contents?["singleColumnBrowseResultsRenderer"] as? [String: Any])?["tabs"] as? [[String: Any]])?.first?["tabRenderer"] as? [String: Any])?["content"] as? [String: Any],
           let list = (single["sectionListRenderer"] as? [String: Any])?["contents"] as? [[String: Any]] {
            return list
        }
        if let twoCol = contents?["twoColumnBrowseResultsRenderer"] as? [String: Any],
           let sec = ((twoCol["secondaryContents"] as? [String: Any])?["sectionListRenderer"] as? [String: Any])?["contents"] as? [[String: Any]] {
            return sec
        }
        return []
    }

    private func extractResponsiveHeader(_ json: [String: Any]) -> [String: Any] {
        let twoCol = (json["contents"] as? [String: Any])?["twoColumnBrowseResultsRenderer"] as? [String: Any]
        let tabs = (twoCol?["tabs"] as? [[String: Any]]) ?? []
        if let secList = (((tabs.first?["tabRenderer"] as? [String: Any])?["content"] as? [String: Any])?["sectionListRenderer"] as? [String: Any])?["contents"] as? [[String: Any]],
           let header = secList.first?["musicResponsiveHeaderRenderer"] as? [String: Any] {
            return header
        }
        return (json["header"] as? [String: Any])?.values.first as? [String: Any] ?? [:]
    }

    private func extractHeaderThumbnail(_ header: [String: Any]) -> String? {
        let thumbs = (((header["thumbnail"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any])?["thumbnails"] as? [[String: Any]]
        return thumbs?.last?["url"] as? String
    }

    private func extractTwoRowThumb(_ twoRow: [String: Any]) -> String? {
        let thumbs = (((twoRow["thumbnailRenderer"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any])?["thumbnails"] as? [[String: Any]]
        return thumbs?.last?["url"] as? String
    }

    private func extractFlexColumnText(_ col: [String: Any]?) -> String? {
        guard let textObj = (col?["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] else { return nil }
        return extractRunsText(textObj)
    }

    private func extractRunsText(_ obj: Any?) -> String? {
        guard let dict = obj as? [String: Any] else { return nil }
        if let simple = dict["simpleText"] as? String { return simple }
        if let runs = dict["runs"] as? [[String: Any]] {
            return runs.compactMap { $0["text"] as? String }.joined()
        }
        return nil
    }

    private func parseDuration(_ str: String) -> Int? {
        let parts = str.trimmingCharacters(in: .whitespaces).split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 || parts.count == 3 else { return nil }
        if parts.count == 2 { return parts[0] * 60 + parts[1] }
        return parts[0] * 3600 + parts[1] * 60 + parts[2]
    }

    // MARK: - Optional Spotify Metadata Search
    private func searchOptionalSpotify(query: String) async -> [YtSearchItem] {
        let cid = SettingsStore.shared.spotifyClientId.trimmingCharacters(in: .whitespaces)
        let sec = SettingsStore.shared.spotifyClientSecret.trimmingCharacters(in: .whitespaces)
        guard !cid.isEmpty, !sec.isEmpty else { return [] }

        guard let tokenUrl = URL(string: "https://accounts.spotify.com/api/token"),
              let creds = "\(cid):\(sec)".data(using: .utf8)?.base64EncodedString() else { return [] }
        var tokenReq = URLRequest(url: tokenUrl)
        tokenReq.httpMethod = "POST"
        tokenReq.setValue("Basic \(creds)", forHTTPHeaderField: "Authorization")
        tokenReq.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        tokenReq.httpBody = "grant_type=client_credentials".data(using: .utf8)

        guard let (tokenData, _) = try? await session.data(for: tokenReq),
              let tokenJson = try? JSONSerialization.jsonObject(with: tokenData) as? [String: Any],
              let accessToken = tokenJson["access_token"] as? String,
              let encodedQ = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let searchUrl = URL(string: "https://api.spotify.com/v1/search?q=\(encodedQ)&type=track&limit=8") else {
            return []
        }

        var searchReq = URLRequest(url: searchUrl)
        searchReq.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        guard let (sData, _) = try? await session.data(for: searchReq),
              let sJson = try? JSONSerialization.jsonObject(with: sData) as? [String: Any],
              let items = (sJson["tracks"] as? [String: Any])?["items"] as? [[String: Any]] else {
            return []
        }

        return items.compactMap { t in
            guard let id = t["id"] as? String, let name = t["name"] as? String else { return nil }
            let artistsArr = (t["artists"] as? [[String: Any]]) ?? []
            let artistRefs = artistsArr.compactMap { a -> ArtistRef? in
                guard let n = a["name"] as? String else { return nil }
                let aid = (a["id"] as? String).map { "spotify:\($0)" }
                return ArtistRef(name: n, id: aid)
            }
            let artistStr = artistRefs.map(\.name).joined(separator: ", ")
            let albumImages = ((t["album"] as? [String: Any])?["images"] as? [[String: Any]]) ?? []
            let thumb = albumImages.first?["url"] as? String
            let dur = (t["duration_ms"] as? Int ?? 0) / 1000
            return YtSearchItem(
                id: "spotify:\(id)",
                kind: "song",
                title: name,
                subtitle: "Spotify • \(artistStr)",
                thumbnailUrl: thumb,
                artist: artistStr,
                artistId: artistRefs.first?.id,
                artists: artistRefs,
                durationSeconds: dur
            )
        }
    }
}
