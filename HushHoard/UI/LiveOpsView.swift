//
//  LiveOpsView.swift
//  Expedition map, supplies and weekend race popups, and the three hall tiles that open them.
//  No scrolling: the map shows the current part of the path (10 steps), the race shows 5 rows.
//

import SwiftUI

// MARK: Hall tiles

struct LiveTiles: View {
    let width: CGFloat
    @ObservedObject private var player = Player.shared
    @State private var now = Date()
    private let timer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        let w = (width - 32 - 12) / 3
        HStack(spacing: 6) {
            tile(icon: "pearl_icon", title: L("live_exp"), sub: player.expOn ? LiveClock.left(until: Expedition.end(now), now: now) : L("from_level", Expedition.minLevel),
                 on: player.expOn, dot: player.expReady || player.expStoryDue != nil, w: w) { Router.shared.show(.expedition) }
            tile(icon: "chest_wood", title: L("live_sup"), sub: player.supOn ? LiveClock.left(until: Supplies.end(now), now: now) : L("from_level", Supplies.minLevel),
                 on: player.supOn, dot: player.supReady, w: w) { Router.shared.show(.supplies) }
            tile(icon: "race_1", title: L("live_race"), sub: raceSub, on: player.raceOn, dot: player.raceReady, w: w) { Router.shared.show(.race) }
        }
        .frame(width: width - 32)
        .onReceive(timer) { now = $0 }
    }

    private var raceSub: String {
        if player.save.level < Race.minLevel { return L("from_level", Race.minLevel) }
        if let e = Race.end(now) { return LiveClock.left(until: e, now: now) }
        return L("race_fri")
    }

    private func tile(icon: String, title: String, sub: String, on: Bool, dot: Bool, w: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: { Haptic.tap(); Sound.shared.play(.click); action() }) {
            ZStack(alignment: .topTrailing) {
                HStack(spacing: 4) {
                    Sprite(icon).frame(width: 24, height: 24)
                    VStack(alignment: .leading, spacing: 0) {
                        GameText(title, size: 12).frame(width: w - 36, alignment: .leading)
                        GameText(sub, size: 12, color: Theme.cream).frame(width: w - 36, alignment: .leading)
                    }
                }
                .frame(width: w, height: 50)
                .background(Stretch("plate", cap: 0.3))
                if dot { Sprite("badge").frame(width: 18, height: 18).pulse(0.12).offset(x: 3, y: -3) }
            }
            .opacity(on ? 1 : 0.5)
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: Reward line

struct RewardLine: View {
    let r: LiveReward
    var size: CGFloat = 22
    var body: some View {
        HStack(spacing: 3) {
            if r.coins > 0 {
                Sprite("ico_gold").frame(width: size, height: size)
                GameText(fmt(r.coins), size: 14, color: Theme.ink, outline: Theme.cream).fixedSize()
            }
            ForEach(r.boosters.keys.sorted(), id: \.self) { k in
                Sprite(Boosters.icon(k)).frame(width: size + 2, height: size + 2)
                if (r.boosters[k] ?? 0) > 1 { GameText("×\(r.boosters[k] ?? 0)", size: 13, color: Theme.ink, outline: Theme.cream).fixedSize() }
            }
            if r.skin != nil { Sprite("skin_explorer").frame(width: size * 2.4, height: size) }
        }
    }
}

// MARK: Expedition

struct ExpeditionPopup: View {
    var autoStory = true
    let close: () -> Void
    @ObservedObject private var player = Player.shared
    @ObservedObject private var store = Store.shared
    @State private var got: LiveReward?
    @State private var story: Int?

    var body: some View {
        ZStack {
            if let s = story {
                StoryCard(index: s) { player.expStorySeen(); withAnimation(.easeInOut(duration: 0.25)) { story = player.expStoryDue } }
            } else if let r = got {
                RewardPopup(art: r.skin != nil ? "chest_gold_open" : "chest_silver_open", coins: r.coins, boosters: r.boosters,
                            title: L(r.skin != nil ? "exp_skin_got" : "thanks")) {
                    withAnimation(.easeInOut(duration: 0.25)) { got = nil; story = player.expStoryDue }
                }
            } else {
                panel
            }
        }
        .transition(.opacity)
        .onAppear {
            Track.log("live_open", ["kind": "expedition", "on": player.expOn ? 1 : 0])
            if autoStory { story = player.expStoryDue }
        }
    }

    private var panel: some View {
        PanelPopup(maxWidth: 380, close: close) { w in
            let l = player.live()
            GameText(L("live_exp_title"), size: 24, title: true)
            if player.expOn {
                map(l, w)
                progress(l, w)
                gold(w)
            } else {
                Sprite("map_" + Expedition.theme()).frame(width: w, height: w / Art.aspect("map_" + Expedition.theme()))
                    .frame(width: w, height: w * 0.6, alignment: .bottom).clipped().clipShape(RoundedRectangle(cornerRadius: 8)).opacity(0.5)
                GameText(L("live_locked", Expedition.minLevel), size: 15, color: Theme.ink, outline: Theme.cream, lines: 2).frame(width: w)
                GameText(L("exp_how"), size: 12, color: Theme.ink, outline: Theme.cream, lines: 3).frame(width: w)
            }
        }
    }

    private static let xs: [CGFloat] = [0.18, 0.42, 0.68, 0.84, 0.62, 0.36, 0.16, 0.38, 0.64, 0.84]

    private func map(_ l: LiveSave, _ w: CGFloat) -> some View {
        let h = w * 1.2
        let page = min(l.expStep, Expedition.steps - 1) / 10
        let range = Array((page * 10)..<min(Expedition.steps, page * 10 + 10))
        let name = "map_" + Expedition.theme()
        let full = w / Art.aspect(name)                       // the tall map at popup width
        let shift = (full - h) * CGFloat(2 - page) / 2         // page 0 = bottom of the map, page 2 = top
        return ZStack(alignment: .topLeading) {
            Sprite(name).frame(width: w, height: full).offset(y: -shift).frame(width: w, height: h, alignment: .top).clipped()
            ForEach(range, id: \.self) { s in
                let k = s - page * 10
                let p = CGPoint(x: w * Self.xs[k], y: h * (0.9 - 0.8 * CGFloat(k) / 9))
                let last = s == Expedition.steps - 1
                let size: CGFloat = last ? 64 : 40
                ZStack {
                    Sprite(last ? "node_big" : (s < l.expStep ? "map_done" : (s == l.expStep ? "map_current" : "map_locked")))
                        .frame(width: size, height: size)
                        .pulse(0.06, active: s == l.expStep && player.expReady)
                    GameText("\(s + 1)", size: 12).offset(y: size * 0.55)
                    // What waits on the milestone stones ahead (boosters every 5th step).
                    if s >= l.expStep, !last, let b = Expedition.reward(s).boosters.keys.first {
                        Sprite(Boosters.icon(b)).frame(width: 26, height: 26).offset(x: size * 0.62, y: -size * 0.2)
                    } else if s >= l.expStep, !last, s < l.expStep + 3 {   // coins on the next stones
                        Sprite("map_reward_pouch").frame(width: 24, height: 22).offset(x: size * 0.62, y: -size * 0.2)
                    }
                }
                .position(p)
                if s == l.expStep {
                    Sprite("exp_token").frame(width: 50, height: 50).position(x: p.x, y: p.y - 32)
                        .animation(.spring(response: 0.5, dampingFraction: 0.75), value: l.expStep)
                }
            }
            HStack(spacing: 4) {
                Sprite("ico_clock").frame(width: 20, height: 20)
                GameText(LiveClock.left(until: Expedition.end()), size: 13)
            }
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(Stretch("plate", cap: 0.3))
            .padding(6)
        }
        .frame(width: w, height: h)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func progress(_ l: LiveSave, _ w: CGFloat) -> some View {
        let done = l.expStep >= Expedition.steps
        let have = l.expPearls - Expedition.need(l.expStep)
        let cost = done ? 0 : Expedition.cost(l.expStep)
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                Sprite("pearl_icon").frame(width: 30, height: 30)
                GameText(done ? L("exp_done") : "\(min(have, cost)) / \(cost)", size: 16, color: Theme.ink, outline: Theme.cream)
                    .frame(width: 80, alignment: .leading)
                Spacer(minLength: 0)
                ArtButton(art: player.expReady ? "btn_green" : "btn_wood", title: L("exp_go"), width: min(120, w - 30 - 80 - 18), height: 44, enabled: player.expReady) {
                    if let c = player.expClaim() { Sound.shared.play(.chest); withAnimation(.easeInOut(duration: 0.25)) { got = c.reward } }
                }
                .opacity(player.expReady ? 1 : 0.5)
            }
            .frame(width: w)
            if !done {
                // Two fixed halves (free reward left, golden path right), each scaled to fit: never wider than the panel.
                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        GameText(L("exp_next"), size: 13, color: Theme.ink, outline: Theme.cream).fixedSize()
                        RewardLine(r: Expedition.reward(l.expStep))
                    }
                    .fixedSize()
                    .modifier(FitWidth(width: (w - 6) / 2, alignment: .leading))
                    HStack(spacing: 2) {
                        Sprite("chest_gold").frame(width: 22, height: 22)
                        RewardLine(r: Expedition.goldReward(l.expStep), size: 18)
                    }
                    .fixedSize()
                    .modifier(FitWidth(width: (w - 6) / 2, alignment: .trailing))
                    .opacity(player.goldPath ? 1 : 0.45)
                }
                .frame(width: w)
            }
            GameText(L("exp_how"), size: 13, color: Theme.ink, outline: Theme.cream, lines: 3).frame(width: w)
        }
    }

    private func gold(_ w: CGFloat) -> some View {
        Group {
            if player.goldPath {
                ZStack {
                    Sprite("goldpath_banner").frame(width: w, height: w * 0.23)
                    GameText(L("exp_gold"), size: 15, color: Theme.ink, outline: Theme.cream).offset(y: w * 0.01)
                }
                GameText(L("exp_gold_on"), size: 12, color: Theme.ink, outline: Theme.cream, lines: 2).frame(width: w)
            } else {
                let onSale = Expedition.goldOnSale()
                GameText(L("exp_gold_gives"), size: 13, color: Theme.ink, outline: Theme.cream, lines: 3).frame(width: w)
                RewardLine(r: Expedition.goldTotal, size: 18)
                ArtButton(art: onSale ? "btn_gold" : "btn_wood", title: L("exp_gold"), subtitle: onSale ? store.price(.goldpath) : L("exp_gold_late"),
                          icon: "chest_gold", width: min(w, 240), height: 56, enabled: onSale) {
                    Track.log("offer_tap", ["item": "goldpath"])
                    Task { await store.buy(.goldpath) }
                }
                .opacity(onSale ? 1 : 0.5)
                .onAppear { store.refresh() }
            }
        }
    }
}

