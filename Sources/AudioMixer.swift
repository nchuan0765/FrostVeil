import Foundation
import AVFoundation
import Combine

enum SoundGroup: String {
    case winter
    case rain
}

struct SoundTrackInfo: Identifiable {
    let id: String
    let group: SoundGroup
    let symbolName: String
    let title: String
    let subtitle: String
    let fileName: String
    let defaultVolume: Double
}

struct SoundPreset: Identifiable {
    let id: String
    let title: String
    let weatherHint: WeatherMode?
    let mix: [String: Double]
}

final class AudioMixer: ObservableObject {
    static let shared = AudioMixer()

    let tracks: [SoundTrackInfo] = [
        // Winter Snow group
        SoundTrackInfo(id: "campfire", group: .winter, symbolName: "flame", title: "壁炉柴火", subtitle: "温暖噼啪的木柴轻响", fileName: "campfire.mp3", defaultVolume: 0.68),
        SoundTrackInfo(id: "windTrees", group: .winter, symbolName: "wind", title: "雪松微风", subtitle: "微风穿过林间枝叶", fileName: "wind-in-trees.mp3", defaultVolume: 0.34),
        SoundTrackInfo(id: "wind", group: .winter, symbolName: "wind", title: "冬日柔风", subtitle: "开阔舒缓的冬日气流", fileName: "wind.mp3", defaultVolume: 0.30),
        SoundTrackInfo(id: "howling", group: .winter, symbolName: "snowflake", title: "窗外风雪", subtitle: "屋檐外低回的风雪声", fileName: "howling-wind.mp3", defaultVolume: 0.24),
        SoundTrackInfo(id: "snowWalk", group: .winter, symbolName: "snowflake", title: "踏雪轻响", subtitle: "松软新雪的沙沙脚步", fileName: "walk-in-snow.mp3", defaultVolume: 0.26),

        // Rain group (including distant spring thunder)
        SoundTrackInfo(id: "lightRain", group: .rain, symbolName: "cloud.drizzle", title: "户外细雨", subtitle: "清爽轻盈的自然雨声", fileName: "light-rain.mp3", defaultVolume: 0.60),
        SoundTrackInfo(id: "windowRain", group: .rain, symbolName: "cloud.rain", title: "雨打窗棂", subtitle: "室内听雨点轻叩玻璃", fileName: "rain-on-window.mp3", defaultVolume: 0.44),
        SoundTrackInfo(id: "leavesRain", group: .rain, symbolName: "leaf", title: "林间雨叶", subtitle: "清脆立体的雨滴打叶", fileName: "rain-on-leaves.mp3", defaultVolume: 0.48),
        SoundTrackInfo(id: "heavyRain", group: .rain, symbolName: "cloud.heavyrain", title: "绵密夜雨", subtitle: "包裹感十足的沉浸雨声", fileName: "heavy-rain.mp3", defaultVolume: 0.38),
        SoundTrackInfo(id: "thunder", group: .rain, symbolName: "cloud.bolt", title: "远方春雷", subtitle: "低沉绵长的春雨隐雷", fileName: "thunder.mp3", defaultVolume: 0.36),
    ]

    let presets: [SoundPreset] = [
        SoundPreset(id: "cozyFire", title: "围炉听风", weatherHint: .snow, mix: ["campfire": 0.68, "windTrees": 0.32]),
        SoundPreset(id: "cabinStorm", title: "风雪木屋", weatherHint: .snow, mix: ["campfire": 0.72, "howling": 0.25]),
        SoundPreset(id: "springRain", title: "春雷敲窗", weatherHint: .rain, mix: ["lightRain": 0.56, "windowRain": 0.32, "thunder": 0.34]),
        SoundPreset(id: "forestRain", title: "林间细雨", weatherHint: .rain, mix: ["leavesRain": 0.58, "lightRain": 0.26]),
    ]

    @Published var masterVolume: Double {
        didSet {
            defaults.set(masterVolume, forKey: "audio.masterVolume")
            syncAllPlayerVolumes(fade: 0.06)
        }
    }

    @Published var activeTrackIDs: Set<String> = []
    @Published var trackVolumes: [String: Double] = [:]

    private let defaults = UserDefaults.standard
    private var players: [String: AVAudioPlayer] = [:]
    private var lastMutedTrackIDs: [String] = []
    private var suspendedByPowerOffTrackIDs: [String] = []

    var isAnyPlaying: Bool { !activeTrackIDs.isEmpty }

