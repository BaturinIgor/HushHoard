//
//  LevelView.swift
//  One level: the sleeping dragon on top of the bookcase, shelves with 3 front slots and a dimmed
//  layer behind, drag or tap-tap to move, triples fly to the dragon. Everything fits the screen.
//

import SwiftUI

struct LevelScreen: View {
    let level: Int
    @StateObject private var session: GameSession

    init(level: Int) {
        self.level = level
        _session = StateObject(wrappedValue: GameSession(def: RC.tuned(LevelGen.level(level)), pity: Player.shared.pity(level: level)))
    }

    var body: some View { LevelView(level: level, session: session) }
}

/// Geometry of the board, computed once per size.
struct BoardGeo {
    var low = false
    var sw: CGFloat = 100, sh: CGFloat = 80, gx: CGFloat = 0, gy: CGFloat = 0, gap: CGFloat = 4
    var cols = 3, rows = 3
    var keeper = CGRect.zero
    var barY: CGFloat = 0
    var hudY: CGFloat = 0

    func shelfRect(_ i: Int) -> CGRect {
        let c = i % cols, r = i / cols
        return CGRect(x: gx + CGFloat(c) * (sw + gap), y: gy + CGFloat(r) * sh, width: sw, height: sh)
    }

    /// Centre and size of an item: front row (back == false) or the dimmed layer behind.
    func item(_ i: Int, pos: Int, back: Bool) -> (CGPoint, CGFloat) {
        let r = shelfRect(i)
        // Three slots spread over the whole compartment so neighbours never overlap;
        // the back layer is smaller and sits higher, peeking over the front row.
        let size = back ? sw * 0.21 : sw * 0.285   // neighbours never touch; back row fully above the front row
        let cx = r.minX + sw * (0.07 + 0.86 * (CGFloat(pos) + 0.5) / 3)
        // The shallow cell's floor is higher up (its front lip is thicker).
        let bottom = r.minY + sh * (back ? 0.49 : (low ? 0.83 : 0.885))
        return (CGPoint(x: cx, y: bottom - size / 2), size)
    }

    func shelf(at p: CGPoint) -> Int? {
        let c = Int(floor((p.x - gx) / (sw + gap))), r = Int(floor((p.y - gy) / sh))
        guard c >= 0, c < cols, r >= 0, r < rows else { return nil }
        return r * cols + c
    }

    func pos(at p: CGPoint, shelf i: Int) -> Int {
        let r = shelfRect(i)
        let lx = (p.x - r.minX) / sw
        return max(0, min(2, Int(floor((lx - 0.07) / 0.86 * 3))))
    }

    static func make(size: CGSize, top: CGFloat, bottom: CGFloat, rows: Int, cols: Int, shelfArt: String) -> BoardGeo {
        var g = BoardGeo()
        g.rows = rows; g.cols = cols
        g.low = shelfArt == "shelf_low"
        let ratio = Art.aspectInv(shelfArt) // h / w of one compartment
        let keeperRatio = Art.aspectInv("keeper_sleep")
        let colW = min(size.width - 32, 560)
        let hudH: CGFloat = 70, barH: CGFloat = 96
        let availH = size.height - top - bottom - hudH - barH - 12
        var sw = (colW - CGFloat(cols - 1) * g.gap) / CGFloat(cols)
        func need(_ w: CGFloat) -> CGFloat {
            let gw = w * CGFloat(cols) + CGFloat(cols - 1) * g.gap
            return gw * 0.80 * keeperRatio * 0.84 + CGFloat(rows) * w * ratio
        }
        while need(sw) > availH && sw > 40 { sw -= 2 }
        g.sw = sw; g.sh = sw * ratio
        let gw = sw * CGFloat(cols) + CGFloat(cols - 1) * g.gap
        // Tall phones: spend spare height on a bigger dragon (up to the full board width), then centre.
        let shelvesH = CGFloat(rows) * g.sh
        let maxKw = min(gw * 1.0, (availH - shelvesH) / (keeperRatio * 0.84))
        let kw = max(gw * 0.80, maxKw), kh = kw * keeperRatio
        let block = kh * 0.84 + shelvesH
        let free = max(0, availH - block)
        g.hudY = top + hudH / 2
        g.gy = top + hudH + free * 0.5 + kh * 0.84
        g.gx = (size.width - gw) / 2
        g.keeper = CGRect(x: (size.width - kw) / 2, y: g.gy - kh * 0.88, width: kw, height: kh)
        g.barY = g.gy + CGFloat(rows) * g.sh + barH / 2 + 4
        return g
    }
}

private struct Fly: Identifiable { let id: Int; let kind: String; let from: CGPoint; let size: CGFloat; let delay: Double; var gather: CGPoint? = nil }
private struct Burst: Identifiable { let id = UUID(); let rect: CGRect; let combo: Int }
private struct Spark: Identifiable { let id = UUID(); let center: CGPoint; let size: CGFloat; let tint: Color; let count: Int }
private struct Ring: Identifiable { let id = UUID(); let center: CGPoint; let size: CGFloat }

struct LevelView: View {
    let level: Int
    @ObservedObject var session: GameSession
    @ObservedObject private var player = Player.shared

    @State private var selected: Slot?
    @State private var dragging: Slot?
    @State private var drag = DragPoint()   // not observed here: only DraggedItem redraws
    @State private var flies: [Fly] = []
    @State private var bursts: [Burst] = []
    @State private var comboText: String?
    @State private var comboBadge = 1
    @State private var iceBreaks: [Burst] = []
    @State private var sparks: [Spark] = []
    @State private var idleHint: Slot?        // a good move, nudged after 5 s without a touch
    @State private var idleGen = 0
    @State private var hintSlot: Slot?
    @State private var landing: [Int: CGPoint] = [:]
    @State private var dragonHappy = false
    @State private var showEnd = false
    @State private var cheer = false
    @State private var started = Date()
    @State private var boostersUsed = 0
    @State private var winResult: WinResult?
    @State private var noiseFloat: (text: String, id: Int)?
    @State private var intro: String?
    @State private var leaving = false
    @State private var starterForContinue = false
    @Environment(\.scenePhase) private var phase
    static let autoMove = Notification.Name("hush.autoMove")
    /// Levels whose ad rescue was used this session (a retry doesn't bring it back).
    static var adRescued = Set<Int>()
    private var adRescueUsed: Bool { Self.adRescued.contains(level) }
    /// Free rescue on the first levels and on rest levels after a boss.
    private var freeRescue: Bool { level <= RC.int("free_rescue_until") || ((level - 1) % 20 >= 15 && level % 20 != 0) }
    @State private var paused = false
    @State private var tripleCredit = 0      // triples already counted (undo can't count one twice)
    @State private var triplesPending = 0     // credited to live layers when the level ends
    @State private var lastTriples = 0
    /// Items the hoard pile already shows: it grows when the flying triple LANDS, not when the move is made.
    @State private var hoardShown = 0
    @State private var pileBump = false
    @State private var gulp = false
    /// A short answer to the last move on the dragon's face: "content" after a triple, "wary" after a noisy move.
    /// Both pictures are the sleeping pose with another face, so the cross-fade does not move the body.
    @State private var mood: (name: String, id: Int)?
    @State private var rings: [Ring] = []
    @ObservedObject private var ads = Ads.shared

    private var def: LevelDef { session.def }
    /// The board rule of this level, for analytics (tuning the new rules needs it).
    private var ruleName: String {
        let s = def.shelves
        if s.contains(where: { $0.web }) { return "web" }
        if s.contains(where: { $0.fuse > 0 }) { return "bomb" }
        if s.contains(where: { $0.cage }) { return "cage" }
        if s.contains(where: { $0.front.contains { $0?.kind == Rules.rainbow } || $0.backs.contains { $0.contains { $0?.kind == Rules.rainbow } } }) { return "rainbow" }
        return "none"
    }