struct StoryCard: View {
    let index: Int
    let close: () -> Void
    /// Who speaks on each card: mama dragon sends him off, the owl guides, the goblin steals, the little dragon wins.
    private static let faces = ["por_mama", "por_owl", "por_goblin", "keeper_happy"]

    var body: some View {
        PanelPopup(maxWidth: 360, close: close) { w in
            GameText(L("exp_story_title_\(index)"), size: 22, title: true)
            if Art.image("scene_\(index)") != nil {
                Sprite("scene_\(index)").frame(width: w, height: w * 9 / 16).clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                Sprite(Self.faces[index % Self.faces.count]).frame(width: w * 0.62, height: w * 0.62)
            }
            ZStack {
                Stretch("dialog_panel", cap: 0.16)
                GameText(L("exp_story_\(index)", L("exp_theme_" + Expedition.theme())), size: 13, color: Theme.ink, outline: Theme.cream, lines: 8)
                    .frame(width: w * 0.66, height: 150)   // inside the paper of the dialog panel
                    .offset(x: w * 0.04)               // the paper sits right of the speech-bubble tail
            }
            .frame(width: w, height: 190)
            ArtButton(art: "btn_green", title: L("next"), width: min(w, 220), height: 54, action: close)
        }
        .onAppear { Track.log("exp_story", ["card": index]) }
    }
}

