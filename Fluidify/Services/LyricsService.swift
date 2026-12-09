import Foundation

struct LrclibResponse: Codable {
    let id: Int64
    let trackName: String?
    let artistName: String?
    let syncedLyrics: String?
    let plainLyrics: String?
    let instrumental: Bool?
    let duration: Float?
}

actor LyricsService {
    static let shared = LyricsService()

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 10
        return URLSession(configuration: cfg)
    }()

    private var cache: [String: [LyricLine]] = [:]

    func fetchLyrics(for track: Track) async -> [LyricLine] {
        if let cached = cache[track.id] { return cached }

        let cleanTitle = cleanQuery(track.title)
        let cleanArtist = cleanQuery(track.artist)

        // 1. Exact match via lrclib.net/api/get
        if var comps = URLComponents(string: "https://lrclib.net/api/get") {
            comps.queryItems = [
                URLQueryItem(name: "track_name", value: cleanTitle),
                URLQueryItem(name: "artist_name", value: cleanArtist),
                URLQueryItem(name: "duration", value: String(max(track.durationSeconds, 1)))
            ]
            if let url = comps.url, let lines = await requestAndParse(url: url), !lines.isEmpty {
                cache[track.id] = lines
                return lines
            }
        }

        // 2. Fallback search via lrclib.net/api/search
        if var comps = URLComponents(string: "https://lrclib.net/api/search") {
            comps.queryItems = [URLQueryItem(name: "q", value: "\(cleanTitle) \(cleanArtist)")]
            if let url = comps.url {
                var req = URLRequest(url: url)
                req.setValue("Fluidify/1.0.0 (com.dev1nox.fluidify)", forHTTPHeaderField: "User-Agent")
                if let (data, _) = try? await session.data(for: req),
                   let results = try? JSONDecoder().decode([LrclibResponse].self, from: data),
                   let best = results.first(where: { $0.syncedLyrics != nil }) ?? results.first {
                    let lines = parseResponse(best)
                    if !lines.isEmpty {
                        cache[track.id] = lines
                        return lines
                    }
                }
            }
        }

        return []
    }

    func translate(lines: [LyricLine], targetLang: String = "es") async -> [LyricLine] {
        guard !lines.isEmpty else { return lines }
        let joined = lines.map(\.text).joined(separator: "\n")
        guard var comps = URLComponents(string: "https://translate.googleapis.com/translate_a/single") else { return lines }
        comps.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: targetLang),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: joined)
        ]
        guard let url = comps.url,
              let (data, _) = try? await session.data(from: url),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [Any],
              let sentences = arr.first as? [[Any]] else {
            return lines
        }

        let translatedFull = sentences.compactMap { $0.first as? String }.joined()
        let split = translatedFull.components(separatedBy: "\n")
        return lines.enumerated().map { idx, line in
            var copy = line
            if idx < split.count {
                copy.translatedText = split[idx]
            }
            return copy
        }
    }

    private func requestAndParse(url: URL) async -> [LyricLine]? {
        var req = URLRequest(url: url)
        req.setValue("Fluidify/1.0.0 (com.dev1nox.fluidify)", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await session.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let item = try? JSONDecoder().decode(LrclibResponse.self, from: data) else {
            return nil
        }
        return parseResponse(item)
    }

    private func parseResponse(_ res: LrclibResponse) -> [LyricLine] {
        if let synced = res.syncedLyrics, !synced.isEmpty {
            return parseLRC(synced)
        }
        if let plain = res.plainLyrics, !plain.isEmpty {
            return plain.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .enumerated()
                .map { idx, text in
                    LyricLine(timeMillis: Int64(idx * 3500), text: text)
                }
        }
        return []
    }

    private func parseLRC(_ lrc: String) -> [LyricLine] {
        let pattern = #"\[(\d{2}):(\d{2})\.(\d{2,3})\](.*)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        var result: [LyricLine] = []

        for rawLine in lrc.components(separatedBy: .newlines) {
            let ns = rawLine as NSString
            let matches = regex.matches(in: rawLine, range: NSRange(location: 0, length: ns.length))
            for m in matches {
                guard m.numberOfRanges >= 5 else { continue }
                let min = Int64(ns.substring(with: m.range(at: 1))) ?? 0
                let sec = Int64(ns.substring(with: m.range(at: 2))) ?? 0
                let fracStr = ns.substring(with: m.range(at: 3))
                let fracMs = Int64(fracStr) ?? 0
                let ms = fracStr.count == 2 ? fracMs * 10 : fracMs
                let totalMs = (min * 60 + sec) * 1000 + ms
                let text = ns.substring(with: m.range(at: 4)).trimmingCharacters(in: .whitespaces)
                if !text.isEmpty {
                    result.append(LyricLine(timeMillis: totalMs, text: text))
                }
            }
        }

        result.sort { $0.timeMillis < $1.timeMillis }
        for i in 0..<result.count {
            if i + 1 < result.count {
                result[i].endMillis = result[i + 1].timeMillis
            }
        }
        return result
    }

    private func cleanQuery(_ raw: String) -> String {
        raw.replacingOccurrences(of: #"\s*[\(\[].*?[\)\]]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
