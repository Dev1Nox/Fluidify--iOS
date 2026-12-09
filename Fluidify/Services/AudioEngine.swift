import Foundation
import AVFoundation
import MediaPlayer
import Observation
import UIKit

@Observable
final class AudioEngine {
    static let shared = AudioEngine()

    var state = PlaybackState()
    var sleepTimerRemainingSeconds: Int? = nil

    @ObservationIgnored private var player: AVPlayer?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var itemStatusObs: NSKeyValueObservation?
    @ObservationIgnored private var timeControlObs: NSKeyValueObservation?
    @ObservationIgnored private var sleepTimer: Timer?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var loadToken = UUID()
    @ObservationIgnored private var itemRetry = 0
    @ObservationIgnored private var consecutiveFailures = 0
    @ObservationIgnored private var wasPlayingBeforeInterruption = false
    @ObservationIgnored private var lastWidgetSync = Date.distantPast
    @ObservationIgnored private var artworkCache: (url: String, artwork: MPMediaItemArtwork)?
    private let db = LocalDatabase.shared

    private init() {
        configureAudioSession()
        configureRemoteCommands()
        observeSystemNotifications()
    }

    // MARK: - Session & system events
    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            print("AVAudioSession error: \(error)")
        }
    }

    private func activateSession() {
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func observeSystemNotifications() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self,
                  let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            switch type {
            case .began:
                self.wasPlayingBeforeInterruption = self.state.isPlaying
                self.state.isPlaying = false
                self.updateNowPlayingInfo()
            case .ended:
                let optRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                let options = AVAudioSession.InterruptionOptions(rawValue: optRaw)
                if options.contains(.shouldResume), self.wasPlayingBeforeInterruption {
                    self.resume()
                }
                self.wasPlayingBeforeInterruption = false
            @unknown default:
                break
            }
        }

        NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self,
                  let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
            if reason == .oldDeviceUnavailable, self.state.isPlaying {
                self.pause()
            }
        }
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        let commands: [MPRemoteCommand] = [
            center.playCommand, center.pauseCommand, center.togglePlayPauseCommand,
            center.nextTrackCommand, center.previousTrackCommand, center.changePlaybackPositionCommand
        ]
        commands.forEach { $0.isEnabled = true }

        center.playCommand.addTarget { [weak self] _ in
            self?.resume()
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            self?.pause()
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.togglePlayPause()
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            self?.next()
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            self?.previous()
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seek(to: posEvent.positionTime)
            return .success
        }
    }

    // MARK: - Queue & Playback
    func playQueue(_ tracks: [Track], startIndex: Int = 0) {
        guard !tracks.isEmpty, startIndex >= 0, startIndex < tracks.count else { return }
        consecutiveFailures = 0
        state.originalQueue = tracks
        if state.shuffleEnabled {
            let current = tracks[startIndex]
            var rest = tracks
            rest.remove(at: startIndex)
            rest.shuffle()
            state.queue = [current] + rest
            state.currentIndex = 0
        } else {
            state.queue = tracks
            state.currentIndex = startIndex
        }
        loadAndPlayCurrent()
    }

    func playTrack(_ track: Track) {
        playQueue([track], startIndex: 0)
    }

    func addToQueue(_ track: Track) {
        if state.queue.isEmpty {
            playTrack(track)
        } else {
            state.queue.append(track)
            state.originalQueue.append(track)
        }
    }

    func playNext(_ track: Track) {
        if state.queue.isEmpty {
            playTrack(track)
        } else {
            let insertIdx = min(state.currentIndex + 1, state.queue.count)
            state.queue.insert(track, at: insertIdx)
            state.originalQueue.append(track)
        }
    }

    func togglePlayPause() {
        if state.isPlaying { pause() } else { resume() }
    }

    func pause() {
        player?.pause()
        state.isPlaying = false
        updateNowPlayingInfo()
        syncWidget()
    }

    func resume() {
        activateSession()
        guard let player, player.currentItem?.status != .failed else {
            if state.currentTrack != nil { loadAndPlayCurrent() }
            return
        }
        player.defaultRate = state.playbackSpeed
        player.play()
        state.isPlaying = true
        updateNowPlayingInfo()
        syncWidget()
    }

    func next() {
        guard !state.queue.isEmpty else { return }
        if state.repeatMode == .one, player != nil {
            seek(to: 0)
            resume()
            return
        }
        consecutiveFailures = 0
        let nextIdx = state.currentIndex + 1
        if nextIdx < state.queue.count {
            state.currentIndex = nextIdx
            loadAndPlayCurrent()
        } else if state.repeatMode == .all {
            state.currentIndex = 0
            loadAndPlayCurrent()
        } else {
            pause()
            seek(to: 0)
        }
    }

    func previous() {
        if state.positionSeconds > 4 {
            seek(to: 0)
            return
        }
        guard !state.queue.isEmpty else { return }
        consecutiveFailures = 0
        let prevIdx = state.currentIndex - 1
        if prevIdx >= 0 {
            state.currentIndex = prevIdx
            loadAndPlayCurrent()
        } else if state.repeatMode == .all {
            state.currentIndex = state.queue.count - 1
            loadAndPlayCurrent()
        } else {
            seek(to: 0)
        }
    }

    func seek(to seconds: Double) {
        let target = max(0, seconds)
        let cmTime = CMTime(seconds: target, preferredTimescale: 600)
        state.positionSeconds = target
        player?.seek(to: cmTime) { [weak self] _ in
            DispatchQueue.main.async { self?.updateNowPlayingInfo() }
        }
    }

    func toggleShuffle() {
        state.shuffleEnabled.toggle()
        guard let current = state.currentTrack else { return }
        if state.shuffleEnabled {
            var rest = state.originalQueue.filter { $0.id != current.id }
            rest.shuffle()
            state.queue = [current] + rest
            state.currentIndex = 0
        } else {
            state.queue = state.originalQueue
            state.currentIndex = state.queue.firstIndex(where: { $0.id == current.id }) ?? 0
        }
    }

    func cycleRepeat() {
        state.repeatMode = state.repeatMode.next
    }

    func setPlaybackSpeed(_ speed: Float) {
        state.playbackSpeed = speed
        SettingsStore.shared.playbackSpeed = speed
        player?.defaultRate = speed
        if state.isPlaying {
            player?.rate = speed
        }
        updateNowPlayingInfo()
    }

    func toggleVideoMode() {
        guard let track = state.currentTrack, let videoId = track.effectiveVideoId else { return }
        if state.isVideoMode {
            state.isVideoMode = false
            state.videoStreamURL = nil
            return
        }
        state.isVideoLoading = true
        Task { @MainActor in
            defer { state.isVideoLoading = false }
            if let vInfo = try? await YouTubeMusicExtractor.shared.getVideoStreamInfo(videoId: videoId) {
                state.videoStreamURL = vInfo.url
                state.isVideoMode = true
            }
        }
    }

    func startSleepTimer(minutes: Int) {
        sleepTimer?.invalidate()
        guard minutes > 0 else {
            sleepTimerRemainingSeconds = nil
            return
        }
        sleepTimerRemainingSeconds = minutes * 60
        sleepTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            if let rem = self.sleepTimerRemainingSeconds {
                if rem <= 1 {
                    self.sleepTimer?.invalidate()
                    self.sleepTimerRemainingSeconds = nil
                    self.pause()
                } else {
                    self.sleepTimerRemainingSeconds = rem - 1
                }
            }
        }
    }

    // MARK: - Loading & Streaming
    private func loadAndPlayCurrent(retry: Int = 0) {
        guard state.currentIndex >= 0, state.currentIndex < state.queue.count else { return }
        let track = state.queue[state.currentIndex]
        state.currentTrack = track
        state.positionSeconds = 0
        state.durationSeconds = Double(track.durationSeconds)
        state.isBuffering = true
        state.isVideoMode = false
        state.videoStreamURL = nil
        state.errorMessage = nil
        itemRetry = retry

        cleanupPlayerObservers()
        loadTask?.cancel()
        let token = UUID()
        loadToken = token

        loadTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.resolveAndPlay(track: track, token: token, retry: retry)
        }
    }

    @MainActor
    private func resolveAndPlay(track: Track, token: UUID, retry: Int) async {
        // 1. Archivo descargado
        if let localURL = db.localFileURL(for: track.id) {
            guard token == loadToken else { return }
            startAVPlayer(with: localURL, headers: [:], track: track, videoId: nil)
            return
        }

        // 2. Resolver videoId (pista solo de Spotify → buscar en YT Music)
        var videoId = track.effectiveVideoId
        if videoId == nil {
            if let sections = try? await YouTubeMusicExtractor.shared.search(query: "\(track.title) \(track.artist)", filter: "songs"),
               let first = sections.flatMap(\.items).first(where: { $0.isPlayable && !$0.id.hasPrefix("spotify:") }) {
                videoId = first.id
            }
        }
        guard token == loadToken, !Task.isCancelled else { return }

        guard let resolvedId = videoId else {
            handleLoadFailure("No se encontró fuente reproducible para \(track.title).")
            return
        }

        // 3. Resolver stream
        let settings = SettingsStore.shared
        do {
            let stream = try await YouTubeMusicExtractor.shared.getStreamInfo(
                videoId: resolvedId,
                attempt: retry,
                fallbackQuery: "\(track.title) \(track.artist)",
                targetDuration: track.durationSeconds,
                hifi: settings.hifiEnabled,
                dataSaving: settings.dataSaving
            )
            guard token == loadToken, !Task.isCancelled else { return }
            if stream.durationSeconds > 0 {
                state.durationSeconds = Double(stream.durationSeconds)
            }
            startAVPlayer(with: stream.url, headers: stream.httpHeaders, track: track, videoId: resolvedId)
            if retry == 0 {
                db.recordPlay(track)
                if settings.autoDownloadEnabled {
                    Task { await downloadTrack(track) }
                }
            }
            prefetchNext()
        } catch {
            guard token == loadToken else { return }
            handleLoadFailure(error.localizedDescription)
        }
    }

    private func startAVPlayer(with url: URL, headers: [String: String], track: Track, videoId: String?) {
        activateSession()

        let asset: AVURLAsset
        if headers.isEmpty {
            asset = AVURLAsset(url: url)
        } else {
            asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        }
        let item = AVPlayerItem(asset: asset)
        item.audioTimePitchAlgorithm = .timeDomain
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.automaticallyWaitsToMinimizeStalling = true
        newPlayer.defaultRate = state.playbackSpeed
        self.player = newPlayer

        // Error de reproducción (403, URL caducada, etc.) → reintentar con otro cliente
        itemStatusObs = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
            DispatchQueue.main.async {
                guard let self, self.player?.currentItem === observed else { return }
                if observed.status == .failed {
                    self.handlePlaybackItemFailure(videoId: videoId)
                }
            }
        }

        timeControlObs = newPlayer.observe(\.timeControlStatus, options: [.new]) { [weak self] observed, _ in
            DispatchQueue.main.async {
                guard let self, self.player === observed else { return }
                switch observed.timeControlStatus {
                case .playing:
                    self.state.isBuffering = false
                    self.state.isPlaying = true
                    self.consecutiveFailures = 0
                case .waitingToPlayAtSpecifiedRate:
                    self.state.isBuffering = true
                case .paused:
                    if self.state.isPlaying && !self.state.isBuffering {
                        self.state.isPlaying = false
                        self.updateNowPlayingInfo()
                    }
                @unknown default:
                    break
                }
            }
        }

        timeObserver = newPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            guard let self else { return }
            let sec = CMTimeGetSeconds(time)
            if sec.isFinite {
                self.state.positionSeconds = sec
            }
            if let dur = newPlayer.currentItem?.duration {
                let durSec = CMTimeGetSeconds(dur)
                if durSec.isFinite && durSec > 0 {
                    self.state.durationSeconds = durSec
                }
            }
            if Date().timeIntervalSince(self.lastWidgetSync) > 20 {
                self.syncWidget()
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            self?.next()
        }

        newPlayer.play()
        state.isPlaying = true
        updateNowPlayingInfo()
        syncWidget()
    }

    private func handlePlaybackItemFailure(videoId: String?) {
        guard let videoId else {
            handleLoadFailure("No se pudo reproducir el archivo descargado.")
            return
        }
        if itemRetry < 2 {
            let nextRetry = itemRetry + 1
            Task { await YouTubeMusicExtractor.shared.invalidateCache(videoId: videoId) }
            loadAndPlayCurrent(retry: nextRetry)
        } else {
            handleLoadFailure("No se pudo reproducir esta canción.")
        }
    }

    private func handleLoadFailure(_ message: String) {
        state.isBuffering = false
        state.isPlaying = false
        state.errorMessage = message
        updateNowPlayingInfo()
        consecutiveFailures += 1
        guard consecutiveFailures < 3, state.currentIndex + 1 < state.queue.count else { return }
        let token = loadToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, token == self.loadToken else { return }
            self.state.currentIndex += 1
            self.loadAndPlayCurrent()
        }
    }

    private func prefetchNext() {
        let nextIdx = state.currentIndex + 1
        guard nextIdx < state.queue.count else { return }
        let nextTrack = state.queue[nextIdx]
        guard db.localFileURL(for: nextTrack.id) == nil,
              let vid = nextTrack.effectiveVideoId else { return }
        let settings = SettingsStore.shared
        let hifi = settings.hifiEnabled
        let saving = settings.dataSaving
        Task.detached(priority: .utility) {
            await YouTubeMusicExtractor.shared.prefetch(videoId: vid, hifi: hifi, dataSaving: saving)
        }
    }

    private func cleanupPlayerObservers() {
        itemStatusObs?.invalidate()
        itemStatusObs = nil
        timeControlObs?.invalidate()
        timeControlObs = nil
        if let obs = timeObserver {
            player?.removeTimeObserver(obs)
            timeObserver = nil
        }
        if let endObs = endObserver {
            NotificationCenter.default.removeObserver(endObs)
            endObserver = nil
        }
        player?.pause()
    }

    // MARK: - Downloads
    func downloadTrack(_ track: Track) async {
        guard db.localFileURL(for: track.id) == nil,
              let videoId = track.effectiveVideoId else { return }
        do {
            let settings = SettingsStore.shared
            let stream = try await YouTubeMusicExtractor.shared.getStreamInfo(
                videoId: videoId,
                fallbackQuery: "\(track.title) \(track.artist)",
                targetDuration: track.durationSeconds,
                hifi: settings.hifiEnabled,
                dataSaving: settings.dataSaving
            )
            let urlString = stream.url.absoluteString
            // No se puede guardar un manifiesto HLS como si fuera un m4a
            if urlString.contains(".m3u8") || urlString.contains("/manifest/") { return }

            var req = URLRequest(url: stream.url)
            for (k, v) in stream.httpHeaders { req.setValue(v, forHTTPHeaderField: k) }
            let (tmpURL, response) = try await URLSession.shared.download(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                try? FileManager.default.removeItem(at: tmpURL)
                return
            }
            let dest = db.downloadsDir.appendingPathComponent("\(track.id).m4a")
            if FileManager.default.fileExists(atPath: dest.path) {
                try? FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.moveItem(at: tmpURL, to: dest)
            await MainActor.run {
                db.registerDownload(track, localPath: dest.path)
            }
        } catch {
            print("Download failed: \(error)")
        }
    }

    // MARK: - Now Playing & Widget
    private func updateNowPlayingInfo() {
        guard let track = state.currentTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyPlaybackDuration: state.durationSeconds,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: state.positionSeconds,
            MPNowPlayingInfoPropertyPlaybackRate: state.isPlaying ? Double(state.playbackSpeed) : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: Double(state.playbackSpeed)
        ]
        if let album = track.album {
            info[MPMediaItemPropertyAlbumTitle] = album
        }
        if let cached = artworkCache, cached.url == track.artworkUrl {
            info[MPMediaItemPropertyArtwork] = cached.artwork
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info

        guard let artStr = track.artworkUrl,
              artworkCache?.url != artStr,
              let artURL = URL(string: artStr) else { return }
        let trackId = track.id
        Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: artURL),
                  let image = UIImage(data: data) else { return }
            let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            await MainActor.run {
                guard let self, self.state.currentTrack?.id == trackId else { return }
                self.artworkCache = (artStr, artwork)
                var current = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
                current[MPMediaItemPropertyArtwork] = artwork
                MPNowPlayingInfoCenter.default().nowPlayingInfo = current
            }
        }
    }

    private func syncWidget() {
        lastWidgetSync = Date()
        let progress = state.durationSeconds > 0 ? state.positionSeconds / state.durationSeconds : 0
        let isFav = state.currentTrack.map { db.isFavorite($0.id) } ?? false
        WidgetBridge.update(
            track: state.currentTrack,
            isPlaying: state.isPlaying,
            isFavorite: isFav,
            progress: progress
        )
    }
}
