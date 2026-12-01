//
//  AudioManager.swift
//  Van Chess
//

import Foundation
import AVFoundation

@MainActor
final class AudioManager {
    static let shared = AudioManager()

    private var sfxPools: [BoardSoundEffect: [AVAudioPlayer]] = [:]
    private var poolIndices: [BoardSoundEffect: Int] = [:]
    private var musicPlayer: AVAudioPlayer?

    var soundEnabled: Bool = true
    var musicEnabled: Bool = false {
        didSet { updateMusicPlayback() }
    }
    var soundVolume: Float = 0.85
    var musicVolume: Float = 0.30 {
        didSet { musicPlayer?.volume = musicVolume }
    }

    private let poolSize = 3
    private let audioExtensions = ["caf", "wav", "m4a", "mp3", "aiff"]
    private var isPreloaded = false

    init() {
        configureSession()
    }

    private func configureSession() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        do {
            // .ambient respects the hardware mute switch and mixes cleanly with other audio.
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            // Non-fatal on simulator or restricted audio hardware.
        }
        #endif
    }

    func preloadIfNeeded() {
        guard !isPreloaded else { return }
        isPreloaded = true

        for effect in BoardSoundEffect.allCases {
            guard let url = resolveResourceURL(name: effect.rawValue, subdirectories: ["Sounds", nil]) else {
                continue
            }
            var players: [AVAudioPlayer] = []
            for _ in 0..<poolSize {
                if let player = try? AVAudioPlayer(contentsOf: url) {
                    player.prepareToPlay()
                    players.append(player)
                }
            }
            if !players.isEmpty {
                sfxPools[effect] = players
                poolIndices[effect] = 0
            }
        }

        if let musicURL = resolveResourceURL(name: "ambient", subdirectories: ["Music", nil]) {
            if let player = try? AVAudioPlayer(contentsOf: musicURL) {
                player.numberOfLoops = -1
                player.volume = musicVolume
                player.prepareToPlay()
                musicPlayer = player
            }
        }
        updateMusicPlayback()
    }

    func apply(settings: SettingsStore) {
        soundEnabled = settings.soundEnabled
        soundVolume = Float(settings.soundVolume)
        musicVolume = Float(settings.musicVolume)
        musicEnabled = settings.musicEnabled
    }

    func play(_ effect: BoardSoundEffect) {
        guard soundEnabled, soundVolume > 0.01 else { return }
        preloadIfNeeded()
        guard let players = sfxPools[effect], !players.isEmpty else { return }
        let idx = poolIndices[effect] ?? 0
        let player = players[idx % players.count]
        poolIndices[effect] = (idx + 1) % players.count
        player.volume = soundVolume
        player.currentTime = 0
        player.play()
    }

    func updateMusicPlayback() {
        if musicEnabled && musicVolume > 0.01 {
            preloadIfNeeded()
            musicPlayer?.volume = musicVolume
            if musicPlayer?.isPlaying == false {
                musicPlayer?.play()
            }
        } else {
            musicPlayer?.pause()
        }
    }

    func pauseMusicForBackground() {
        musicPlayer?.pause()
    }

    func resumeMusicIfEnabled() {
        updateMusicPlayback()
    }

    private func resolveResourceURL(name: String, subdirectories: [String?]) -> URL? {
        let bundle = Bundle.main
        for subdir in subdirectories {
            for ext in audioExtensions {
                if let url = bundle.url(forResource: name, withExtension: ext, subdirectory: subdir) {
                    return url
                }
            }
        }
        return nil
    }
}
