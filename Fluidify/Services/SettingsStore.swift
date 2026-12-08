import Foundation
import Observation

@Observable
final class SettingsStore {
    static let shared = SettingsStore()

    private let defaults = UserDefaults.standard

    var designMode: DesignModeValue {
        didSet {
            defaults.set(designMode.rawValue, forKey: "design_mode")
            DesignThemeManager.shared.current = designMode
        }
    }

    var themeVariant: ThemeVariant {
        didSet {
            defaults.set(themeVariant.rawValue, forKey: "theme_variant")
            DesignThemeManager.shared.variant = themeVariant
        }
    }

    var bgTheme: BackgroundTheme {
        didSet {
            defaults.set(bgTheme.rawValue, forKey: "bg_theme")
            DesignThemeManager.shared.bgTheme = bgTheme
        }
    }

    var hifiEnabled: Bool { didSet { defaults.set(hifiEnabled, forKey: "hifi_enabled") } }
    var streamingOnly: Bool { didSet { defaults.set(streamingOnly, forKey: "streaming_only") } }
    var skipSilenceEnabled: Bool { didSet { defaults.set(skipSilenceEnabled, forKey: "skip_silence_enabled") } }
    var keepScreenOn: Bool { didSet { defaults.set(keepScreenOn, forKey: "keep_screen_on") } }
    var dataSaving: Bool { didSet { defaults.set(dataSaving, forKey: "data_saving") } }
    var notificationsEnabled: Bool { didSet { defaults.set(notificationsEnabled, forKey: "notifications") } }
    var autoDownloadEnabled: Bool { didSet { defaults.set(autoDownloadEnabled, forKey: "auto_download_enabled") } }
    var equalizerEnabled: Bool { didSet { defaults.set(equalizerEnabled, forKey: "equalizer_enabled") } }
    var equalizerBands: [Float] {
        didSet { defaults.set(equalizerBands, forKey: "equalizer_bands") }
    }
    var customEqPresets: [EqualizerPreset] {
        didSet {
            if let data = try? JSONEncoder().encode(customEqPresets) {
                defaults.set(data, forKey: "eq_custom_presets")
            }
        }
    }
    var playbackSpeed: Float { didSet { defaults.set(playbackSpeed, forKey: "playback_speed") } }
    var pitchSemitones: Int { didSet { defaults.set(pitchSemitones, forKey: "pitch_semitones") } }
    var crossfadeEnabled: Bool { didSet { defaults.set(crossfadeEnabled, forKey: "crossfade_enabled") } }
    var crossfadeSeconds: Int { didSet { defaults.set(crossfadeSeconds, forKey: "crossfade_seconds") } }
    var onboardingCompleted: Bool { didSet { defaults.set(onboardingCompleted, forKey: "onboarding_completed") } }
    var tourCompleted: Bool { didSet { defaults.set(tourCompleted, forKey: "tour_completed") } }
    var karaokeModeEnabled: Bool { didSet { defaults.set(karaokeModeEnabled, forKey: "karaoke_mode_enabled") } }
    var animatedArtworkEnabled: Bool { didSet { defaults.set(animatedArtworkEnabled, forKey: "animated_artwork_enabled") } }
    var animatedArtworkWifiOnly: Bool { didSet { defaults.set(animatedArtworkWifiOnly, forKey: "animated_artwork_wifi_only") } }
    var spatialAudioEnabled: Bool { didSet { defaults.set(spatialAudioEnabled, forKey: "spatial_audio_enabled") } }
    var lyricsBackgroundOpacity: Float { didSet { defaults.set(lyricsBackgroundOpacity, forKey: "lyrics_bg_opacity") } }
    var recentSearches: [String] { didSet { defaults.set(recentSearches, forKey: "recent_searches") } }
    var spotifyClientId: String { didSet { defaults.set(spotifyClientId, forKey: "spotify_client_id") } }
    var spotifyClientSecret: String { didSet { defaults.set(spotifyClientSecret, forKey: "spotify_client_secret") } }
    var mods: [FluidifyMod] {
        didSet {
            if let data = try? JSONEncoder().encode(mods) {
                defaults.set(data, forKey: "fluidify_mods")
            }
        }
    }