    var body: some View {
        GeometryReader { g in
            let geo = BoardGeo.make(size: g.size, top: 6, bottom: 4,
                                    rows: def.rows, cols: def.cols, shelfArt: def.shelfArt)
            ZStack(alignment: .topLeading) {
                Backdrop(Player.shared.save.background.isEmpty ? def.background : "bg_" + Player.shared.save.background)
                    .modifier(Flicker(tension: session.noiseFraction, active: session.state == .playing))
                Motes(rect: CGRect(x: 16, y: geo.keeper.minY - geo.keeper.height * 0.2,
                                   width: g.size.width - 32, height: geo.keeper.height * 1.1))
                    .frame(width: g.size.width, height: g.size.height)
                hud(geo, width: g.size.width)
                keeper(geo)
                hoardPile(geo)
                shelves(geo)
                items(geo)
                overlays(geo)
                fx(geo)
                hintGlove(geo)
                bar(geo, width: g.size.width)
                if let d = dragging, let it = session.shelves[safe: d.shelf]?.front[d.pos] {
                    DraggedItem(kind: it.kind, size: geo.sw * 0.31, drag: drag)
                        .allowsHitTesting(false)
                        .zIndex(30)
                }
                if let t = comboText {
                    HStack(spacing: 6) {
                        Sprite("fx_combo_\(comboBadge)").frame(width: 58, height: 58)
                        GameText(t, size: 32, color: Color(red: 1, green: 0.86, blue: 0.35), title: true)
                    }
                        .frame(width: g.size.width - 32)
                        .position(x: g.size.width / 2, y: geo.keeper.midY)
                        .transition(.scale.combined(with: .opacity))
                        .allowsHitTesting(false)
                        .zIndex(40)
                }
                if showEnd { endPopup(width: min(g.size.width - 32, 380)).zIndex(50) }
                if showEnd, session.state == .won {
                    // The coin counter again, above the win scroll (the scroll hides the top bar on small phones):
                    // the won coins fly into it and it counts up.
                    CurrencyPill(icon: "ico_gold", value: fmt(player.save.coins), width: 96, amount: player.save.coins, key: "coins")
                        .position(x: g.size.width - 16 - 48, y: geo.hudY)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                        .zIndex(51)
                }
                if paused && !showEnd {
                    let pw = min(g.size.width - 32, 360)
                    Popup(width: pw) {
                        GameText(L("pause"), size: 28, color: Theme.cream, title: true)
                        Sprite("keeper_sleep").frame(width: pw * 0.6, height: pw * 0.24)
                        if Player.shared.save.streak > 0 {
                            GameText(L("pause_streak", Player.shared.save.streak), size: 14, color: Theme.ink, outline: Theme.cream, lines: 2)
                                .frame(width: pw * 0.73 - 24)
                        }
                        ArtButton(art: "btn_green", title: L("resume"), width: pw * 0.73 - 24, height: 64) {
                            withAnimation(.easeInOut(duration: 0.2)) { paused = false }
                        }
                        ArtButton(art: "btn_wood", title: L("home"), width: pw * 0.73 - 24, height: 54) {
                            guard !leaving else { return }   // a double tap must not count two losses
                            leaving = true
                            Track.log("level_quit", ["level": level, "moves": session.moves, "noise": session.noise])
                            if session.moves > 0 { Player.shared.lose() }
                            flushTriples()
                            Router.shared.go(.hall)
                        }
                        ArtButton(art: "btn_wood", title: L("retry"), icon: "ico_retry", width: pw * 0.73 - 24, height: 54) {
                            guard !leaving else { return }
                            leaving = true
                            Track.log("level_restart", ["level": level, "moves": session.moves])
                            if session.moves > 0 { Player.shared.lose() }
                            flushTriples()
                            Router.shared.replay(level)
                        }
                    }
                    .transition(.opacity)
                    .zIndex(48)
                }
                if let m = intro, !showEnd {
                    IntroCard(mechanic: m, width: min(g.size.width - 32, 360)) {
                        Player.shared.update { $0.seenIntros.append(m) }
                        Track.log("intro_seen", ["mechanic": m, "level": level])
                        withAnimation(.easeInOut(duration: 0.25)) { intro = Intro.first(for: def, seen: Player.shared.save.seenIntros) }
                    }
                    .transition(.opacity)
                    .zIndex(45)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .coordinateSpace(name: "board")
        }
        .onAppear {
            started = Date()
            hoardShown = session.totalItems - session.itemsLeft
            Art.warm(["spk_dust", "spk_orb", "spk_ring", "spk_star4", "spk_star6", "spk_streak", "spk_twinkle",
                      "keeper_happy", "keeper_stir", "keeper_wake_1", "keeper_awake", "keeper_wary", "keeper_content", "keeper_startled", "fx_alert", "fx_ice_1", "fx_ice_2",
                      "glow_cell", "glow_coins", "fx_hoard_pile_1", "fx_hoard_pile_2", "fx_hoard_pile_3",
                      "fx_combo_1", "fx_combo_2", "fx_combo_3"],
                     tints: Self.kinds(on: session.shelves))
            if session.state != .playing { dragonHappy = session.state == .won; showEnd = true }
            if level <= 2, let m = LevelGen.solution(def)?.first { hintSlot = Slot(shelf: m.0, pos: m.1) }
            Track.levelStart(level, items: session.totalItems, noise: def.noise)
            if session.pity > 0, session.moves == 0 {
                Track.log("pity", ["level": level, "extra": session.pity, "fails": Player.shared.save.failCount])
                Router.shared.say(L("pity_note"))
            } else if def.lightSleep, session.moves == 0 {
                Router.shared.say(L("light_sleep"))
            }
            Sound.shared.music(def.isBoss ? .boss : .level)
            intro = Intro.first(for: def, seen: Player.shared.save.seenIntros)
            armIdleHint()
        }
        // Perf and storyboard tests play the hint move through the real UI path (fly, sparks, sounds).
        .onReceive(NotificationCenter.default.publisher(for: LevelView.autoMove)) { _ in
            guard session.state == .playing, !paused, intro == nil, let m = session.hintMove() else { return }
            doMove(m.0, to: m.1, pos: nil)
        }
        .onReceive(Store.shared.$granted) { g in
            // Bought the rescue bag (or the starter chest opened by the paid-continue button) from the lose screen: continue the level right away.
            guard let g, g.item == .rescue || (g.item == .starter && starterForContinue), session.state == .woke || session.state == .stuck else { return }
            let price = Player.continuePrice(session.continues)
            guard Player.shared.spend(price) else { return }
            Track.spend("coins", price, on: "continue_auto")
            session.continues += 1
            doRescue(refund: price)
        }
        .onChange(of: phase) { p in
            if p == .background { flushTriples() }   // iOS may end the app in the background
            // A drag the system cancelled (call banner, app switcher) never reports its end: let the item go home.
            if p != .active { dropDrag() }
        }
        .onChange(of: paused) { on in if on { dropDrag() } }
        .onChange(of: session.itemsLeft) { left in
            let done = session.totalItems - left
            if done < hoardShown { hoardShown = done; return }          // undo: the pile gives the triple back at once
            if Juice.muted { hoardShown = done; return }
            // Whatever cleared the items (a triple, a rescue), the pile takes them when the flight ends.
            DispatchQueue.main.asyncAfter(deadline: .now() + FlyView.arrive) { hoardArrive() }
        }
        .onChange(of: session.state) { st in
            guard st != .playing else { return }
            let result = st == .won ? "win" : (st == .woke ? "woke" : "stuck")
            if st != .won { flushTriples() }
            if st != .won {
                Track.log("level_fail", ["level": level, "reason": result, "left": session.itemsLeft,
                                         "cleared_pct": Int(100 * (1 - Double(session.itemsLeft) / Double(max(1, session.totalItems)))),
                                         "rescued": session.rescued ? 1 : 0, "continues": session.continues,
                                         "rule": ruleName, "tail": def.tail ? 1 : 0])
            }
            Track.levelEnd(level, result: result, moves: session.moves, noise: session.noise,
                           boosters: boostersUsed, seconds: Int(Date().timeIntervalSince(started)))
            if st == .won {
                dragonHappy = true
                let stars = session.stars
                let coins = Player.winCoins(level: level, stars: stars) * (def.isBoss ? 2 : 1)
                let isNew = level == Player.shared.save.level
                let piggyBefore = Player.shared.save.piggy
                // Supplies count the win at the level it was played on; triples are credited after the
                // win, so the level that unlocks the quest already earns pearls.
                Player.shared.onWin(stars: stars, boosters: boostersUsed)
                // The coin counter keeps the old amount until the won coins fly into it from the win scroll.
                Juice.shared.hold("coins", showing: Player.shared.save.coins, seconds: 4.4)
                let r = Player.shared.win(level: level, coins: coins, stars: stars)
                flushTriples()
                GC.report()
                Player.shared.addEventPoints(isNew ? stars : r.stars)   // replays only count new stars
                if def.isBoss { Track.log("chapter_done", ["chapter": def.chapter, "level": level]) }
                if def.isBoss { Review.happy("boss") } else if Player.shared.save.streak == 5 { Review.happy("streak5") }
                winResult = WinResult(coins: coins, stars: stars, gained: r.stars, streak: Player.shared.save.streak,
                                   streakCoins: r.streakReward?.coins ?? 0, streakBoosters: r.streakReward?.boosters ?? [:],
                                   gainedPiggy: Player.shared.save.piggy > piggyBefore,
                                   pearls: Player.shared.expOn ? tripleCredit : 0)
                Track.earn("coins", coins, from: "level_win")
                Track.log("level_stars", ["level": level, "stars": stars, "streak": Player.shared.save.streak])
                Haptic.win()
                Sound.shared.duck(3)
                Sound.shared.play(.fanfare)
            } else {
                Haptic.thud()
                Sound.shared.play(.fail)
            }
            // Dragon finale: the keeper wakes happy and bounces before the popup slides in.
            if st == .won { withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) { cheer = true } }
            DispatchQueue.main.asyncAfter(deadline: .now() + (st == .won ? 1.3 : 0.5)) {
                withAnimation(.easeOut(duration: 0.25)) { showEnd = true }
            }
        }
    }

    /// Forgets a drag that will never end (cancelled by the system or by the pause popup).
    private func dropDrag() {
        guard dragging != nil else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { dragging = nil; landing.removeAll() }
    }

    // MARK: top bar

    private func hud(_ geo: BoardGeo, width: CGFloat) -> some View {
        let plateW: CGFloat = def.isBoss ? 128 : 108
        let meterW = min(width - 32 - 128 - 100 - 36, 210)   // same on boss levels, so the meter never shifts
        return HStack(spacing: 0) {
            Button(action: { withAnimation(.easeInOut(duration: 0.2)) { paused = true } }) {
                // Pause / exit: the plate carries a pause icon so the way out is visible.
                ZStack {
                    if def.isBoss {
                        // Red-gold boss plaque (skull on the left), pause icon on the right.
                        Sprite("plaque_boss")
                        HStack(spacing: 0) {
                            Spacer().frame(width: 34)
                            GameText(L("boss_n", level), size: 13).frame(width: 64)
                            Sprite("act_pause").frame(width: 22, height: 22)
                        }
                    } else {
                        Stretch("plate", cap: 0.3)
                        HStack(spacing: 2) {
                            Sprite("act_pause").frame(width: 24, height: 24)
                            GameText(L("level_short", level), size: 14)
                                .frame(width: 74)
                        }
                    }
                }
                .frame(width: plateW, height: def.isBoss ? 43 : 40)
            }
            .buttonStyle(PressStyle())
            .disabled(session.state != .playing)   // not during the win finale
            .accessibilityLabel(Text(L("pause")))
            .frame(width: 128, alignment: .leading)   // same slot on boss and normal levels: the meter never moves
            Spacer(minLength: 0)
            NoiseMeter(fraction: session.noiseFraction, width: meterW, value: session.noise, limit: session.maxNoise)
                .overlay(alignment: .bottom) {
                    if let f = noiseFloat {
                        GameText(f.text, size: 18, color: f.text.hasPrefix("+") ? Color(red: 1, green: 0.55, blue: 0.45) : Color(red: 0.6, green: 1, blue: 0.6))
                            .offset(y: 22)
                            .id(f.id)
                            .transition(.opacity)
                    }
                }
            Spacer(minLength: 0)
            CurrencyPill(icon: "ico_gold", value: fmt(player.save.coins), width: 96, amount: player.save.coins, key: "coins")
        }
        .frame(width: width - 32)
        .overlay(alignment: .bottomTrailing) {
            // Boss tail sweep: moves left until the top row slides right. Under the coins, inside the margins.
            if let n = session.tailIn, session.state == .playing {
                ZStack {
                    Stretch("plate", cap: 0.3)
                    GameText(L("tail_in", n), size: 13).frame(width: 84)
                }
                .frame(width: 96, height: 30)
                .offset(y: 34)
                .transition(.opacity)
            }
        }
        .position(x: width / 2, y: geo.hudY)
    }

    // MARK: dragon

    private func keeper(_ geo: BoardGeo) -> some View {
        let f = session.noiseFraction
        // One picture per mood (Gemini frames differ in pose, so swapping them makes the dragon jump);
        // moods cross-fade, and life comes from a slow breathing scale.
        let name: String = dragonHappy ? "keeper_happy"
            : session.state == .woke ? "keeper_awake"
            : session.state == .playing && session.maxNoise >= 5 && session.noise >= session.maxNoise - 1 ? "keeper_wake_1"   // one more sound and he is up
            : f >= 0.6 ? "keeper_stir"
            : mood?.name ?? (f >= 0.4 ? "keeper_wary" : "keeper_sleep")
        return ZStack {
            Sprite(name)
                .frame(width: geo.keeper.width, height: geo.keeper.height)
                .id(name)
                .transition(.opacity)
            // A noisy move: a startled mark pops over his head for a moment (Igor's effect sheet).
            if mood?.name == "keeper_startled" {
                Sprite("fx_alert")
                    .frame(width: geo.keeper.width * 0.15, height: geo.keeper.width * 0.15)
                    .offset(x: -geo.keeper.width * 0.3, y: -geo.keeper.height * 0.52)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.28), value: name)
        .animation(.spring(response: 0.22, dampingFraction: 0.5), value: mood?.id)
        .modifier(Breathe(active: session.state == .playing && !paused && !showEnd && intro == nil))
        // A triple lands in the hoard: the same picture gives a small pleased gulp (no frame swap).
        .scaleEffect(x: gulp ? 1.03 : 1, y: gulp ? 0.96 : 1, anchor: .bottom)
        .scaleEffect(cheer ? 1.12 : 1, anchor: .bottom)
        .position(x: geo.keeper.midX, y: geo.keeper.midY)
        .allowsHitTesting(false)
        .zIndex(3)
    }

    /// Centre of the hoard pile: where sorted triples fly to.
    /// Every item kind on the board, front and back rows.
    static func kinds(on shelves: [Shelf]) -> [String] {
        var out = Set<String>()
        for shelf in shelves {
            for item in shelf.front { if let item { out.insert(item.kind) } }
            for row in shelf.backs { for item in row { if let item { out.insert(item.kind) } } }
        }
        return Array(out)
    }

    static func pilePoint(_ geo: BoardGeo) -> CGPoint {
        let w = geo.keeper.width * 0.24
        return CGPoint(x: geo.keeper.minX + w * 0.45, y: geo.keeper.maxY - geo.keeper.height * 0.2 - w * 0.4)
    }

    private func showMood(_ name: String, for seconds: Double) {
        guard !Juice.muted else { return }
        let n = (mood?.id ?? 0) + 1
        mood = (name, n)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { if mood?.id == n { mood = nil } }
    }

    /// The flying items reach the hoard: the pile takes them in (and may grow a stage), the dragon gulps, a ring pops.
    private func hoardArrive() {
        let done = session.totalItems - session.itemsLeft
        guard done > hoardShown else { return }
        guard !Juice.muted else { hoardShown = done; return }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) { hoardShown = done }
        let ring = Ring(center: Self.pilePoint(lastGeo), size: lastGeo.keeper.width * 0.3)
        rings.append(ring)
        withAnimation(.spring(response: 0.14, dampingFraction: 0.5)) { pileBump = true; gulp = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.5)) { pileBump = false; gulp = false }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { rings.removeAll { $0.id == ring.id } }
        Sound.shared.play(.coin, volume: 0.35)
        Haptic.soft()
        showMood("keeper_content", for: 1.1)
    }

    /// Pile of treasure next to the dragon grows as the level is cleared.
    private func hoardPile(_ geo: BoardGeo) -> some View {
        let total = max(1, session.totalItems)
        let p = Double(hoardShown) / Double(total)
        let stage = p >= 0.9 ? 4 : p >= 0.62 ? 3 : p >= 0.3 ? 2 : p > 0 ? 1 : 0
        let w = geo.keeper.width * 0.24
        return ZStack {
            if stage > 0 {
                Sprite("fx_hoard_pile_\(stage)")
                    .id(stage)
                    .transition(.scale(scale: 0.5, anchor: .bottom).combined(with: .opacity))
            }
        }
        .frame(width: w, height: w * 0.8, alignment: .bottom)
        .scaleEffect(pileBump ? 1.12 : 1, anchor: .bottom)
        .position(Self.pilePoint(geo))
        .animation(.spring(response: 0.45, dampingFraction: 0.55), value: stage)
        .allowsHitTesting(false)
        .zIndex(2.5)
    }

    /// Golden glove pointing at the first good move on the first levels.
    @ViewBuilder
    private func hintGlove(_ geo: BoardGeo) -> some View {
        // Level 1: the glove leads the first three moves; level 2: the first one.
        if hintSlot != nil, session.state == .playing, !showEnd,
           (level == 1 && session.moves < 3) || session.moves == 0,
           let h = session.moves == 0 ? hintSlot : session.hintMove()?.0 {
            let (c, size) = geo.item(h.shelf, pos: h.pos, back: false)
            Sprite("fx_hint_1")
                .frame(width: size * 1.5, height: size * 1.5)
                .bob(10, period: 0.6)
                .position(x: c.x + size * 0.7, y: c.y + size * 0.95)
                .allowsHitTesting(false)
                .zIndex(7)
        }
    }

    // MARK: shelves

    private func shelves(_ geo: BoardGeo) -> some View {
        ForEach(session.shelves.indices, id: \.self) { i in
            let r = geo.shelfRect(i)
            let s = session.shelves[i]
            ZStack {
                Sprite(def.shelfArt)
                if s.ice > 0 {
                    // One frost block over each front slot: whole at two layers, cracked at one.
                    HStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { _ in
                            Sprite(s.ice == 1 ? "frost_2" : "frost_1").frame(width: r.width * 0.29, height: r.height * 0.9)
                        }
                    }
                    .opacity(s.ice == 1 ? 0.8 : 0.92)
                    .zIndex(5)
                }
                if s.locked {
                    Sprite("lock_overlay")
                        .frame(width: r.width * 0.92, height: r.height * 0.86)
                        .modifier(Shake(active: false))
                        .zIndex(6)
                        .transition(.scale(scale: 1.6).combined(with: .opacity))
                }
            }
            .frame(width: r.width, height: r.height)
            // Touch area = this shelf only. (contentShape after .position made every shelf cover the
            // whole screen, so the last shelf swallowed taps on the pause button.)
            .contentShape(Rectangle())
            .onTapGesture { tapShelf(i) }
            .position(x: r.midX, y: r.midY)
        }
    }

    /// Web, cage bars and bombs: drawn over the items of their shelves.
    private func overlays(_ geo: BoardGeo) -> some View {
        ForEach(session.shelves.indices.filter { let s = session.shelves[$0]; return s.web || s.cage || s.fuse > 0 }, id: \.self) { i in
            let r = geo.shelfRect(i)
            let s = session.shelves[i]
            ZStack {
                if s.cage {
                    Sprite("blocker_cage").frame(width: r.width * 0.9, height: r.height * 0.84).offset(y: r.height * 0.03)
                        .transition(.opacity)
                }
                if s.web {   // torn by a triple next door
                    Sprite("blocker_cobweb").frame(width: r.width * 0.9, height: r.height * 0.86).opacity(0.94)
                        .transition(.opacity)
                }
                if s.fuse > 0 {   // bomb with its fuse count, top-right corner
                    ZStack {
                        Sprite("piece_bomb").frame(width: r.width * 0.26, height: r.width * 0.26)
                        GameText("\(s.fuse)", size: max(14, r.width * 0.13)).offset(x: r.width * 0.02, y: r.width * 0.03)
                    }
                    .modifier(Shake(active: s.fuse <= 2 && session.state == .playing))
                    .offset(x: r.width * 0.36, y: -r.height * 0.47)   // on the cell's top frame: never over an item
                    .transition(.opacity)
                }
            }
            .frame(width: r.width, height: r.height)
            .position(x: r.midX, y: r.midY)
            .allowsHitTesting(false)
            .zIndex(3)
        }
    }

    // MARK: items

    private struct Placed: Identifiable { let item: Item; let slot: Slot; let back: Bool; var id: Int { item.id } }

    private var placed: [Placed] {
        var out: [Placed] = []
        for (i, s) in session.shelves.enumerated() {
            if let layer = s.backs.first {
                for k in 0..<3 { if let it = layer[k] { out.append(Placed(item: it, slot: Slot(shelf: i, pos: k), back: true)) } }
            }
            for k in 0..<3 { if let it = s.front[k] { out.append(Placed(item: it, slot: Slot(shelf: i, pos: k), back: false)) } }
        }
        return out
    }

    /// One treasure kind per board glints now and then: a legendary one if the board has it.
    private var shineKind: String {
        let kinds = Set(session.shelves.flatMap { $0.front.compactMap { $0?.kind } })
        return kinds.filter { $0.hasPrefix("lg_") }.sorted().first ?? kinds.sorted().last ?? ""
    }

    private func items(_ geo: BoardGeo) -> some View {
        let glint = shineKind   // once per board, not once per item
        return ForEach(placed) { p in
            let (c, size) = geo.item(p.slot.shelf, pos: p.slot.pos, back: p.back)
            let isSel = selected == p.slot && !p.back
            let isDrag = dragging == p.slot && !p.back
            let shelf = session.shelves[p.slot.shelf]
            let covered = p.back && shelf.hidden
            let chained = !p.back && shelf.chains[p.slot.pos] > 0
            ZStack {
                Sprite(covered ? "cloth_cover" : p.item.kind)
                    .brightness(p.back && !covered ? -0.3 : 0)
                    .saturation(p.back ? 0.55 : 1)
                    .opacity(shelf.locked ? 0.55 : 1)
                    .shine(!p.back && !covered && p.item.kind == glint && session.state == .playing, every: 5...11)
                if chained {
                    Sprite("blocker_chains").scaleEffect(1.12).transition(.scale(scale: 1.5).combined(with: .opacity))
                }
            }
                .frame(width: size, height: size)
                .nudge(idleHint == p.slot && !p.back && !isSel)
                .scaleEffect(isSel ? 1.14 : 1, anchor: .bottom)
                .offset(y: isSel ? -size * 0.14 : 0)
                .opacity(isDrag ? 0 : 1)
                .position(landing[p.item.id] ?? c)
                .zIndex(p.back ? 1 : 2)
                .allowsHitTesting(!p.back && !shelf.pickBlocked && !chained)
                .gesture(dragGesture(p.slot, geo: geo))
                .animation(.spring(response: 0.3, dampingFraction: 0.82), value: c)
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: isSel)
                .transition(.scale.combined(with: .opacity))
        }
    }

    private func dragGesture(_ slot: Slot, geo: BoardGeo) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("board"))
            .onChanged { v in
                guard session.canPick(slot) else { return }
                if dragging == nil && hypot(v.translation.width, v.translation.height) > 8 {
                    // Keep the point where the finger grabbed the item, so it doesn't jump under the finger.
                    let (c, _) = geo.item(slot.shelf, pos: slot.pos, back: false)
                    drag.grab = CGSize(width: c.x - v.startLocation.x, height: c.y - v.startLocation.y)
                    dragging = slot
                    selected = nil
                    Haptic.tap()
                }
                if dragging != nil { drag.p = CGPoint(x: v.location.x + drag.grab.width, y: v.location.y + drag.grab.height) }
            }
            .onEnded { v in
                if dragging != nil {
                    // Drop where the drawn item is (what the player sees), falling back to the finger.
                    let finger = CGPoint(x: v.location.x, y: v.location.y + geo.sh * 0.1)
                    let p = geo.shelf(at: drag.p) != nil ? drag.p : finger
                    let id = session.shelves[slot.shelf].front[slot.pos]?.id
                    // The item lands from where it was let go, not from its old slot.
                    var t = Transaction(); t.disablesAnimations = true
                    withTransaction(t) {
                        if let id { landing[id] = drag.p }
                        dragging = nil
                        if let to = geo.shelf(at: p) { doMove(slot, to: to, pos: geo.pos(at: p, shelf: to)) }
                    }
                    DispatchQueue.main.async {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { landing.removeAll() }
                    }
                } else {
                    tapItem(slot)
                }
            }
    }

    /// After 5 s without a move, the item of a good move pulses softly (never during drags or popups).
    private func armIdleHint() {
        idleGen += 1
        let g = idleGen
        if idleHint != nil { idleHint = nil }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            guard g == idleGen, session.state == .playing, dragging == nil, !paused, !showEnd, intro == nil,
                  Juice.shared.alive else { return }
            idleHint = session.hintMove()?.0
        }
    }

    private func tapItem(_ s: Slot) {
        armIdleHint()
        if let sel = selected, sel.shelf != s.shelf, session.canDrop(on: s.shelf) {
            doMove(sel, to: s.shelf, pos: nil)
            return
        }
        Haptic.tap()
        Sound.shared.play(.pick, volume: 0.6)
        withAnimation { selected = (selected == s) ? nil : s }
    }

    private func tapShelf(_ i: Int) {
        guard let sel = selected else { return }
        doMove(sel, to: i, pos: nil)
    }

    private func flushTriples() {
        guard triplesPending > 0 else { return }
        lastTriples = triplesPending
        Player.shared.onTriples(triplesPending)
        triplesPending = 0
    }

    private func doMove(_ from: Slot, to: Int, pos: Int?) {
        armIdleHint()
        let geoBefore = session.shelves
        let noiseBefore = session.noise
        let r = session.move(from, to: to, pos: pos)
        selected = nil
        guard r.placed else { Haptic.thud(); return }
        Haptic.tap()
        if session.noiseFraction >= 0.75 { Player.shared.markDanger(level: level) } else { Player.shared.clearDanger() }
        if from.shelf != to {
            // The real change, bangs included (a bomb adds +3 on top of the move).
            let d = session.noise - noiseBefore
            let n = (noiseFloat?.id ?? 0) + 1
            withAnimation(.easeOut(duration: 0.2)) { noiseFloat = (d > 0 ? "+\(d)" : (d < 0 ? "−\(-d)" : "0"), n) }
            // Momo flinches only at a real scare: a bang, or the noise crossing a quarter of the meter.
            let q = { (n: Int) in n * 4 / max(1, session.maxNoise) }
            if r.matchShelf == nil, d >= 2 || (d > 0 && q(session.noise) > q(noiseBefore)) { showMood("keeper_startled", for: 0.9) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                if noiseFloat?.id == n { withAnimation(.easeIn(duration: 0.25)) { noiseFloat = nil } }
            }
        }
        if let m = r.matchShelf {
            let done = (session.totalItems - session.itemsLeft) / 3
            if done > tripleCredit { triplesPending += done - tripleCredit; tripleCredit = done }
            Sound.shared.triple(combo: r.combo)
            celebrate(r, shelf: m, shelvesBefore: geoBefore)
        } else {
            Sound.shared.play(.drop, volume: 0.5)
        }
        if !r.stepped.isEmpty { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { Sound.shared.play(.step, volume: 0.6) } }
        // Every new rule answers when it fires.
        if !r.banged.isEmpty {
            Haptic.thud(); Sound.shared.play(.ice)
            for i in r.banged { bursts.append(Burst(rect: lastGeo.shelfRect(i), combo: 0)) }
        }
        if !r.webTorn.isEmpty || !r.cageOpened.isEmpty { Sound.shared.play(.reveal, volume: 0.8) }
        if !r.defused.isEmpty { Sound.shared.play(.chime, volume: 0.8) }
        if r.tailSwept { Haptic.thud(); Sound.shared.play(.step) }
    }

    // MARK: triple → fly to the dragon

    @State private var lastGeo = BoardGeo()

    private func celebrate(_ r: MoveResult, shelf: Int, shelvesBefore: [Shelf]) {
        let geo = lastGeo
        var list: [Fly] = []
        for (k, it) in r.matched.enumerated() {
            let (c, size) = geo.item(shelf, pos: k, back: false)
            list.append(Fly(id: it.id, kind: it.kind, from: c, size: size, delay: Double(k) * 0.05,
                            gather: geo.item(shelf, pos: 1, back: false).0))
        }
        flies += list
        bursts.append(Burst(rect: geo.shelfRect(shelf), combo: r.combo))
        // Sparks in the treasure's own colour when the three squash together and pop.
        let (gc, gs) = geo.item(shelf, pos: 1, back: false)
        let sp = Spark(center: CGPoint(x: gc.x, y: gc.y - gs * 0.25), size: gs * 1.4,
                       tint: Art.tint(r.matched.first?.kind ?? ""), count: 8 + min(6, r.combo * 2))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { sparks.append(sp) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { sparks.removeAll { $0.id == sp.id } }
        Haptic.win()
        if r.combo >= 2 {
            comboBadge = min(4, r.combo - 1)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { comboText = L("combo_\(min(5, r.combo))") }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { withAnimation(.easeIn(duration: 0.25)) { comboText = nil } }
        }
        for i in r.iceCracked where session.shelves[i].ice == 0 {
            iceBreaks.append(Burst(rect: geo.shelfRect(i), combo: 0))
            Haptic.thud()
            Sound.shared.play(.ice)
        }
        for i in r.chainsBroken {
            bursts.append(Burst(rect: geo.shelfRect(i), combo: 0))
            Sound.shared.play(.drop, volume: 0.8, pitch: 1.4)
        }
        if !r.unlocked.isEmpty {
            for i in r.unlocked { bursts.append(Burst(rect: geo.shelfRect(i), combo: 0)) }
            Sound.shared.play(.reveal)
            Haptic.win()
        }
        let ids = Set(list.map(\.id))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.95) {
            flies.removeAll { ids.contains($0.id) }
            bursts.removeAll { $0.rect == geo.shelfRect(shelf) }
            iceBreaks.removeAll()
        }
    }

    private func fx(_ geo: BoardGeo) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear.onAppear { lastGeo = geo }.onChange(of: geo.sw) { _ in lastGeo = geo }
            ForEach(bursts) { b in
                BurstView(rect: b.rect)
            }
            ForEach(iceBreaks) { b in
                IceBreakView(rect: b.rect)
            }
            ForEach(sparks) { s in
                SparkBurst(center: s.center, size: s.size, tint: s.tint, count: s.count)
            }
            ForEach(flies) { f in
                FlyView(kind: f.kind, from: f.from, to: Self.pilePoint(geo), size: f.size, delay: f.delay, gather: f.gather)
            }
            ForEach(rings) { r in
                RingPop(center: r.center, size: r.size)
            }
        }
        .allowsHitTesting(false)
        .zIndex(6)
    }

    // MARK: boosters

    private func bar(_ geo: BoardGeo, width: CGFloat) -> some View {
        HStack(spacing: 18) {
            BoosterButton(icon: "act_undo", count: player.booster("undo"), enabled: session.canUndo, price: 60) {
                useBooster("undo", price: 60) { session.undo() }
            }
            BoosterButton(icon: "act_shuffle", count: player.booster("shuffle"), enabled: session.state == .playing, price: 90) {
                useBooster("shuffle", price: 90) { withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { session.shuffle() } }
            }
            BoosterButton(icon: "booster_lullaby", count: player.booster("lullaby"), enabled: session.canLullaby, price: 120) {
                useBooster("lullaby", price: 120) { session.lullaby() }
            }
        }
        .frame(width: width - 32)
        .overlay(alignment: .bottom) {
            if level <= 2 && session.moves < 4 {
                // Hint on its own wooden plate so it stays readable over the coin pile.
                GameText(L(level == 1 ? "hint_first" : "hint_noise"), size: 15, lines: 2)
                    .frame(width: width - 72)
                    .padding(.vertical, 8)
                    .background(Stretch("plate", cap: 0.3))
                    .offset(y: 50)
                    .allowsHitTesting(false)
            }
        }
        .position(x: width / 2, y: geo.barY)
    }

    private func useBooster(_ id: String, price: Int, _ apply: () -> Void) {
        guard session.state == .playing else { return }
        if id == "undo" && !session.canUndo { return }
        if id == "lullaby" && !session.canLullaby { return }   // nothing to calm: don't spend it
        if Player.shared.useBooster(id) || Player.shared.buyBooster(id, price: price) && Player.shared.useBooster(id) {
            apply()
            boostersUsed += 1
            Track.booster(id, level: level)
            Sound.shared.play(.chime, volume: 0.7, pitch: 1.2)
        } else {
            Router.shared.say(L("no_coins"))
            Router.shared.show(.shop)
        }
    }

    // MARK: end of level

    @ViewBuilder
    private func endPopup(width: CGFloat) -> some View {
        switch session.state {
        case .won:
            WinPopup(level: level, result: winResult ?? WinResult(coins: Player.winCoins(level: level, stars: session.stars),
                                                                 stars: session.stars, gained: session.stars, streak: 0,
                                                                 streakCoins: 0, streakBoosters: [:]), width: width)
        case .woke, .stuck:
            let woke = session.state == .woke
            let price = Player.continuePrice(session.continues)
            Popup(width: width) {
                GameText(L(woke ? "woke_title" : "stuck_title"), size: 28, color: Theme.cream, title: true)
                Sprite(woke ? "keeper_wake_4" : "keeper_wake_1").frame(width: width * 0.62, height: width * 0.26)
                Text(L(woke ? "woke_text" : "stuck_text"))
                    .font(Theme.font(17)).foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if session.matches > 0 {
                    GameText(L("cleared_pct", Int(100 * (1 - Double(session.itemsLeft) / Double(max(1, session.totalItems))))),
                             size: 15, color: Theme.ink, outline: Theme.cream)
                }
                if !session.rescued && freeRescue {
                    ArtButton(art: "btn_gold", title: L(woke ? "rescue_lullaby" : "rescue_helper"), subtitle: L("free"),
                              icon: woke ? "booster_lullaby" : "act_shuffle", width: width * 0.73 - 24, height: 72) { doRescue() }
                        .pulse(0.04)
                } else {
                    // One ad rescue per level; after it the button stays, greyed (never hidden).
                    let adOn = !adRescueUsed && Ads.shared.rewardedReady
                    ArtButton(art: "btn_green", title: L(woke ? "rescue_lullaby" : "rescue_helper"),
                              subtitle: L(adRescueUsed ? "ad_used" : Ads.shared.rewardedReady ? "ad_watch" : "ad_loading"),
                              icon: "act_video", width: width * 0.73 - 24, height: 64, enabled: adOn) {
                        Ads.shared.showRewarded(placement: woke ? "rescue_woke" : "rescue_stuck") { ok in
                            guard ok else { return }
                            if doRescue() { Self.adRescued.insert(level) }
                        }
                    }
                    .opacity(adOn ? 1 : 0.55)
                    ArtButton(art: "btn_gold", title: L(woke ? "rescue_lullaby" : "rescue_helper"), subtitle: L("for_coins", price),
                              icon: "ico_gold", width: width * 0.73 - 24, height: 72) {
                        // Only a lost level can be continued (a second tap arrives when it is already playing again).
                        guard session.state == .woke || session.state == .stuck else { return }
                        if Player.shared.spend(price) {
                            Track.spend("coins", price, on: "continue")
                            session.continues += 1
                            doRescue(refund: price)
                        } else {
                            // Never paid: the $0.99 starter first; after that the rescue bag.
                            if !Player.shared.save.starterBought { starterForContinue = true }
                            Router.shared.show(Player.shared.save.starterBought ? .rescue : .starter)
                        }
                    }
                }
                HStack(spacing: 10) {
                    ArtButton(art: "btn_wood", title: L("retry"), width: (width * 0.73 - 34) / 2, height: 58) {
                        guard !leaving else { return }
                        leaving = true
                        Player.shared.lose(level: level)
                        Router.shared.replay(level)
                    }
                    ArtButton(art: "btn_wood", title: L("home"), width: (width * 0.73 - 34) / 2, height: 58) {
                        guard !leaving else { return }
                        leaving = true
                        Player.shared.lose(level: level)
                        Router.shared.go(.hall)
                    }
                }
                // One offer at a time: no starter link next to a free rescue, or when the paid button already leads to it.
                if !Player.shared.save.starterBought && level >= 3 && !(!session.rescued && freeRescue)
                    && Player.shared.save.coins >= price {
                    Button { starterForContinue = false; Router.shared.show(.starter) } label: {
                        HStack(spacing: 6) {
                            Sprite("offer_starter").frame(width: 40, height: 34)
                            GameText(L("starter") + " · " + Store.shared.price(.starter), size: 14, color: Theme.ink, outline: Theme.cream)
                        }
                    }
                    .buttonStyle(PressStyle())
                }
            }
        case .playing:
            EmptyView()
        }
    }

    @discardableResult
    private func doRescue(refund: Int = 0) -> Bool {
        withAnimation(.easeOut(duration: 0.2)) { showEnd = false }
        let taken = session.rescue()
        let helped = session.state != .stuck
        if !helped {
            // Nothing could be helped: coins go back, and the free/ad try is not used up.
            if refund > 0 { Player.shared.update { $0.coins += refund }; session.continues -= 1 }
            Router.shared.say(L("rescue_none"))
        }
        Track.log("rescue_use", ["level": level, "paid": session.continues])
        if !taken.isEmpty {
            Sound.shared.triple(combo: 1)
            let geo = lastGeo
            flies += taken.enumerated().map { k, it in
                Fly(id: it.id, kind: it.kind, from: CGPoint(x: geo.keeper.midX + CGFloat(k - 1) * geo.sw * 0.4, y: geo.gy + geo.sh),
                    size: geo.sw * 0.3, delay: Double(k) * 0.06)
            }
            let ids = Set(taken.map(\.id))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { flies.removeAll { ids.contains($0.id) } }
        } else {
            Sound.shared.play(.reveal)
        }
        if session.state != .playing {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { withAnimation { showEnd = true } }
        }
        return helped
    }
}

