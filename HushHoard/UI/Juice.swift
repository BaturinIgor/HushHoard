//
//  Juice.swift
//  The "alive" layer (Igor, Dec 19: colourful, shiny, bouncing, like Merge Restyle; but the dragon
//  sleeps, so the board stays calm and the big moments are matches and rewards).
//  Everything moves over Igor's art (spk_* sparkle sheet, items, chests); nothing is drawn in code.
//  Idle effects stop after 30 s without a touch and in Low Power Mode (heat, battery).
//

import SwiftUI
import UIKit

/// "Is the game awake?" on its own object: the dozens of idle loops (pulses, glints, breathing) watch only this,
/// so a coin flock or a counter hop does not make every one of them re-evaluate.
final class JuiceLife: ObservableObject {
    static let shared = JuiceLife()
    @Published fileprivate(set) var alive = true
}

final class Juice: ObservableObject {
    static let shared = Juice()

    /// Idle effects (shines, motes, hops, flicker) run only while this is true.
    private(set) var alive: Bool {
        get { JuiceLife.shared.alive }
        set { JuiceLife.shared.alive = newValue }
    }
    @Published fileprivate var flocks: [Flock] = []
    @Published private(set) var bumps: [String: Int] = [:]
    fileprivate var targets: [String: CGRect] = [:]
    private var lastTouch = Date()
    private var timer: Timer?

    private init() {
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.check() }
        check()   // Low Power / Reduce Motion / a warm phone are respected from the first frame
        for n in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification,
                  UIAccessibility.reduceMotionStatusDidChangeNotification] {
            NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.check() }
        }
    }

    func touched() {
        lastTouch = Date()
        if !alive { check() }
    }

    /// Perf test only: force idle effects on/off regardless of touches and test mode.
    static var perfOverride: Bool?
    /// Perf test only: no looping motion at all (breathing, pulses, bobbing), to measure what the loops cost.
    static var still = false
    /// Perf test only: idle effects to leave out ("motes", "flicker", "shine", "hop"), to see what each one costs.
    static var skip: Set<String> = []
    /// Effects are skipped in tests (still screenshots), except in the perf and storyboard runs.
    static var muted: Bool { Services.isTesting && perfOverride == nil }

    func refresh() { check() }

    private func check() {
        if let o = Self.perfOverride { if o != alive { alive = o }; return }
        // Rest when nobody is playing, and whenever the phone or the player asks for calm.
        let calm = ProcessInfo.processInfo.isLowPowerModeEnabled || UIAccessibility.isReduceMotionEnabled
            || ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
        let a = !Juice.muted && !calm && Date().timeIntervalSince(lastTouch) < 30
        if a != alive { alive = a }
    }

    /// Reward icons fly as a flock from `from` (screen point) into the counter registered as `to`;
    /// the counter hops once per arriving icon.
    func flock(_ icon: String, count: Int, from: CGPoint, to key: String) {
        guard let t = targets[key], !Juice.muted else { land(key); bump(key); return }
        let n = max(1, min(10, count))
        let id = (flocks.last?.id ?? 0) + 1
        flocks.append(Flock(id: id, icon: icon, count: n, from: from, to: CGPoint(x: t.midX, y: t.midY)))
        for k in 0..<n {
            DispatchQueue.main.asyncAfter(deadline: .now() + Flock.arrive(k)) { [weak self] in
                if k == 0 { self?.land(key) }   // the counter starts counting when the first icon touches it
                self?.bump(key)
                Sound.shared.play(.coin, volume: 0.3, pitch: 1 + Float(k) * 0.05)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Flock.arrive(n - 1) + 0.15) { [weak self] in
            self?.flocks.removeAll { $0.id == id }
        }
    }

    func bump(_ key: String) { bumps[key, default: 0] += 1 }

    // A counter can be told to wait for its flock: it keeps showing the old amount until the first icon lands
    // (the win adds the coins 2.5 s before the coins fly). Not published: nothing redraws when a hold is set.
    private var holds: [String: (amount: Int, until: Date)] = [:]
    static let landed = Notification.Name("hush.juice.landed")
    func hold(_ key: String, showing amount: Int, seconds: Double) {
        guard !Juice.muted else { return }
        holds[key] = (amount, Date().addingTimeInterval(seconds))
    }
    func held(_ key: String?) -> (amount: Int, until: Date)? {
        guard let k = key, let h = holds[k], h.until > Date() else { return nil }
        return h
    }
    private func land(_ key: String) {
        holds[key] = nil
        NotificationCenter.default.post(name: Juice.landed, object: key)
    }

    fileprivate func setTarget(_ key: String, _ r: CGRect) { targets[key] = r }
    fileprivate func dropTarget(_ key: String, _ r: CGRect) { if targets[key] == r { targets[key] = nil } }
}

