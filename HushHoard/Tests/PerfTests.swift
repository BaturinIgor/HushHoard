//
//  PerfTests.swift
//  CI mode `perf`: hosts the real screens in a window and measures what the app costs while
//  the player looks at them (process CPU %, frame hitches, memory). Igor: no lag, no heat.
//  Writes perf.json to PERF_DIR. Skipped when PERF_DIR is not set.
//

import XCTest
import SwiftUI
import QuartzCore
@testable import HushHoard

@MainActor
final class PerfTests: XCTestCase {

    private final class Ticks: NSObject {
        var stamps: [CFTimeInterval] = []
        @objc func tick(_ l: CADisplayLink) { stamps.append(l.timestamp) }
    }

    private static func cpuSeconds() -> Double {
        var u = rusage(); getrusage(RUSAGE_SELF, &u)
        return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6
    }

    private static func memMB() -> Double {
        var info = task_vm_info_data_t(); var n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let r = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
        return r == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }

    private func session(_ level: Int, moves: Int = 0) -> GameSession {
        let s = GameSession(def: LevelGen.level(level))
        for m in (LevelGen.solution(s.def) ?? []).prefix(moves) where s.state == .playing {
            s.move(Slot(shelf: m.0, pos: m.1), to: m.2)
        }
        return s
    }

    private static let size = CGSize(width: 393, height: 852)

