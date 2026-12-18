//
//  PromoRecordTests.swift
//  CI mode `promo`: a bot plays real levels full screen on a Pro Max simulator while the workflow records
//  the screen (`simctl io recordVideo`). Raw footage for the short videos (TikTok / Shorts / Reels).
//  Moves are played as real drags (LevelView.promoDrag via PromoBot). Nothing here ships in the app.
//  Skipped unless PROMO_DIR is set (TEST_RUNNER_PROMO_DIR). Every event goes to $PROMO_DIR/events.jsonl
//  with wall-clock time; a small marker square (masked in the edit) turns magenta when a clip starts and
//  flips cyan / yellow on every move, so the editor lines the recording up with the log exactly.
//  PROMO_SET: levels (default) | fail | hall | all.
//

import XCTest
import SwiftUI
@testable import HushHoard

@MainActor
final class PromoRecordTests: XCTestCase {

    private var log: FileHandle?
    private var window: UIWindow?
    private var marker: UIWindow?
    private var flip = false

    private func mark(_ c: UIColor) {
        if marker == nil, let scene = window?.windowScene {
            let w = UIWindow(windowScene: scene)
            w.frame = CGRect(x: 0, y: 0, width: 24, height: 24)
            w.windowLevel = .alert + 20
            w.isUserInteractionEnabled = false
            w.rootViewController = UIViewController()
            w.isHidden = false
            marker = w
        }
        marker?.rootViewController?.view.backgroundColor = c
    }

    /// The first move of a winning line from the session's current board.
    private static func nextMove(_ s: GameSession, _ def: LevelDef) -> (Int, Int, Int)? {
        for seed in 0..<12 {
            var rng = SplitMix(UInt64(seed) &+ UInt64(def.number) &+ UInt64(s.itemsLeft))
            var sim = Sim(s.shelves, cols: def.cols, tail: def.tail, moves: s.moves); sim.noise = s.noise
            if sim.play(&rng) != nil, let m = sim.path.first { return m }
        }
        return nil
    }

    /// True when one move is left to win.
    private static func lastMove(_ s: GameSession, _ def: LevelDef) -> Bool {
        guard let m = nextMove(s, def) else { return false }
        var sim = Sim(s.shelves, cols: def.cols, tail: def.tail, moves: s.moves); sim.noise = s.noise
        sim.apply(m)
        return sim.won
    }

    private func moveMark() { flip.toggle(); mark(flip ? .cyan : .yellow) }

    private func emit(_ fields: [String: Any]) {
        var f = fields
        f["t"] = Date().timeIntervalSince1970
        guard let data = try? JSONSerialization.data(withJSONObject: f), let log else { return }
        log.write(data)
        log.write("\n".data(using: .utf8)!)
    }