/// Marks a view as gone, for delayed work that must not run after it left the screen
/// (a class, so the mark is seen by closures scheduled before the view disappeared).
final class Lifetime {
    var over = false
}

// MARK: - reward flock

struct Flock: Identifiable {
    let id: Int
    let icon: String
    let count: Int
    let from: CGPoint
    let to: CGPoint
    static func arrive(_ k: Int) -> Double { 0.6 + Double(k) * 0.07 }
}

/// Root overlay: flocks fly above every screen and popup, in screen coordinates.
struct JuiceLayer: View {
    @ObservedObject private var j = Juice.shared
    var body: some View {
        ZStack {
            ForEach(j.flocks) { f in
                ForEach(0..<f.count, id: \.self) { k in FlockBird(f: f, k: k) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

private struct FlockBird: View {
    let f: Flock
    let k: Int
    @State private var t: CGFloat = 0

    var body: some View {
        // Each icon bursts out to its own side, then curves into the counter.
        let a = Double(k) * 2.4
        let mid = CGPoint(x: f.from.x + CGFloat(cos(a)) * 70, y: f.from.y + CGFloat(sin(a)) * 50 - 40)
        Sprite(f.icon)
            .frame(width: 30, height: 30)
            .modifier(FlightPath(t: t, a: f.from, m: mid, b: f.to))
            .onAppear {
                withAnimation(.easeIn(duration: 0.6).delay(Double(k) * 0.07)) { t = 1 }
            }
    }
}

/// Position along a quadratic curve; grows a little mid-flight, shrinks into the counter.
private struct FlightPath: ViewModifier, Animatable {
    var t: CGFloat
    let a: CGPoint
    let m: CGPoint
    let b: CGPoint
    var animatableData: CGFloat {
        get { t }
        set { t = newValue }
    }
    func body(content: Content) -> some View {
        let u = 1 - t
        let x = u * u * a.x + 2 * u * t * m.x + t * t * b.x
        let y = u * u * a.y + 2 * u * t * m.y + t * t * b.y
        content
            .scaleEffect(1 + 0.3 * sin(t * .pi) - 0.35 * t)
            .opacity(t > 0.98 ? 0 : 1)
            .position(x: x, y: y)
    }
}

/// Registers a counter as a flock target and makes it hop when an icon lands.
struct JuiceTarget: ViewModifier {
    let key: String?
    @ObservedObject private var j = Juice.shared
    @State private var hop = false
    @State private var rect = CGRect.zero

    func body(content: Content) -> some View {
        content
            .scaleEffect(hop ? 1.16 : 1)
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { register(g.frame(in: .global)) }
                    .onChange(of: g.frame(in: .global)) { register($0) }
            })
            .onDisappear { if let k = key { Juice.shared.dropTarget(k, rect) } }
            .onChange(of: key.map { j.bumps[$0] ?? 0 } ?? 0) { _ in
                withAnimation(.spring(response: 0.16, dampingFraction: 0.45)) { hop = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { hop = false }
                }
            }
    }

    private func register(_ r: CGRect) {
        guard let k = key else { return }
        rect = r
        Juice.shared.setTarget(k, r)
    }
}

/// A number that counts up to its new value (after the flock lands) instead of jumping.
struct TickNumber: View {
    let value: Int
    let size: CGFloat
    var delay: Double = 0.6
    /// Flock key of the counter: with a hold on it the number waits for the first icon to land.
    var key: String? = nil
    @State private var shown: Int?
    @State private var gen = 0

    var body: some View {
        GameText(fmt(shown ?? value), size: size)
            .onAppear {
                if let h = Juice.shared.held(key), h.amount < value { shown = h.amount; wait(h.until) } else { shown = value }
            }
            .onChange(of: value) { v in
                if let h = Juice.shared.held(key), v > (shown ?? v) { wait(h.until); return }
                tick(to: v, after: delay)
            }
            .onReceive(NotificationCenter.default.publisher(for: Juice.landed)) { n in
                guard let k = key, n.object as? String == k, let s = shown, s < value else { return }
                tick(to: value, after: 0)
            }
    }

    /// If the flock never comes (the popup was closed first), the number catches up when the hold runs out.
    private func wait(_ until: Date) {
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, until.timeIntervalSinceNow) + 0.05) {
            if let s = shown, s < value, Juice.shared.held(key) == nil { tick(to: value, after: 0) }
        }
    }

    private func tick(to v: Int, after: Double) {
        let from = shown ?? v
        gen += 1
        let g = gen
        guard v > from, !Juice.muted else { shown = v; return }
        let steps = 12
        for s in 1...steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + after + Double(s) * 0.04) {
                guard g == gen else { return }
                shown = from + (v - from) * s / steps
            }
        }
    }
}