    private func host<V: View>(_ view: V) -> (UIWindow, UIViewController) {
        let size = Self.size
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow(frame: CGRect(origin: .zero, size: size))
        window.frame = CGRect(origin: .zero, size: size)
        let host = UIHostingController(rootView: view
            .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 59) }
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: 34) }
            .frame(width: size.width, height: size.height))
        if #available(iOS 16.4, *) { host.safeAreaRegions = [] }
        host.view.frame = window.frame
        window.rootViewController = host
        window.makeKeyAndVisible()
        return (window, host)
    }

    /// Hosts `view`, lets it settle, then measures `seconds` (median of 3 windows).
    /// `step` runs every 0.8 s during the measurement (scripted play).
    private func measure<V: View>(_ name: String, _ view: V, seconds: Double = 9, step: (() -> Void)? = nil) -> [String: Any] {
        let (window, _) = host(view)
        RunLoop.main.run(until: Date().addingTimeInterval(2.5))

        var cpu: [Double] = [], hitches = 0, frames = 0, worst = 0.0
        var stalls: [[String: Any]] = []     // every main-thread stop over 50 ms: which scripted step it followed
        var stepNo = 0
        let part = seconds / 3
        for _ in 0..<3 {
            let ticks = Ticks()
            let link = CADisplayLink(target: ticks, selector: #selector(Ticks.tick(_:)))
            link.add(to: .main, forMode: .common)
            let c0 = Self.cpuSeconds(), t0 = Date()
            var marks: [(Int, CFTimeInterval, Double)] = []   // step, media time, ms spent inside the step call
            var next = step == nil ? Date.distantFuture : Date().addingTimeInterval(0.8)
            while Date().timeIntervalSince(t0) < part {
                RunLoop.main.run(until: min(next, t0.addingTimeInterval(part)))
                if let step, Date() >= next {
                    let m0 = CACurrentMediaTime()
                    step(); stepNo += 1
                    marks.append((stepNo, m0, (CACurrentMediaTime() - m0) * 1000))
                    next = Date().addingTimeInterval(0.8)
                }
            }
            let wall = Date().timeIntervalSince(t0)
            cpu.append((Self.cpuSeconds() - c0) / wall * 100)
            link.invalidate()
            let st = ticks.stamps
            frames += st.count
            for i in st.indices.dropFirst() where st[i] - st[i - 1] > 0.05 {
                hitches += 1
                let m = marks.last { $0.1 <= st[i] }
                stalls.append(["ms": Int((st[i] - st[i - 1]) * 1000), "step": m?.0 ?? 0,
                               "after_ms": m.map { Int((st[i - 1] - $0.1) * 1000) } ?? -1, "in_call_ms": m.map { Int($0.2) } ?? 0])
            }
            worst = max(worst, (zip(st.dropFirst(), st).map { $0 - $1 }.max() ?? 0) * 1000)
        }
        let mem = Self.memMB()
        window.rootViewController = nil
        window.isHidden = true
        let med = cpu.sorted()[1]
        print("PERF \(name): cpu \(String(format: "%.1f", med))% hitches \(hitches) worst \(Int(worst)) ms mem \(Int(mem)) MB")
        return ["name": name, "cpu": (med * 10).rounded() / 10, "cpu_all": cpu.map { ($0 * 10).rounded() / 10 },
                "hitches": hitches, "frames": frames, "worst_ms": Int(worst), "mem_mb": Int(mem), "stalls": stalls]
    }

    func testCPUUse() throws {
        guard let dir = ProcessInfo.processInfo.environment["PERF_DIR"], !dir.isEmpty else {
            throw XCTSkip("PERF_DIR not set")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let saved = Player.shared.save
        defer { Player.shared.replace(saved); Juice.perfOverride = nil; Juice.still = false; Juice.skip = []; Juice.shared.refresh() }
        var mid = PlayerSave()
        mid.level = 40; mid.coins = 2400; mid.stars = 9; mid.seenIntros = Intro.all
        mid.hall = ["carpet": 3, "chandelier": 3, "banners": 2, "window": 2, "armor": 2, "showcase": 1, "fountain": 1, "throne": 1]
        Player.shared.replace(mid)
        let only = Set((ProcessInfo.processInfo.environment["PERF_NAMES"] ?? "").split(separator: ",").map(String.init))

        var out: [[String: Any]] = []
        func run<V: View>(_ name: String, _ v: @autoclosure () -> V, alive: Bool = true, still: Bool = false, skip: Set<String> = [],
                          step: (() -> Void)? = nil) {
            guard only.isEmpty || only.contains(name) else { return }
            Juice.perfOverride = alive; Juice.still = still; Juice.skip = skip; Juice.shared.refresh()
            out.append(measure(name, v(), step: step))
        }

        run("empty", Color.black)
        run("hall", HallView())
        run("hall_quiet", HallView(), alive: false)
        for off in ["motes", "shine", "hop"] { run("hall_no_\(off)", HallView(), skip: [off]) }
        run("hall_no_loops", HallView(), still: true)
        func level() -> LevelView { LevelView(level: 33, session: session(33, moves: 4)) }
        run("level_idle", level())
        run("level_quiet", level(), alive: false)
        for off in ["motes", "flicker", "shine"] { run("level_no_\(off)", level(), skip: [off]) }
        run("level_no_loops", level(), still: true)
        func boss() -> GameSession {
            let boss = session(40, moves: 2)
            while boss.state == .playing, boss.noiseFraction < 0.75 {
                guard let f = boss.shelves.indices.lazy.compactMap({ i in (0..<3).first { boss.canPick(Slot(shelf: i, pos: $0)) }.map { Slot(shelf: i, pos: $0) } }).first,
                      let t = boss.shelves.indices.first(where: { $0 != f.shelf && boss.canDrop(on: $0) }) else { break }
                let before = boss.noise
                boss.move(f, to: t)
                if boss.noise <= before { break }
            }
            return boss
        }
        run("boss_tense", LevelView(level: 40, session: boss()))
        run("boss_no_flicker", LevelView(level: 40, session: boss()), skip: ["flicker"])
        // Play through the real UI path: a hint move every 0.8 s (fly, sparks, counters).
        run("level_play", LevelView(level: 33, session: session(33)), step: {
            NotificationCenter.default.post(name: LevelView.autoMove, object: nil)
        })
        run("level_play_quiet", LevelView(level: 33, session: session(33)), alive: false, step: {
            NotificationCenter.default.post(name: LevelView.autoMove, object: nil)
        })
        run("reward", ZStack { HallView(); RewardPopup(art: "shop_coin_packs_2", coins: 12000, boosters: [:]) {} })
        Juice.skip = []

        let data = try JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("perf.json"))
    }

    /// Frames of the moving moments (triple, chest, win) for the animation reviewers: STORY_DIR/<name>_NN.jpg.
    func testStoryboard() throws {
        guard let dir = ProcessInfo.processInfo.environment["PERF_DIR"], !dir.isEmpty else {
            throw XCTSkip("PERF_DIR not set")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let saved = Player.shared.save
        defer { Player.shared.replace(saved); Juice.perfOverride = nil; Juice.still = false; Juice.shared.refresh() }
        var mid = PlayerSave()
        mid.level = 40; mid.coins = 2400; mid.stars = 9; mid.seenIntros = Intro.all
        mid.hall = ["carpet": 3, "chandelier": 3, "banners": 2, "window": 2, "armor": 2, "showcase": 1, "fountain": 1, "throne": 1]
        Player.shared.replace(mid)
        Juice.perfOverride = true; Juice.shared.refresh()

        func shoot(_ name: String, _ host: UIViewController, frames: Int, every: Double) {
            let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
            let rect = CGRect(origin: .zero, size: Self.size)
            for i in 0..<frames {
                let img = UIGraphicsImageRenderer(size: Self.size, format: fmt).image { _ in
                    host.view.drawHierarchy(in: rect, afterScreenUpdates: false)
                }
                let url = URL(fileURLWithPath: dir).appendingPathComponent(String(format: "%@_%02d.jpg", name, i))
                try? img.jpegData(compressionQuality: 0.7)?.write(to: url)
                RunLoop.main.run(until: Date().addingTimeInterval(every))
            }
        }

        // 1. A triple through the real UI path: play hint moves until the next one completes a triple.
        let s = session(33)
        let (w1, h1) = host(LevelView(level: 33, session: s))
        RunLoop.main.run(until: Date().addingTimeInterval(3))
        for _ in 0..<40 where s.state == .playing {
            guard let m = s.hintMove(), let kind = s.shelves[m.0.shelf].front[m.0.pos]?.kind else { break }
            let there = s.shelves[m.1].front.compactMap { $0?.kind }
            if there.count == 2, there.allSatisfy({ $0 == kind }) { break }
            NotificationCenter.default.post(name: LevelView.autoMove, object: nil)
            RunLoop.main.run(until: Date().addingTimeInterval(1.3))
        }
        NotificationCenter.default.post(name: LevelView.autoMove, object: nil)
        shoot("triple", h1, frames: 16, every: 0.045)
        w1.rootViewController = nil; w1.isHidden = true

        // 2. Chest: shake, burst, rewards.
        let (w2, h2) = host(ZStack { HallView(); RewardPopup(art: "chest_gold_open", coins: 300, boosters: ["undo": 1, "shuffle": 1, "lullaby": 1]) {} })
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        shoot("chest", h2, frames: 16, every: 0.1)
        w2.rootViewController = nil; w2.isHidden = true

        // 3. Win: the last move of a level, stars, coins flying.
        let win = session(3, moves: 400)
        let (w3, h3) = host(LevelView(level: 3, session: win))
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        shoot("win", h3, frames: 16, every: 0.2)
        w3.rootViewController = nil; w3.isHidden = true
    }
}