struct WinResult: Equatable {
    let coins: Int
    let stars: Int
    let gained: Int
    let streak: Int
    let streakCoins: Int
    let streakBoosters: [String: Int]
    var gainedPiggy = false
    var pearls = 0
}

struct WinPopup: View {
    let level: Int
    let result: WinResult
    let width: CGFloat
    @State private var spin = false
    @State private var fountain = false
    @State private var shownStars = 0
    @State private var doubled = false
    @State private var coinsAt = CGPoint.zero
    @State private var life = Lifetime()   // the popup is gone: late timers must not play on the next screen
    @ObservedObject private var ads = Ads.shared

    var body: some View {
        Popup(width: width) {
            ZStack {
                Sprite("victory_rays")
                    .frame(width: width * 0.6, height: width * 0.6)
                    .rotationEffect(.degrees(spin ? 16 : -16))
                    .modifier(Loop(active: true, period: 3.4, on: $spin))   // sways, and rests with the rest of the idle life
                    .opacity(0.55)
                Sprite("fx_coin_fountain")
                    .frame(width: width * 0.42, height: width * 0.48)
                    .scaleEffect(x: 1, y: fountain ? 1 : 0.05, anchor: .bottom)
                    .opacity(fountain ? 1 : 0)
                    .offset(y: -width * 0.06)
                Sprite("keeper_happy").frame(width: width * 0.62).bob(4, period: 1.2)
            }
            .frame(height: width * 0.44)
            .onDisappear { life.over = true }
            .onAppear {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.55).delay(0.2)) { fountain = true }
                for k in 0..<result.stars {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 + Double(k) * 0.28) {
                        guard !life.over else { return }
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) { shownStars = k + 1 }
                        Sound.shared.play(.chime, volume: 0.7, pitch: 1 + Float(k) * 0.12)
                        Haptic.tap()
                    }
                }
                // The won coins fly as a flock into the coin counter.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    guard !life.over else { return }
                    Juice.shared.flock("ico_gold", count: 7, from: coinsAt, to: "coins")
                }
            }
            ZStack {
                Sprite("victory_ribbon").frame(width: width - 20, height: (width - 20) * 251 / 640)
                GameText(L("win_title"), size: 26, title: true).offset(y: -4).frame(width: width - 110)
            }
            HStack(spacing: 6) {
                ForEach(0..<3) { k in
                    Sprite(k < shownStars ? "ui_stars_0" : "ui_stars_3")
                        .frame(width: k == 1 ? 58 : 46, height: k == 1 ? 58 : 46)
                        .scaleEffect(k < shownStars ? 1 : 0.8)
                        .offset(y: k == 1 ? -8 : 0)
                }
            }
            HStack(spacing: 18) {
                // Two equal columns centred under the stars; a growing number stays in its own column.
                HStack(spacing: 4) { Sprite("ico_gold").frame(width: 32, height: 32); GameText("+\(result.coins * (doubled ? 2 : 1) + result.streakCoins)", size: 22) }
                    .frame(width: 110)
                    .background(GeometryReader { g in
                        Color.clear.onAppear { let f = g.frame(in: .global); coinsAt = CGPoint(x: f.minX + 20, y: f.midY) }
                    })
                HStack(spacing: 4) { Sprite("ico_star").frame(width: 32, height: 32); GameText("+\(result.gained)", size: 22) }
                    .frame(width: 110)
            }
            HStack(spacing: 18) {
                if result.pearls > 0 {
                    Button { Router.shared.show(.expedition) } label: {
                        HStack(spacing: 4) { Sprite("pearl_icon").frame(width: 28, height: 28); GameText("+\(result.pearls)", size: 18) }
                    }
                    .buttonStyle(PressStyle())
                }
                if level > Piggy.minLevel, result.gainedPiggy {
                    Button { Router.shared.show(.shop) } label: {
                        HStack(spacing: 4) {
                            Sprite("lg_egg_gold").frame(width: 28, height: 30)
                            GameText("+\(Piggy.perWin)", size: 18)
                        }
                    }
                    .buttonStyle(PressStyle())
                }
            }
            if let n = Player.shared.nextHallStep {
                let need = n.cost - Player.shared.save.stars
                GameText(need > 0 ? L("next_goal", need, L("obj_" + n.obj)) : L("next_goal_ready", L("obj_" + n.obj)),
                         size: 14, color: Theme.ink, outline: Theme.cream, lines: 2)
                    .frame(width: width * 0.73 - 24)
            }
            if result.streak >= 2 {
                HStack(spacing: 6) {
                    Sprite(result.streakCoins > 0 ? "chest_gold" : "ico_star").frame(width: 30, height: 28)
                    GameText(result.streakCoins > 0 ? L("streak_chest", result.streak) : L("streak", result.streak), size: 15,
                             color: Theme.ink, outline: Theme.cream)
                }
            }
            // After a replay "next" means the player's current level, not level + 1.
            let next = max(level + 1, Player.shared.save.level)
            ArtButton(art: "btn_green", title: L("next_level", next), width: width * 0.73 - 24, height: 72) {
                Router.shared.go(.level(next))
            }
            .pulse(0.04)
            if !doubled {
                ArtButton(art: "btn_gold", title: L("ad_double"), subtitle: L(ads.rewardedReady ? "ad_watch" : "ad_loading"),
                          icon: "act_video", width: width * 0.73 - 24, height: 54, enabled: ads.rewardedReady) {
                    ads.showRewarded(placement: "win_double") { ok in
                        guard ok else { return }
                        Player.shared.update { $0.coins += result.coins }
                        Track.earn("coins", result.coins, from: "ad_win_double")
                        Juice.shared.flock("ico_gold", count: 7, from: coinsAt, to: "coins")
                        withAnimation(.spring()) { doubled = true }
                    }
                }
                .opacity(ads.rewardedReady ? 1 : 0.55)
            }
            Button { Router.shared.go(.hall) } label: {
                GameText(Player.shared.nextHallStep.map { Player.shared.save.stars >= $0.cost } == true ? L("home_restore") : L("home"),
                         size: 16, color: Theme.ink, outline: Theme.cream)
                    .frame(width: width * 0.73 - 24, height: 36)
            }
            .buttonStyle(PressStyle())
        }
    }
}