    private func wait(_ s: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000))
    }

    private func show<V: View>(_ view: V) {
        if window == nil {
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            let w = scene.map { UIWindow(windowScene: $0) } ?? UIWindow(frame: UIScreen.main.bounds)
            w.windowLevel = .alert + 10
            window = w
        }
        let host = UIHostingController(rootView: AnyView(view))
        window?.rootViewController = host
        window?.makeKeyAndVisible()
        for w in window?.windowScene?.windows ?? [] where w !== window && w !== marker { w.isHidden = true }
    }

    private func baseSave(level: Int) -> PlayerSave {
        var s = PlayerSave()
        s.level = level; s.coins = 1240; s.stars = 12; s.streak = 4
        s.seenIntros = Intro.all
        s.hall = ["carpet": 2, "chandelier": 2, "banners": 1, "window": 1, "armor": 1, "showcase": 1, "fountain": 1, "throne": 1]
        return s
    }

    /// Noise left at the end of a clean solution (small = the dragon nearly woke): near-miss candidates.
    private func margin(_ n: Int) -> Double? {
        let def = LevelGen.level(n)
        guard let sol = LevelGen.solution(def) else { return nil }
        let s = GameSession(def: def)
        for m in sol where s.state == .playing { s.move(Slot(shelf: m.0, pos: m.1), to: m.2) }
        guard s.state == .won else { return nil }
        return 1 - Double(s.peakNoise) / Double(max(1, s.maxNoise))
    }

    /// One level played live with drags. `pauseBeforeLast` holds before the final move (A/B/C clips);
    /// `shuttle` first wastes that many moves carrying one item back and forth (noise rises, the dragon stirs).
    private func play(_ n: Int, clip: String, gap: Double, pauseBeforeLast: Double = 0, shuttle: Int = 0,
                      tail: Double = 7) async {
        let def = LevelGen.level(n)
        guard let sol = LevelGen.solution(def) else { emit(["ev": "no_solution", "level": n]); return }
        Player.shared.replace(baseSave(level: n))
        let s = GameSession(def: def)
        show(LevelView(level: n, session: s))
        mark(.magenta)
        emit(["ev": "clip_start", "clip": clip, "level": n, "rows": def.rows, "cols": def.cols,
              "boss": def.isBoss, "noise_max": s.maxNoise])
        await wait(2.0)

        if shuttle > 0 {
            var k = 0
            while k < shuttle, s.state == .playing,
                  let from = s.shelves.indices.lazy.flatMap({ i in s.shelves[i].front.indices.map { Slot(shelf: i, pos: $0) } })
                    .first(where: { s.canPick($0) }),
                  let to = s.shelves.indices.first(where: { $0 != from.shelf && s.canDrop(on: $0) }) {
                PromoBot.moves.send((from, to)); moveMark()
                await wait(PromoBot.dragTime + 0.1)
                emit(["ev": "move", "clip": clip, "waste": true, "noise": s.noise])
                await wait(gap * 0.6)
                // and straight back
                if let back = s.shelves[to].front.indices.first(where: { s.shelves[to].front[$0] != nil && s.canPick(Slot(shelf: to, pos: $0)) }),
                   s.canDrop(on: from.shelf) {
                    PromoBot.moves.send((Slot(shelf: to, pos: back), from.shelf)); moveMark()
                    await wait(PromoBot.dragTime + 0.1)
                    emit(["ev": "move", "clip": clip, "waste": true, "noise": s.noise])
                    await wait(gap * 0.6)
                }
                k += 1
            }
        }

        // Re-plan from the live board before every move, so the bot never sends a move for a board it doesn't see.
        var i = 0
        while s.state == .playing, i < 200, let m = Self.nextMove(s, def) {
            defer { i += 1 }
            if pauseBeforeLast > 0, Self.lastMove(s, def) {
                emit(["ev": "pause", "clip": clip]); await wait(pauseBeforeLast)
            }
            let triples = s.matches, movesBefore = s.moves
            PromoBot.moves.send((Slot(shelf: m.0, pos: m.1), m.2)); moveMark()
            await wait(PromoBot.dragTime + 0.1)
            if s.moves == movesBefore { emit(["ev": "move_failed", "clip": clip, "move": [m.0, m.1, m.2]]); break }
            emit(["ev": "move", "clip": clip, "triple": s.matches > triples, "combo": s.combo,
                  "noise": s.noise, "left": s.itemsLeft, "won": s.state == .won])
            await wait(gap)
        }
        emit(["ev": "\(s.state)", "clip": clip, "level": n, "noise": s.noise, "noise_max": s.maxNoise])
        await wait(tail)
        emit(["ev": "clip_end", "clip": clip])
    }

    private func hall() async {
        var s = baseSave(level: 120)
        s.hall = [:]
        Player.shared.replace(s)
        show(HallView())
        mark(.magenta)
        emit(["ev": "clip_start", "clip": "hall_build"])
        await wait(2.5)
        for stage in 1...Hall.stages {
            for obj in Hall.objects {
                Player.shared.update { $0.hall[obj] = stage }
                moveMark()
                emit(["ev": "hall_step", "clip": "hall_build", "object": obj, "stage": stage])
                await wait(1.4)
            }
        }
        await wait(3)
        emit(["ev": "clip_end", "clip": "hall_build"])
    }

    func testRecordPromo() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["PROMO_DIR"], !dir.isEmpty else { throw XCTSkip("PROMO_DIR not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let path = (dir as NSString).appendingPathComponent("events.jsonl")
        FileManager.default.createFile(atPath: path, contents: nil)
        log = FileHandle(forWritingAtPath: path)
        let saved = Player.shared.save
        defer { Player.shared.replace(saved) }
        Loc.lang = env["PROMO_LANG"].flatMap { $0.isEmpty ? nil : $0 } ?? "en"
        let set = env["PROMO_SET"].flatMap { $0.isEmpty ? nil : $0 } ?? "levels"
        let levels = (env["PROMO_LEVELS"].flatMap { $0.isEmpty ? nil : $0 } ?? "8,21,33,40,57,73,99,120,160")
            .split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }

        show(Color.black)
        await wait(3)
        emit(["ev": "start", "set": set])

        if set == "levels" || set == "all" {
            for n in levels { await play(n, clip: "win_\(n)", gap: 0.55) }
        }
        if set == "fail" || set == "all" {
            // closest shaves: wins where the dragon almost woke
            let close = (20...200).compactMap { n in margin(n).map { (n, $0) } }.sorted { $0.1 < $1.1 }.prefix(3)
            emit(["ev": "near_miss_pick", "levels": close.map { [$0.0, Int($0.1 * 100)] }])
            for (n, _) in close { await play(n, clip: "close_\(n)", gap: 0.55) }
            // the dragon wakes: a careless player shuffles one item around
            for n in [27, 64] { await play(n, clip: "woke_\(n)", gap: 0.4, shuttle: 30, tail: 5) }
            for n in [45, 88] { await play(n, clip: "abc_\(n)", gap: 0.55, pauseBeforeLast: 3) }
        }
        if set == "hall" || set == "all" {
            await hall()
        }

        emit(["ev": "end"])
        show(Color.black)
        await wait(1.0)
        try? log?.close()
    }
}
