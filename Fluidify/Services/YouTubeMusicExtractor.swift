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

    // MARK: - InnerTube Contexts
    private static let iosUA = "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)"
    private static let vrUA = "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip"
    private static let tvUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"

    private struct PlayerClient {
        let name: String
        let context: [String: Any]
        let userAgent: String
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

    private var iosPlayerContext: [String: Any] {
        [
            "client": [
                "clientName": "IOS",
                "clientVersion": "20.10.4",
                "deviceMake": "Apple",
                "deviceModel": "iPhone16,2",
                "osName": "iPhone",
                "osVersion": "18.3.2.22D82",
                "hl": "es",
                "gl": "ES"
            ]
        ]
    }

    private var androidVRContext: [String: Any] {
        [
            "client": [
                "clientName": "ANDROID_VR",
                "clientVersion": "1.65.10",
                "deviceMake": "Oculus",
                "deviceModel": "Quest 3",
                "androidSdkVersion": 32,
                "osName": "Android",
                "osVersion": "12L",
                "hl": "es",
                "gl": "ES"
            ]
        ]
    }

    private var tvEmbeddedContext: [String: Any] {
        [
            "client": [
                "clientName": "TVHTML5_SIMPLY_EMBEDDED_PLAYER",
                "clientVersion": "2.0",
                "hl": "es",
                "gl": "ES"
            ],
            "thirdParty": ["embedUrl": "https://www.youtube.com/"]
        ]
    }

    /// Orden de prueba de clientes. `attempt` rota el primero para reintentos tras un 403.
    private var playerClients: [PlayerClient] {
        [
            PlayerClient(name: "IOS", context: iosPlayerContext, userAgent: Self.iosUA),
            PlayerClient(name: "ANDROID_VR", context: androidVRContext, userAgent: Self.vrUA),
            PlayerClient(name: "TV_EMBEDDED", context: tvEmbeddedContext, userAgent: Self.tvUA)
        ]
    }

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
        hifi: Bool = true,
        dataSaving: Bool = false
    ) async throws -> StreamInfo {
        let cacheKey = "\(videoId)|\(hifi)|\(dataSaving)"
        if attempt == 0, let cached = streamCache[cacheKey], cached.expiresAt > Date() {
            return cached.info
        }

        let clients = playerClients
        for offset in 0..<clients.count {
            let client = clients[(attempt + offset) % clients.count]
            if let info = try? await fetchPlayerStream(videoId: videoId, client: client, hifi: hifi, dataSaving: dataSaving) {
                streamCache[cacheKey] = CachedStream(info: info, expiresAt: Date().addingTimeInterval(streamTTL))
                return info
            }
        }

        if let info = try? await fetchPipedStream(videoId: videoId) {
            streamCache[cacheKey] = CachedStream(info: info, expiresAt: Date().addingTimeInterval(streamTTL))
            return info
        }

        let query = fallbackQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty,
           let alt = await resolveAlternative(query: query, excluding: videoId, hifi: hifi, dataSaving: dataSaving) {
            return alt
        }

        throw ExtractorError.noPlayableStream("No se pudo resolver el audio de esta canción.")
    }

    /// Busca otra versión reproducible (Topic / audio oficial) cuando el vídeo original está bloqueado.
    private func resolveAlternative(query: String, excluding videoId: String, hifi: Bool, dataSaving: Bool) async -> StreamInfo? {
        guard let sections = try? await search(query: query, filter: "songs") else { return nil }
        let candidates = sections
            .flatMap { $0.items }
            .filter { $0.isPlayable && $0.id != videoId && !$0.id.hasPrefix("spotify:") }
            .prefix(3)
        for item in candidates {
            let clients = playerClients
            for client in clients {
                if let info = try? await fetchPlayerStream(videoId: item.id, client: client, hifi: hifi, dataSaving: dataSaving) {
                    return info
                }
            }
        }
        return nil
    }

    /// Calienta la caché con la URL de la siguiente canción para que el cambio sea inmediato.
    func prefetch(videoId: String, hifi: Bool = true, dataSaving: Bool = false) async {
        _ = try? await getStreamInfo(videoId: videoId, hifi: hifi, dataSaving: dataSaving)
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

    private func fetchPlayerStream(videoId: String, client: PlayerClient, hifi: Bool, dataSaving: Bool) async throws -> StreamInfo {
        let body: [String: Any] = [
            "context": client.context,
            "videoId": videoId,
            "contentCheckOk": true,
            "racyCheckOk": true
        ]
        let json = try await postInnerTube(
            endpoint: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false",
            body: body,
            userAgent: client.userAgent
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

        func makeInfo(_ url: URL) -> StreamInfo {
            StreamInfo(url: url, title: title, artist: artist, artistId: channelId,
                       durationSeconds: duration, thumbnailUrl: thumbUrl, httpHeaders: headers)
        }

        // AVPlayer solo reproduce AAC/m4a (audio/mp4); webm/opus no.
        let adaptive = (streamingData["adaptiveFormats"] as? [[String: Any]]) ?? []
        let audioFormats = adaptive
            .filter { ($0["mimeType"] as? String)?.contains("audio/mp4") == true && $0["url"] != nil }
            .sorted { ($0["bitrate"] as? Int ?? 0) > ($1["bitrate"] as? Int ?? 0) }

        if !audioFormats.isEmpty {
            let chosen: [String: Any]
            if dataSaving {
                chosen = audioFormats.last(where: { ($0["bitrate"] as? Int ?? 0) >= 40_000 }) ?? audioFormats.last!
            } else if hifi {
                chosen = audioFormats.first!
            } else {
                chosen = audioFormats.first(where: { ($0["bitrate"] as? Int ?? 0) <= 140_000 }) ?? audioFormats.last!
            }
            if let urlStr = chosen["url"] as? String, let url = URL(string: urlStr) {
                return makeInfo(url)
            }
        }

        if let hls = streamingData["hlsManifestUrl"] as? String, let url = URL(string: hls) {
            return makeInfo(url)
        }

        let progressive = (streamingData["formats"] as? [[String: Any]]) ?? []
        if let first = progressive.first(where: { $0["url"] != nil }),
           let urlStr = first["url"] as? String,
           let url = URL(string: urlStr) {
            return makeInfo(url)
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
    private func postInnerTube(endpoint: String, body: [String: Any], userAgent: String = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36") async throws -> [String: Any] {
        guard let url = URL(string: endpoint) else { throw ExtractorError.invalidResponse }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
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