/// An item flying from the shelf into the dragon's hoard.
private struct FlyView: View {
    let kind: String
    let from: CGPoint
    let to: CGPoint
    let size: CGFloat
    let delay: Double
    var gather: CGPoint? = nil
    @State private var phase = 0
    @State private var pop = false
    @State private var t: CGFloat = 0
    @State private var gone = false

    /// Squash and pop on the shelf, then the flight; the first item lands `arrive` seconds after the move.
    static let squash = 0.26
    static let flight = 0.42
    static var arrive: Double { squash + flight }

    /// Triple: the three items pull together and squash, pop up tall (sparks fly), then each swoops
    /// along its own arc and lands on the hoard pile, still visible until it touches it.
    var body: some View {
        let start: CGPoint = phase >= 1 ? (gather.map { CGPoint(x: (from.x * 0.6 + $0.x * 0.4), y: $0.y - size * 0.25) } ?? from) : from
        let sx: CGFloat = phase == 1 ? (pop ? 1.2 : 1.32) : 1
        let sy: CGFloat = phase == 1 ? (pop ? 1.42 : 0.84) : 1
        Sprite(kind)
            .frame(width: size, height: size)
            .scaleEffect(x: sx, y: sy, anchor: .bottom)
            .position(start)
            .modifier(ArcFlight(t: t, dx: to.x - start.x, dy: to.y - start.y, lift: size * 1.2, at: start))
            .opacity(gone ? 0 : 1)
            .onAppear {
                guard gather != nil else {
                    withAnimation(.easeIn(duration: 0.55).delay(delay)) { t = 1 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.55 + delay) { withAnimation(.easeOut(duration: 0.08)) { gone = true } }
                    return
                }
                withAnimation(.spring(response: 0.16, dampingFraction: 0.55)) { phase = 1 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14 + delay) {
                    withAnimation(.spring(response: 0.14, dampingFraction: 0.45)) { pop = true }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.squash + delay) {
                    withAnimation(.easeIn(duration: Self.flight)) { phase = 2; t = 1 }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.arrive + delay) {
                    withAnimation(.easeOut(duration: 0.08)) { gone = true }
                }
            }
    }
}