// MARK: - sparks

/// Sparkles from Igor's sheet bursting out of a point; half of them take the colour of what popped.
struct SparkBurst: View {
    let center: CGPoint
    let size: CGFloat
    var tint: Color = .white
    var count = 10
    var duration = 0.6
    @State private var go = false
    private static let kinds = ["spk_star4", "spk_twinkle", "spk_dust", "spk_star6", "spk_orb"]

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { k in
                let a = Double(k) / Double(count) * 2 * .pi + Double(k % 3) * 0.35
                let d = size * (0.5 + CGFloat(k % 4) * 0.16)
                let s = size * (0.16 + CGFloat((k * 7) % 5) * 0.035)
                Sprite(Self.kinds[k % Self.kinds.count])
                    .colorMultiply(k % 2 == 0 ? tint : .white)
                    .frame(width: s, height: s)
                    .rotationEffect(.degrees(go ? Double(60 + k * 25) : 0))
                    .scaleEffect(go ? 0.35 : 1)
                    .opacity(go ? 0 : 1)
                    .position(x: center.x + (go ? CGFloat(cos(a)) * d : 0),
                              y: center.y + (go ? CGFloat(sin(a)) * d - size * 0.12 : 0))
            }
        }
        .allowsHitTesting(false)
        .onAppear { withAnimation(.easeOut(duration: duration)) { go = true } }
    }
}

// MARK: - idle life

/// Now and then a glint (spk_streak) sweeps across the view, clipped to its picture.
struct Shine: ViewModifier {
    var active = true
    var every: ClosedRange<Double> = 4...9
    @ObservedObject private var j = JuiceLife.shared
    @State private var x: CGFloat = -1

    func body(content: Content) -> some View {
        let run = active && j.alive && !Juice.skip.contains("shine")
        content
            .overlay {
                // Only a view that can glint right now carries the streak and its mask (one kind per board, not all 36 items).
                if run {
                    GeometryReader { g in
                        Sprite("spk_streak")
                            .frame(width: g.size.width * 0.8, height: g.size.height * 0.8)
                            .position(x: g.size.width * (0.5 + x * 0.75), y: g.size.height * (0.5 - x * 0.45))
                            .opacity(abs(x) < 0.95 ? 0.85 : 0)
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                }
            }
            // The loop lives and dies with the view and restarts when `active` or the rest state changes.
            .task(id: run) {
                guard run else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: UInt64(Double.random(in: every) * 1_000_000_000))
                    if Task.isCancelled { return }
                    x = -1
                    try? await Task.sleep(nanoseconds: 30_000_000)
                    withAnimation(.easeInOut(duration: 0.7)) { x = 1 }
                }
            }
    }
}