// MARK: Supplies

struct SuppliesPopup: View {
    let close: () -> Void
    @ObservedObject private var player = Player.shared
    @State private var got: LiveReward?

    private static let icons: [Supplies.Kind: String] = [.triples: "pearl_icon", .wins: "ico_trophy", .stars3: "ico_star", .clean: "task_noboost"]

    var body: some View {
        ZStack {
            if let r = got {
                RewardPopup(art: r.boosters.isEmpty ? "chest_wood_open" : "chest_silver_open", coins: r.coins, boosters: r.boosters) {
                    withAnimation(.easeInOut(duration: 0.25)) { got = nil }
                }
            } else {
                PanelPopup(maxWidth: 380, close: close) { w in
                    let l = player.live()
                    HStack(spacing: 8) {
                        Sprite("por_fox").frame(width: 64, height: 64)
                        VStack(alignment: .leading, spacing: 2) {
                            GameText(L("live_sup_title"), size: 24, title: true)
                            GameText(L("sup_fox"), size: 12, color: Theme.ink, outline: Theme.cream, lines: 2)
                                .frame(width: w - 72, alignment: .leading)
                        }
                    }
                    .frame(width: w)
                    if player.supOn {
                        HStack(spacing: 4) {
                            Sprite("ico_clock").frame(width: 20, height: 20)
                            GameText(LiveClock.left(until: Supplies.end()), size: 14, color: Theme.ink, outline: Theme.cream)
                                .frame(width: 80, alignment: .leading)
                        }
                        ForEach(Array(Supplies.tasks(l.supId).enumerated()), id: \.offset) { i, k in row(i, k, l, w) }
                        chest(l, w)
                    } else {
                        GameText(L("live_locked", Supplies.minLevel), size: 15, color: Theme.ink, outline: Theme.cream, lines: 2).frame(width: w)
                    }
                    GameText(L("sup_how"), size: 12, color: Theme.ink, outline: Theme.cream, lines: 2).frame(width: w)
                }
            }
        }
        .onAppear { Track.log("live_open", ["kind": "supplies", "on": player.supOn ? 1 : 0]) }
    }