/// Moves a picture along an arc (up first, then down onto the target) and shrinks it to half on the way.
private struct ArcFlight: GeometryEffect {
    var t: CGFloat
    let dx: CGFloat
    let dy: CGFloat
    let lift: CGFloat
    let at: CGPoint
    var animatableData: CGFloat {
        get { t }
        set { t = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        let k = 1 - 0.5 * t
        // Scale around the picture's own centre (`at`), then carry it along the arc.
        let m = CGAffineTransform(translationX: at.x + dx * t, y: at.y + dy * t - lift * sin(.pi * t))
            .scaledBy(x: k, y: k)
            .translatedBy(x: -at.x, y: -at.y)
        return ProjectionTransform(m)
    }
}

/// A ring of light where a triple lands on the hoard.
private struct RingPop: View {
    let center: CGPoint
    let size: CGFloat
    @State private var go = false

    var body: some View {
        Sprite("spk_ring")
            .frame(width: size, height: size)
            .scaleEffect(go ? 1.5 : 0.4)
            .opacity(go ? 0 : 0.9)
            .position(center)
            .onAppear { withAnimation(.easeOut(duration: 0.38)) { go = true } }
    }
}

/// Glow and coins popping out of a cleared shelf.
private struct BurstView: View {
    let rect: CGRect
    @State private var go = false

