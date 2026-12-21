//
//  Sound.swift
//  Licensed sound effects + music (Resources/Audio, see CREDITS.txt). Ambient session: respects the
//  silent switch and lets the player's own music keep playing. Triples ring higher with every combo.
//

import Foundation
import AVFoundation

enum Sfx: String {
    case click = "sfx_click", pick = "sfx_tick", drop = "sfx_thud", triple = "sfx_merge_pop",
         chime = "sfx_sparkle", step = "sfx_card_flip", ice = "sfx_dig_crumble", win = "sfx_win",
         fanfare = "sfx_fanfare", fail = "sfx_fail", coin = "sfx_coin", stamp = "sfx_stamp",
         chest = "sfx_pack_open", reveal = "sfx_dig_reveal"
}

final class Sound {
    static let shared = Sound()
    /// Players per file name. Touched only on `queue` (creating a player on the main thread made
    /// the first play of a sound hitch in the middle of an animation).
    private var pools: [String: [AVAudioPlayer]] = [:]
    private let queue = DispatchQueue(label: "hush.sound", qos: .userInitiated)
    private var music: AVAudioPlayer?
    private var musicName: String?
    private var last: [Sfx: Date] = [:]
    /// Pre-rendered pitched copies (`tools/pitch_sfx.sh`): highest semitone that exists per effect.
    private static let pitched: [Sfx: Int] = [.chime: 12, .coin: 7, .drop: 6, .reveal: 3, .step: 3]

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func url(_ name: String, _ ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Audio")
            ?? Bundle.main.url(forResource: name, withExtension: ext)
    }

    private func player(_ name: String) -> AVAudioPlayer? {
        var pool = pools[name] ?? []
        if let free = pool.first(where: { !$0.isPlaying }) { return free }
        guard pool.count < 4, let u = url(name, "caf"), let n = try? AVAudioPlayer(contentsOf: u) else { return nil }
        n.prepareToPlay()
        pool.append(n); pools[name] = pool
        return n
    }

    /// File for an effect at a pitch: the pre-rendered copy nearest in semitones (rate would only change the speed).
    static func file(_ s: Sfx, pitch: Float) -> String {
        guard pitch > 1.02, let top = pitched[s] else { return s.rawValue }
        let st = Int((12 * log2(pitch)).rounded())
        guard st >= 1 else { return s.rawValue }
        // The drop only has its +6 copy (chain snap).
        return s == .drop ? "\(s.rawValue)_p6" : "\(s.rawValue)_p\(min(top, st))"
    }

    /// Loads the everyday effects off the main thread right after launch, so the first triple doesn't stutter.
    func warmUp() {
        guard !Services.isTesting else { return }
        queue.async { [self] in
            for s in [Sfx.pick, .drop, .triple, .chime, .step, .coin, .click] { _ = player(s.rawValue) }
            for st in [2, 4, 5] { _ = player("\(Sfx.chime.rawValue)_p\(st)") }
        }
    }

    /// `pitch` 1 = as recorded; 1.12 ≈ two semitones up (combo ladder).
    func play(_ s: Sfx, volume: Float = 1, pitch: Float = 1) {
        guard Player.shared.save.sound, !Services.isTesting else { return }
        if let t = last[s], Date().timeIntervalSince(t) < 0.03 { return }
        last[s] = Date()
        let name = Self.file(s, pitch: pitch)
        queue.async { [self] in
            guard let p = player(name) else { return }
            p.volume = volume
            p.currentTime = 0
            p.play()
        }
    }

    /// Triple number `combo` in a row: the chime climbs a major scale.
    func triple(combo: Int) {
        let steps: [Float] = [0, 2, 4, 5, 7, 9, 11, 12]
        let st = steps[min(steps.count - 1, max(0, combo - 1))]
        play(.triple, volume: 0.9)
        play(.chime, volume: 0.55, pitch: pow(2, st / 12))
    }

    enum Track { case hall, level, boss }

    func music(_ track: Track) {
        let name: String
        switch track {
        case .hall: name = "music_golden"
        case .level: name = "music_main"
        case .boss: name = "music_hard"
        }
        guard Player.shared.save.music, !Services.isTesting else { stopMusic(); return }
        if musicName == name, music?.isPlaying == true { return }
        let old = music
        old?.setVolume(0, fadeDuration: 0.6)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { old?.stop() }
        guard let u = url(name, "m4a"), let p = try? AVAudioPlayer(contentsOf: u) else { return }
        p.numberOfLoops = -1
        p.volume = 0
        p.play()
        p.setVolume(0.32, fadeDuration: 0.8)
        music = p; musicName = name
    }

    /// Quieter for a moment under a fanfare.
    func duck(_ seconds: Double = 2.2) {
        guard let m = music else { return }
        m.setVolume(0.08, fadeDuration: 0.15)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            if self?.music === m { m.setVolume(0.32, fadeDuration: 0.8) }
        }
    }

    func stopMusic() {
        music?.setVolume(0, fadeDuration: 0.3)
        let m = music
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { m?.stop() }
        music = nil; musicName = nil
    }
}
