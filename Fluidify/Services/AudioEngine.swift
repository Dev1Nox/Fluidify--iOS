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

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var sleepTimer: Timer?
    private let db = LocalDatabase.shared

    private init() {
        configureAudioSession()
        configureRemoteCommands()
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            print("AVAudioSession error: \(error)")
        }
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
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
        guard player != nil else {
            if state.currentTrack != nil { loadAndPlayCurrent() }
            return
        }
        player?.play()
        player?.rate = state.playbackSpeed
        state.isPlaying = true
        updateNowPlayingInfo()
        syncWidget()
    }

    func next() {
        guard !state.queue.isEmpty else { return }
        if state.repeatMode == .one {
            seek(to: 0)
            resume()
            return
        }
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
        let cmTime = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        player?.seek(to: cmTime)
        state.positionSeconds = seconds
        updateNowPlayingInfo()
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
    private func loadAndPlayCurrent() {
        guard state.currentIndex >= 0, state.currentIndex < state.queue.count else { return }
        let track = state.queue[state.currentIndex]
        state.currentTrack = track
        state.positionSeconds = 0
        state.durationSeconds = Double(track.durationSeconds)
        state.isBuffering = true
        state.isVideoMode = false
        state.videoStreamURL = nil
        state.errorMessage = nil

        cleanupPlayerObservers()

        Task { @MainActor in
            // 1. Check offline download first
            if let localURL = db.localFileURL(for: track.id) {
                startAVPlayer(with: localURL, headers: [:], track: track)
                return
            }

            // 2. Resolve videoId (if Spotify-only track, search on YT Music first)
            var videoId = track.effectiveVideoId
            if videoId == nil {
                if let sections = try? await YouTubeMusicExtractor.shared.search(query: "\(track.title) \(track.artist)", filter: "songs"),
                   let first = sections.flatMap(\.items).first(where: { $0.isPlayable }) {
                    videoId = first.id
                }
            }

            guard let resolvedId = videoId else {
                state.isBuffering = false
                state.errorMessage = "No se encontró fuente reproducible para \(track.title)."
                return
            }

            do {
                let stream = try await YouTubeMusicExtractor.shared.getStreamInfo(videoId: resolvedId)
                if state.currentTrack?.id == track.id {
                    if stream.durationSeconds > 0 {
                        state.durationSeconds = Double(stream.durationSeconds)
                    }
                    startAVPlayer(with: stream.url, headers: stream.httpHeaders, track: track)
                    db.recordPlay(track)
                    if SettingsStore.shared.autoDownloadEnabled {
                        Task { await downloadTrack(track) }
                    }
                }
            } catch {
                state.isBuffering = false
                state.errorMessage = error.localizedDescription
            }
        }
    }

    private func startAVPlayer(with url: URL, headers: [String: String], track: Track) {
        let asset: AVURLAsset
        if headers.isEmpty {
            asset = AVURLAsset(url: url)
        } else {
            asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        }
        let item = AVPlayerItem(asset: asset)
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.automaticallyWaitsToMinimizeStalling = true
        self.player = newPlayer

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
            if newPlayer.timeControlStatus == .playing {
                self.state.isBuffering = false
            }
            self.syncWidget()
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            self?.next()
        }

        newPlayer.play()
        newPlayer.rate = state.playbackSpeed
        state.isPlaying = true
        state.isBuffering = false
        updateNowPlayingInfo()
        syncWidget()
    }

    private func cleanupPlayerObservers() {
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
            let stream = try await YouTubeMusicExtractor.shared.getStreamInfo(videoId: videoId)
            var req = URLRequest(url: stream.url)
            for (k, v) in stream.httpHeaders { req.setValue(v, forHTTPHeaderField: k) }
            let (tmpURL, _) = try await URLSession.shared.download(for: req)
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
            MPNowPlayingInfoPropertyPlaybackRate: state.isPlaying ? state.playbackSpeed : 0.0
        ]
        if let album = track.album {
            info[MPMediaItemPropertyAlbumTitle] = album
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info

        if let artStr = track.artworkUrl, let artURL = URL(string: artStr) {
            Task {
                if let (data, _) = try? await URLSession.shared.data(from: artURL),
                   let image = UIImage(data: data) {
                    let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
                    await MainActor.run {
                        var current = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
                        current[MPMediaItemPropertyArtwork] = artwork
                        MPNowPlayingInfoCenter.default().nowPlayingInfo = current
                    }
                }
            }
        }
    }

    private func syncWidget() {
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