    private init() {
        defaults.register(defaults: ["audio.masterVolume": 0.75])
        self.masterVolume = defaults.double(forKey: "audio.masterVolume")

        var initialVols: [String: Double] = [:]
        for t in tracks {
            let key = "audio.vol.\(t.id)"
            if defaults.object(forKey: key) != nil {
                initialVols[t.id] = defaults.double(forKey: key)
            } else {
                initialVols[t.id] = t.defaultVolume
            }
        }
        self.trackVolumes = initialVols
    }

    func volume(for id: String) -> Double {
        trackVolumes[id] ?? 0.5
    }

    func setVolume(_ vol: Double, for id: String) {
        let clamped = max(0, min(1, vol))
        trackVolumes[id] = clamped
        defaults.set(clamped, forKey: "audio.vol.\(id)")
        if let player = players[id], activeTrackIDs.contains(id) {
            player.setVolume(Float(clamped * masterVolume), fadeDuration: 0.05)
        }
    }

    func toggleTrack(_ id: String) {
        if activeTrackIDs.contains(id) {
            stopTrack(id)
        } else {
            startTrack(id)
        }
    }

    func startTrack(_ id: String) {
        guard let track = tracks.first(where: { $0.id == id }) else { return }
        guard let player = loadPlayerIfNeeded(for: track) else { return }

        let targetVol = Float(volume(for: id) * masterVolume)
        if !player.isPlaying {
            player.volume = 0
            player.play()
        }
        player.setVolume(targetVol, fadeDuration: 0.35)
        activeTrackIDs.insert(id)
        AppState.shared.notify()
    }

    func stopTrack(_ id: String) {
        activeTrackIDs.remove(id)
        if let player = players[id] {
            player.setVolume(0, fadeDuration: 0.28)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { [weak self] in
                guard let self, !self.activeTrackIDs.contains(id) else { return }
                player.stop()
                if self.players[id] === player {
                    self.players.removeValue(forKey: id)
                }
            }
        }
        AppState.shared.notify()
    }

    func muteAll() {
        let playing = Array(activeTrackIDs)
        if !playing.isEmpty {
            lastMutedTrackIDs = playing
        }
        for id in playing {
            stopTrack(id)
        }
    }

    func toggleMasterAudio(for weather: WeatherMode) {
        if isAnyPlaying {
            muteAll()
        } else {
            let restore = lastMutedTrackIDs.isEmpty
                ? (weather == .snow ? ["campfire", "windTrees"] : ["lightRain", "windowRain"])
                : lastMutedTrackIDs
            for id in restore {
                startTrack(id)
            }
        }
    }

    func suspendForPowerOff() {
        let playing = Array(activeTrackIDs)
        if !playing.isEmpty {
            suspendedByPowerOffTrackIDs = playing
            for id in playing {
                stopTrack(id)
            }
        }
    }

    func resumeAfterPowerOn() {
        guard !suspendedByPowerOffTrackIDs.isEmpty else { return }
        let restore = suspendedByPowerOffTrackIDs
        suspendedByPowerOffTrackIDs = []
        for id in restore {
            startTrack(id)
        }
    }

    /// Cleanly silences all tracks and drops every fader to the bottom when switching between Snow and Rain.
    func stopAllForWeatherSwitch() {
        let playing = Array(activeTrackIDs)
        suspendedByPowerOffTrackIDs = []
        lastMutedTrackIDs = []
        for id in playing {
            stopTrack(id)
        }
    }

    func applyPreset(_ preset: SoundPreset) {
        muteAll()
        for (id, vol) in preset.mix {
            setVolume(vol, for: id)
            startTrack(id)
        }
        if let hint = preset.weatherHint {
            AppState.shared.weatherMode = hint
        }
    }

    private func syncAllPlayerVolumes(fade: TimeInterval) {
        for id in activeTrackIDs {
            if let player = players[id] {
                player.setVolume(Float(volume(for: id) * masterVolume), fadeDuration: fade)
            }
        }
    }

    private func loadPlayerIfNeeded(for track: SoundTrackInfo) -> AVAudioPlayer? {
        if let existing = players[track.id] {
            return existing
        }
        guard let url = resolveSoundURL(fileName: track.fileName) else {
            return nil
        }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.numberOfLoops = -1
            player.prepareToPlay()
            players[track.id] = player
            return player
        } catch {
            return nil
        }
    }

    private func resolveSoundURL(fileName: String) -> URL? {
        if let resURL = Bundle.main.resourceURL?.appendingPathComponent("Sounds/\(fileName)"),
           FileManager.default.fileExists(atPath: resURL.path) {
            return resURL
        }
        return nil
    }
}