    private func row(_ i: Int, _ k: Supplies.Kind, _ l: LiveSave, _ w: CGFloat) -> some View {
        let goal = Supplies.goal(k), n = min(goal, l.supProg[i])
        let claimed = player.supClaimed(i), ready = player.supDone(i) && !claimed
        return HStack(spacing: 6) {
            Sprite(Self.icons[k] ?? "ico_star").frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                GameText(L("sup_" + k.rawValue, goal), size: 14, color: Theme.ink, outline: Theme.cream, lines: 3)
                    .frame(width: w - 34 - 84 - 12, alignment: .leading)
                ZStack(alignment: .leading) {
                    Stretch("meter_frame", cap: 0.3)
                    Stretch("meter_fill", cap: 0.3)
                        .frame(width: max(0, (w - 34 - 84 - 12) * CGFloat(n) / CGFloat(goal)))
                        .opacity(n > 0 ? 1 : 0)
                    GameText("\(n) / \(goal)", size: 12).frame(width: w - 34 - 84 - 12)
                }
                .frame(width: w - 34 - 84 - 12, height: 18)
            }
            if claimed {
                Sprite("seal_check").frame(width: 34, height: 34).frame(width: 84)
            } else {
                ArtButton(art: ready ? "btn_green" : "btn_wood", title: "+\(Supplies.taskCoins)", icon: "ico_gold",
                          width: 84, height: 40, enabled: ready) {
                    if let r = player.supClaim(i) { Sound.shared.play(.coin); withAnimation(.easeInOut(duration: 0.25)) { got = r } }
                }
                .opacity(ready ? 1 : 0.5)
            }
        }
        .frame(width: w, height: 66)   // same height for one- and two-line tasks: even rhythm
    }

    private func chest(_ l: LiveSave, _ w: CGFloat) -> some View {
        let ready = l.supClaimed == 7 && !l.supChest
        return VStack(spacing: 4) {
            HStack(spacing: 8) {
                Sprite(l.supChest ? "chest_wood_open" : "chest_wood").frame(width: 52, height: 52)
                RewardLine(r: Supplies.chest)
            }
            .frame(width: w)
            if l.supChest {
                Sprite("seal_check").frame(width: 34, height: 34).frame(width: 84)
            } else {
                ArtButton(art: ready ? "btn_gold" : "btn_wood", title: L("open_chest_short"), width: 150, height: 44, enabled: ready) {
                    if let r = player.supChestClaim() { Sound.shared.play(.chest); withAnimation(.easeInOut(duration: 0.25)) { got = r } }
                }
                .opacity(ready ? 1 : 0.5)
            }
        }
        .frame(width: w)
    }
}

// MARK: Race

struct RacePopup: View {
    let close: () -> Void
    @ObservedObject private var player = Player.shared
    @State private var got: LiveReward?
    @State private var now = Date()
    private let timer = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

    private struct Racer: Identifiable { let id: String; let name: String; let avatar: String; let n: Int; let me: Bool }