    var body: some View {
        ZStack {
            Sprite("glow_cell")
                .frame(width: rect.width * 1.15, height: rect.height * 0.8)
                .position(x: rect.midX, y: rect.midY + rect.height * 0.12)
                .opacity(go ? 0 : 1)
            Sprite("glow_coins")
                .frame(width: rect.width * 0.7, height: rect.width * 0.7)
                .scaleEffect(go ? 1.4 : 0.4)
                .opacity(go ? 0 : 1)
                .position(x: rect.midX, y: rect.minY + rect.height * 0.3)
        }
        .onAppear { withAnimation(.easeOut(duration: 0.6)) { go = true } }
    }
}

/// Ice cracks, then bursts into shards.
private struct IceBreakView: View {
    let rect: CGRect
    @State private var burst = false
    @State private var go = false

    var body: some View {
        ZStack {
            Sprite("fx_ice_1").opacity(burst ? 0 : 1)
            Sprite("fx_ice_2").scaleEffect(go ? 1.35 : 0.8).opacity(burst ? (go ? 0 : 1) : 0)
        }
        .frame(width: rect.width * 0.9, height: rect.height * 0.8)
        .position(x: rect.midX, y: rect.midY + rect.height * 0.1)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                burst = true
                withAnimation(.easeOut(duration: 0.5)) { go = true }
            }
        }
    }
}