    private init() {
        let modeRaw = defaults.string(forKey: "design_mode") ?? DesignModeValue.liquidGlass.rawValue
        let mode = DesignModeValue(rawValue: modeRaw) ?? .liquidGlass
        self.designMode = mode

        let varRaw = defaults.string(forKey: "theme_variant") ?? ThemeVariant.emerald.rawValue
        let variant = ThemeVariant(rawValue: varRaw) ?? .emerald
        self.themeVariant = variant

        let bgRaw = defaults.string(forKey: "bg_theme") ?? BackgroundTheme.obsidian.rawValue
        let bg = BackgroundTheme(rawValue: bgRaw) ?? .obsidian
        self.bgTheme = bg

        DesignThemeManager.shared.current = mode
        DesignThemeManager.shared.variant = variant
        DesignThemeManager.shared.bgTheme = bg

        self.hifiEnabled = defaults.object(forKey: "hifi_enabled") as? Bool ?? true
        self.streamingOnly = defaults.bool(forKey: "streaming_only")
        self.skipSilenceEnabled = defaults.bool(forKey: "skip_silence_enabled")
        self.keepScreenOn = defaults.bool(forKey: "keep_screen_on")
        self.dataSaving = defaults.bool(forKey: "data_saving")
        self.notificationsEnabled = defaults.object(forKey: "notifications") as? Bool ?? true
        self.autoDownloadEnabled = defaults.bool(forKey: "auto_download_enabled")
        self.equalizerEnabled = defaults.bool(forKey: "equalizer_enabled")
        self.equalizerBands = (defaults.array(forKey: "equalizer_bands") as? [Float]) ?? [0, 0, 0, 0, 0]
        if let presetData = defaults.data(forKey: "eq_custom_presets"),
           let decoded = try? JSONDecoder().decode([EqualizerPreset].self, from: presetData) {
            self.customEqPresets = decoded
        } else {
            self.customEqPresets = []
        }
        let spd = defaults.float(forKey: "playback_speed")
        self.playbackSpeed = spd > 0 ? spd : 1.0
        self.pitchSemitones = defaults.integer(forKey: "pitch_semitones")
        self.crossfadeEnabled = defaults.bool(forKey: "crossfade_enabled")
        let cfSec = defaults.integer(forKey: "crossfade_seconds")
        self.crossfadeSeconds = cfSec > 0 ? cfSec : 4
        self.onboardingCompleted = defaults.bool(forKey: "onboarding_completed")
        self.tourCompleted = defaults.bool(forKey: "tour_completed")
        self.karaokeModeEnabled = defaults.bool(forKey: "karaoke_mode_enabled")
        self.animatedArtworkEnabled = defaults.object(forKey: "animated_artwork_enabled") as? Bool ?? true
        self.animatedArtworkWifiOnly = defaults.bool(forKey: "animated_artwork_wifi_only")
        self.spatialAudioEnabled = defaults.bool(forKey: "spatial_audio_enabled")
        let lbo = defaults.float(forKey: "lyrics_bg_opacity")
        self.lyricsBackgroundOpacity = lbo > 0 ? lbo : 0.72
        self.recentSearches = defaults.stringArray(forKey: "recent_searches") ?? []
        self.spotifyClientId = defaults.string(forKey: "spotify_client_id") ?? ""
        self.spotifyClientSecret = defaults.string(forKey: "spotify_client_secret") ?? ""

        if let modData = defaults.data(forKey: "fluidify_mods"),
           let decodedMods = try? JSONDecoder().decode([FluidifyMod].self, from: modData) {
            self.mods = decodedMods
        } else {
            self.mods = [
                FluidifyMod(id: "animated_covers", title: "Carátulas animadas HLS", description: "Muestra portadas animadas en el reproductor cuando están disponibles.", isEnabled: true, category: "Visual"),
                FluidifyMod(id: "dynamic_island_hud", title: "Dynamic Island HUD", description: "Overlay flotante estilo Dynamic Island al cambiar de canción o controlar reproducción.", isEnabled: true, category: "Visual"),
                FluidifyMod(id: "karaoke_lyrics", title: "Letras palabra a palabra", description: "Resaltado progresivo estilo Apple Music Sing cuando hay sincronización.", isEnabled: true, category: "Letras"),
                FluidifyMod(id: "auto_genre_eq", title: "EQ automático por género", description: "Ajusta sutilmente las bandas según el género detectado.", isEnabled: false, category: "Audio")
            ]
        }
    }

    func addRecentSearch(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var list = recentSearches.filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame }
        list.insert(trimmed, at: 0)
        if list.count > 12 { list = Array(list.prefix(12)) }
        recentSearches = list
    }

    func clearRecentSearches() {
        recentSearches = []
    }

    func isModEnabled(_ id: String) -> Bool {
        mods.first(where: { $0.id == id })?.isEnabled ?? false
    }

    func toggleMod(_ id: String) {
        if let idx = mods.firstIndex(where: { $0.id == id }) {
            mods[idx].isEnabled.toggle()
        }
    }
}