    var body: some View {
        ZStack {
            if let r = got {
                RewardPopup(art: "chest_gold_open", coins: r.coins, boosters: r.boosters, title: L("race_got")) {
                    withAnimation(.easeInOut(duration: 0.25)) { got = nil }
                }
            } else {
                PanelPopup(maxWidth: 380, close: close) { w in
                    GameText(L("live_race_title"), size: 24, title: true)
                    if player.raceOn, let st = Race.start(now), let end = Race.end(now) {
                        HStack(spacing: 4) {
                            Sprite("ico_clock").frame(width: 20, height: 20)
                            GameText(LiveClock.left(until: end, now: now), size: 14, color: Theme.ink, outline: Theme.cream)
                                .frame(width: 80, alignment: .leading)
                        }
                        ForEach(Array(racers(st).enumerated()), id: \.element.id) { i, r in row(i, r, w) }
                        claim(w)
                    } else {
                        GameText(player.save.level < Race.minLevel ? L("live_locked", Race.minLevel) : L("race_wait", LiveClock.left(until: nextFriday(), now: now)),
                                 size: 15, color: Theme.ink, outline: Theme.cream, lines: 2).frame(width: w)
                    }
                    GameText(L("race_how", Race.goal), size: 13, color: Theme.ink, outline: Theme.cream, lines: 3).frame(width: w)
                }
            }
        }
        .onReceive(timer) { now = $0 }
        .onAppear { Track.log("live_open", ["kind": "race", "on": player.raceOn ? 1 : 0]) }
    }

    private func nextFriday() -> Date {
        let day = LiveClock.day(now), wd = day % 7
        return LiveClock.start(ofDay: day - wd + 4 + (wd >= 4 ? 7 : 0))
    }

    private func racers(_ raceStart: Date) -> [Racer] {
        let l = player.live(now)
        let st = Date(timeIntervalSince1970: l.raceJoin > 0 ? l.raceJoin : now.timeIntervalSince1970)
        let bots = Race.rivalProgress(l.raceId, start: st, now: now)
        var all = Race.rivals.indices.map { Racer(id: Race.rivals[$0], name: Race.rivals[$0], avatar: Race.avatars[$0], n: bots[$0], me: false) }
        all.append(Racer(id: "me", name: L("race_you"), avatar: "exp_token", n: l.raceTriples, me: true))
        let place = player.racePlace(now)
        var others = all.filter { !$0.me }.sorted { $0.n > $1.n }
        others.insert(all.last!, at: min(others.count, place - 1))
        return others
    }

    private func row(_ i: Int, _ r: Racer, _ w: CGFloat) -> some View {
        let bar = w - 26 - 36 - 88 - 18
        return HStack(spacing: 6) {
            GameText("\(i + 1)", size: 16, color: Theme.ink, outline: Theme.cream).frame(width: 26)
            Sprite(r.avatar).frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 1) {
                GameText(r.name, size: 13, color: r.me ? Theme.cream : Theme.ink, outline: r.me ? Theme.ink : Theme.cream).frame(width: bar, alignment: .leading)
                ZStack(alignment: .leading) {
                    Stretch("meter_frame", cap: 0.3)
                    Stretch("meter_fill", cap: 0.3).frame(width: max(0, bar * CGFloat(r.n) / CGFloat(Race.goal))).opacity(r.n > 0 ? 1 : 0)
                    GameText("\(r.n) / \(Race.goal)", size: 12).frame(width: bar)
                }
                .frame(width: bar, height: 16)
            }
            RewardLine(r: Race.rewards[i], size: 15).frame(width: 88, alignment: .leading)
        }
        .frame(width: w, height: 44)
        .background(r.me ? Stretch("plate", cap: 0.3).opacity(0.35) : nil)
    }

    private func claim(_ w: CGFloat) -> some View {
        let l = player.live(now)
        return Group {
            if l.raceClaimed {
                GameText(L("race_claimed"), size: 14, color: Theme.ink, outline: Theme.cream).frame(width: w)
            } else {
                ArtButton(art: player.raceReady ? "btn_green" : "btn_wood", title: L("event_claim"), width: min(w, 200), height: 48, enabled: player.raceReady) {
                    if let c = player.raceClaim() { Sound.shared.play(.chest); withAnimation(.easeInOut(duration: 0.25)) { got = c.reward } }
                }
                .opacity(player.raceReady ? 1 : 0.5)
            }
        }
    }
}