/// Slow sleepy breathing (scale up from the bottom).
struct Breathe: ViewModifier {
    var active: Bool
    @State private var on = false
    func body(content: Content) -> some View {
        content
            .scaleEffect(x: 1, y: on ? 1.025 : 1, anchor: .bottom)
            .modifier(Loop(active: active, period: 1.6, on: $on))
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

/// First-meet cards for the board mechanics (one card, one rule, shown once).
enum Intro {
    /// Story cards come first: who the dragon is (level 1) and one "dream" per chapter after the cave.
    static let story = ["story"] + Chapters.all.dropFirst().map { "dream_" + $0.id }
    static let all = story + ["noise", "boss", "ice", "hidden", "chains", "lock", "web", "bomb", "cage", "rainbow", "tail"]

    static func title(_ m: String) -> String {
        m.hasPrefix("dream_") ? L("chapter_" + String(m.dropFirst(6))) : L("intro_\(m)_title")
    }

    static func present(_ m: String, in def: LevelDef) -> Bool {
        if m.hasPrefix("dream_") { return def.number > Chapters.levelsPerChapter && Chapters.of(level: def.number).id == String(m.dropFirst(6)) }
        switch m {
        case "story": return def.number == 1
        case "noise": return def.number >= 2
        case "boss": return def.isBoss
        case "ice": return def.shelves.contains { $0.ice > 0 }
        case "hidden": return def.shelves.contains { $0.hidden && !$0.backs.isEmpty }
        case "chains": return def.shelves.contains { $0.chains.contains { $0 > 0 } }
        case "lock": return def.shelves.contains { $0.locked }
        case "web": return def.shelves.contains { $0.web }
        case "bomb": return def.shelves.contains { $0.fuse > 0 }
        case "cage": return def.shelves.contains { $0.cage }
        case "rainbow": return def.shelves.contains { s in (s.front + s.backs.flatMap { $0 }).contains { $0?.kind == Rules.rainbow } }
        case "tail": return def.tail
        default: return false
        }
    }

    static func first(for def: LevelDef, seen: [String]) -> String? {
        all.first { !seen.contains($0) && present($0, in: def) }
    }

    static func art(_ m: String) -> [String] {
        if m.hasPrefix("dream_") { return [m] }      // Igor's dream card of that chapter
        switch m {
        case "story": return ["story_intro"]
        case "noise": return ["meter_icon_sleep", "meter_icon_awake"]
        case "boss": return ["keeper_stir"]
        case "ice": return ["frost_1"]
        case "hidden": return ["cloth_cover"]
        case "chains": return ["blocker_chains"]
        case "web": return ["blocker_cobweb"]
        case "bomb": return ["piece_bomb"]
        case "cage": return ["blocker_cage"]
        case "rainbow": return ["piece_rainbow"]
        case "tail": return ["keeper_stir"]
        default: return ["piece_padlock", "piece_key"]
        }
    }
}

struct IntroCard: View {
    let mechanic: String
    let width: CGFloat
    let done: () -> Void

    var body: some View {
        Popup(width: width) {
            GameText(Intro.title(mechanic), size: 26, title: true)
            if Intro.story.contains(mechanic), let a = Intro.art(mechanic).first {
                // Story cards show one finished picture, larger and still (the rule cards bob small icons).
                Sprite(a).frame(width: width * 0.5, height: width * (mechanic == "story" ? 0.66 : 0.5))
            } else {
                HStack(spacing: 14) {
                    ForEach(Intro.art(mechanic), id: \.self) { a in
                        Sprite(a).frame(width: width * 0.3, height: width * 0.3).bob(4, period: 1.8)
                    }
                }
            }
            Text(L("intro_\(mechanic)"))
                .font(Theme.font(17)).foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            ArtButton(art: "btn_green", title: L("got_it"), width: width * 0.73 - 24, height: 64, action: done)
        }
    }
}

/// The finger position lives here so only the dragged sprite redraws while dragging, not the whole board.
final class DragPoint: ObservableObject { @Published var p: CGPoint = .zero; var grab: CGSize = .zero }

private struct DraggedItem: View {
    let kind: String
    let size: CGFloat
    @ObservedObject var drag: DragPoint
    var body: some View { Sprite(kind).frame(width: size, height: size).position(drag.p) }
}