/// Gentle pulse from the bottom edge (the idle hint on a board item).
struct Nudge: ViewModifier {
    var active: Bool
    var amount: CGFloat = 0.07
    @State private var on = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(on ? 1 + amount : 1, anchor: .bottom)
            .modifier(Loop(active: active, period: 0.75, on: $on))
    }
}

/// A small hop every few seconds while something new waits behind a button.
struct Hop: ViewModifier {
    var active: Bool
    @ObservedObject private var j = JuiceLife.shared
    @State private var up = false

    func body(content: Content) -> some View {
        let run = active && j.alive && !Juice.skip.contains("hop")
        content
            .offset(y: up ? -6 : 0)
            .task(id: run) {
                guard run else { up = false; return }
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: UInt64(Double.random(in: 2.8...4.2) * 1_000_000_000))
                    if Task.isCancelled { return }
                    withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { up = true }
                    try? await Task.sleep(nanoseconds: 160_000_000)
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) { up = false }
                }
            }
    }
}

/// Candle light on the room: a soft, uneven flicker; faster and deeper as the dragon stirs.
struct Flicker: ViewModifier {
    var tension: Double          // 0 calm ... 1 about to wake
    var active: Bool
    @ObservedObject private var j = JuiceLife.shared
    @State private var b: Double = 0

    func body(content: Content) -> some View {
        let run = active && j.alive && !Juice.skip.contains("flicker")
        // Five moods: the loop restarts with the new pace whenever the dragon's sleep changes.
        let mood = Int((max(0, min(1, tension)) * 4).rounded())
        content
            .brightness(b)
            .task(id: run ? mood : -1) {
                guard run else { withAnimation(.easeOut(duration: 0.3)) { b = 0 }; return }
                let tense = Double(mood) / 4
                let wait = 1.6 - 1.2 * tense
                let amp = 0.012 + 0.04 * tense * tense
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: UInt64(Double.random(in: wait * 0.6...wait) * 1_000_000_000))
                    if Task.isCancelled { return }
                    withAnimation(.easeInOut(duration: max(0.18, wait * 0.5))) { b = Double.random(in: -amp...amp * 0.5) }
                }
            }
    }
}

/// A few glittering dust motes drifting up through the air (paused when the game rests).
struct Motes: View {
    let rect: CGRect
    var count = 5
    @ObservedObject private var j = JuiceLife.shared

    var body: some View {
        ZStack {
            if j.alive && !Juice.skip.contains("motes") {
                ForEach(0..<count, id: \.self) { k in
                    Mote(start: CGPoint(x: rect.minX + rect.width * CGFloat((k * 37) % 100) / 100,
                                        y: rect.maxY - rect.height * CGFloat((k * 23) % 40) / 100),
                         rise: rect.height * 0.5, period: 5 + Double(k % 3) * 1.3, delay: Double(k) * 0.9)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.6), value: j.alive)
        .allowsHitTesting(false)
    }
}

private struct Mote: View {
    let start: CGPoint
    let rise: CGFloat
    let period: Double
    let delay: Double
    @State private var on = false

    var body: some View {
        Sprite("spk_twinkle")
            .frame(width: 12, height: 12)
            .opacity(on ? 0 : 0.75)
            .position(x: start.x + (on ? 14 : 0), y: start.y - (on ? rise : 0))
            .onAppear {
                withAnimation(.easeOut(duration: period).delay(delay).repeatForever(autoreverses: false)) { on = true }
            }
    }
}

extension View {
    func juiceTarget(_ key: String?) -> some View { modifier(JuiceTarget(key: key)) }
    func shine(_ active: Bool = true, every: ClosedRange<Double> = 4...9) -> some View { modifier(Shine(active: active, every: every)) }
    func nudge(_ active: Bool, amount: CGFloat = 0.07) -> some View { modifier(Nudge(active: active, amount: amount)) }
    func hop(_ active: Bool) -> some View { modifier(Hop(active: active)) }
}
