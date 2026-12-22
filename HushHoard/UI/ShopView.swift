//
//  ShopView.swift
//  Popups over the hall and the level: coin shop, starter chest offer, "you got" after a purchase,
//  7-day daily reward, settings (sound, music, restore, credits) and the chapter doors.
//  All pictures are Gemini art; popups fade and scale in. Nothing scrolls.
//

import SwiftUI

/// Parchment panel with a close button in the top right corner, centred, never wider than the screen.
struct PanelPopup<Content: View>: View {
    var maxWidth: CGFloat = 380
    let close: () -> Void
    @ViewBuilder var content: (CGFloat) -> Content
    @State private var shown = false

    var body: some View {
        GeometryReader { g in
            let w = min(g.size.width - Theme.margin * 2, maxWidth)
            ZStack {
                Scrim().onTapGesture { close() }
                ZStack(alignment: .topTrailing) {
                    VStack(spacing: 10) { content(w - 2 * (w * 0.135 + 12)) }
                        .padding(.horizontal, w * 0.135 + 12)
                        .padding(.top, 22)
                        .padding(.bottom, 36)   // clear of the scroll's bottom roller
                        .frame(width: w)
                        .background(Stretch("panel_parchment", cap: 0.3))
                    Button(action: { Sound.shared.play(.click); close() }) {
                        Sprite("btn_close").frame(width: 46, height: 46)
                    }
                    .accessibilityLabel(Text(L("close")))
                    .buttonStyle(PressStyle())
                    .offset(x: 8, y: -8)
                }
                .frame(width: w)
                .scaleEffect(shown ? 1 : 0.97)
                .opacity(shown ? 1 : 0)
                .position(x: g.size.width / 2, y: g.size.height / 2)
            }
        }
        .onAppear { withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { shown = true } }
    }
}

/// Small wooden tag with a word ("Popular", "×2").
struct Tag: View {
    let text: String
    var width: CGFloat = 80
    var body: some View {
        ZStack {
            Stretch("plate", cap: 0.3)
            GameText(text, size: 12).padding(.horizontal, 4)
        }
        .frame(width: width, height: 26)
    }
}

// MARK: - shop

struct ShopPopup: View {
    let close: () -> Void
    @ObservedObject private var store = Store.shared
    @ObservedObject private var player = Player.shared

    var body: some View {
        PanelPopup(close: close) { w in
            let cell = floor((w - 8) / 2)
            HStack(spacing: 8) {
                GameText(L("shop"), size: 26, title: true)
                Sprite("ico_gold").frame(width: 28, height: 28)
                GameText(fmt(player.save.coins), size: 18).frame(width: 70, alignment: .leading)
            }
            if !player.save.starterBought { starterBanner(width: w) }
            if !player.save.firstPackBought {
                GameText(L("first_x2"), size: 13, color: Theme.ink, outline: Theme.cream, lines: 2).frame(width: w)
            }
            VStack(spacing: 14) {
                ForEach(0..<3) { r in
                    HStack(spacing: 8) {
                        ForEach(0..<2) { c in
                            // Five coin packs and the golden egg (always shown, greyed until it can be opened).
                            if r * 2 + c < 5 { packCell(ShopItem.shopPacks[r * 2 + c], width: cell) } else { eggCell(width: cell) }
                        }
                    }
                }
            }
            Button { Task { await store.restore() } } label: {
                GameText(L("restore_purchases"), size: 13, color: Theme.ink, outline: Theme.cream)
                    .frame(width: 220, height: 28)
            }
            .buttonStyle(PressStyle())
        }
        .onAppear {
            Track.log("shop_open", ["level": Player.shared.save.level, "coins": Player.shared.save.coins])
            Store.shared.refresh()
        }
    }

    private func starterBanner(width: CGFloat) -> some View {
        Button { Sound.shared.play(.click); Router.shared.show(.starter) } label: {
            ZStack {
                Stretch("panel_stone", cap: 0.3)
                HStack(spacing: 6) {
                    Sprite("offer_starter").frame(width: 56, height: 50)
                    VStack(spacing: 2) {
                        GameText(L("starter"), size: 14, lines: 2)
                        GameText(L("starter_sub"), size: 12, lines: 3)
                    }
                    .frame(width: width - 56 - 64 - 26)
                    ZStack {
                        Stretch("btn_green", cap: 0.3)
                        GameText(store.price(.starter), size: 15)
                    }
                    .frame(width: 64, height: 42)
                }
            }
            .frame(width: width, height: 92)
        }
        .buttonStyle(PressStyle())
        .pulse(0.03)
    }

    private func eggCell(width: CGFloat) -> some View {
        let have = player.save.piggy
        let ready = have >= Piggy.open
        let h: CGFloat = 92
        return Button { Sound.shared.play(.click); if ready { Task { await store.buy(.piggy) } } else { Router.shared.say(L("piggy_how")) } } label: {
            ZStack(alignment: .topLeading) {
                Stretch("panel_stone", cap: 0.3)
                HStack(spacing: 2) {
                    Sprite("lg_egg_gold").frame(width: width * 0.4, height: h * 0.62).saturation(ready ? 1 : 0.5)
                    VStack(spacing: 3) {
                        HStack(spacing: 3) {
                            Sprite("ico_gold").frame(width: 16, height: 16)
                            GameText(fmt(have), size: 15).frame(width: width * 0.36, alignment: .leading)
                        }
                        ZStack {
                            Stretch("btn_gold", cap: 0.3)
                            GameText(ready ? store.price(.piggy) : "\(fmt(have))/\(fmt(Piggy.open))", size: 13)
                        }
                        .frame(width: width * 0.52, height: 32)
                        .saturation(ready ? 1 : 0)
                    }
                    .frame(width: width * 0.54)
                }
                .frame(width: width, height: h)
                Tag(text: L(have >= Piggy.cap ? "piggy_full" : "piggy"), width: min(width - 10, 110)).offset(x: 4, y: -13)
            }
            .frame(width: width, height: h)
        }
        .buttonStyle(PressStyle())
        .onAppear { Track.log("offer_view", ["offer": "piggy", "piggy": have, "level": player.save.level]) }
    }

    private func packCell(_ item: ShopItem, width: CGFloat) -> some View {
        let busy = store.busy != nil
        let coins = item.coins * (player.save.firstPackBought ? 1 : 2)
        let h: CGFloat = 92
        return Button { Sound.shared.play(.click); Task { await store.buy(item) } } label: {
            ZStack(alignment: .topLeading) {
                Stretch("panel_stone", cap: 0.3)
                HStack(spacing: 2) {
                    Sprite(item.art).frame(width: width * 0.4, height: h * 0.62)
                    VStack(spacing: 3) {
                        HStack(spacing: 3) {
                            Sprite("ico_gold").frame(width: 16, height: 16)
                            GameText(fmt(coins), size: 15).frame(width: width * 0.36, alignment: .leading)
                        }
                        ZStack {
                            Stretch("btn_green", cap: 0.3)
                            GameText(store.price(item), size: 13)
                        }
                        .frame(width: width * 0.52, height: 32)
                        .saturation(busy ? 0 : 1)
                    }
                    .frame(width: width * 0.54)
                }
                .frame(width: width, height: h)
                if let l = item.label {
                    Tag(text: L(l) + (item.bonus > 0 ? " +\(item.bonus)%" : ""), width: min(width - 10, 110)).offset(x: 4, y: -13)
                } else if item.bonus > 0 || !player.save.firstPackBought {
                    Tag(text: [player.save.firstPackBought ? nil : "×2", item.bonus > 0 ? "+\(item.bonus)%" : nil]
                            .compactMap { $0 }.joined(separator: " "), width: min(width - 10, 110)).offset(x: 4, y: -13)
                }
            }
            .frame(width: width, height: h)
        }
        .buttonStyle(PressStyle())
    }
}

/// The one-time starter chest: big art, what is inside, one green buy button.
struct StarterOffer: View {
    let close: () -> Void
    @ObservedObject private var store = Store.shared
    private let item = ShopItem.starter

    var body: some View {
        PanelPopup(maxWidth: 340, close: close) { w in
            GameText(L("starter"), size: 26, title: true).onAppear { store.refresh() }
            ZStack {
                Sprite("victory_rays").frame(width: w * 0.9, height: w * 0.9).opacity(0.6)
                Sprite("offer_starter").frame(width: w * 0.72, height: w * 0.6).bob(4, period: 2.2)
            }
            .frame(height: w * 0.62)
            HStack(spacing: 6) {
                Sprite("ico_gold").frame(width: 38, height: 38)
                GameText(fmt(item.coins), size: 22, color: Theme.ink, outline: Theme.cream)
            }
            HStack(spacing: 12) {
                content("act_undo", "×3", w)
                content("act_shuffle", "×3", w)
                content("booster_lullaby", "×3", w)
            }
            GameText(L("starter_value"), size: 14, color: Theme.ink, outline: Theme.cream)
            ArtButton(art: "btn_green", title: store.price(item), width: min(240, w), height: 66,
                      enabled: store.busy == nil) { Task { await store.buy(item) } }
                .pulse(0.04)
            GameText(L("once_only"), size: 12, color: Theme.ink, outline: Theme.cream)
        }
        .onAppear { Track.log("offer_view", ["offer": "starter", "level": Player.shared.save.level]) }
    }

    private func content(_ icon: String, _ text: String, _ w: CGFloat) -> some View {
        let cw = min(78, (w - 24) / 3)
        return HStack(spacing: 2) {
            Sprite(icon).frame(width: cw * 0.5, height: cw * 0.5)
            GameText(text, size: 17, color: Theme.ink, outline: Theme.cream)
        }
        .frame(width: cw)
    }
}

/// Lose screen, not enough coins to continue: a small bag that covers it.
struct RescueOffer: View {
    let close: () -> Void
    @ObservedObject private var store = Store.shared
    private let item = ShopItem.rescue

    var body: some View {
        PanelPopup(maxWidth: 330, close: close) { w in
            GameText(L("rescue_bag"), size: 24, title: true).onAppear { store.refresh() }
            ZStack {
                Sprite("victory_rays").frame(width: w * 0.8, height: w * 0.8).opacity(0.5)
                Sprite(item.art).frame(width: w * 0.6, height: w * 0.46).bob(4, period: 2.2)
            }
            .frame(height: w * 0.5)
            HStack(spacing: 14) {
                HStack(spacing: 4) {
                    Sprite("ico_gold").frame(width: 34, height: 34)
                    GameText(fmt(item.coins), size: 20, color: Theme.ink, outline: Theme.cream)
                }
                HStack(spacing: 2) {
                    Sprite("booster_lullaby").frame(width: 38, height: 38)
                    GameText("×2", size: 17, color: Theme.ink, outline: Theme.cream)
                }
            }
            GameText(L("rescue_bag_text"), size: 13, color: Theme.ink, outline: Theme.cream, lines: 2).frame(width: w)
            ArtButton(art: "btn_green", title: store.price(item), width: min(220, w), height: 62,
                      enabled: store.busy == nil) { Task { await store.buy(item); close() } }
                .pulse(0.04)
            Button { close(); Router.shared.show(.shop) } label: {
                GameText(L("more_coins"), size: 14, color: Theme.ink, outline: Theme.cream).frame(height: 32)
            }
            .buttonStyle(PressStyle())
        }
        .onAppear { Track.log("offer_view", ["offer": "rescue", "level": Player.shared.save.level]) }
    }
}

/// After a purchase or a daily chest: what arrived.
struct RewardPopup: View {
    let art: String
    let coins: Int
    let boosters: [String: Int]
    var title: String = L("thanks")
    let close: () -> Void
    @State private var pop = false
    /// Chests arrive shut, shake, then burst open; the rewards show only after that.
    @State private var opened = false
    @State private var shake = false
    @State private var artAt = CGPoint.zero
    @State private var life = Lifetime()

    private var closedArt: String? { art.hasPrefix("chest_") && art.hasSuffix("_open") ? String(art.dropLast(5)) : nil }
    private var rare: Bool { art.hasPrefix("chest_gold") }

    var body: some View {
        PanelPopup(maxWidth: 320, close: finish) { w in
            GameText(title, size: 26, title: true)
            ZStack {
                if rare {
                    Sprite("fx_rarity_1").frame(width: w * 0.9, height: w * 0.9)
                        .rotationEffect(.degrees(pop ? -30 : 0)).opacity(opened ? 0.55 : 0)
                }
                Sprite("victory_rays").frame(width: w, height: w).rotationEffect(.degrees(pop ? 40 : 0)).opacity(opened ? 0.7 : 0.25)
                if let c = closedArt, !opened {
                    Sprite(c).frame(width: w * 0.6, height: w * 0.5)
                        .rotationEffect(.degrees(shake ? 5 : -5), anchor: .bottom)
                        .scaleEffect(pop ? 1 : 0.3)
                        .transition(.opacity)
                } else {
                    Sprite(art).frame(width: w * 0.6, height: w * 0.5)
                        .scaleEffect(pop ? 1 : 0.3)
                        .transition(.scale(scale: 0.7).combined(with: .opacity))
                }
                if opened {
                    SparkBurst(center: CGPoint(x: w / 2, y: w * 0.3), size: w * 0.45, tint: Color(red: 1, green: 0.85, blue: 0.45),
                               count: rare ? 16 : 11, duration: rare ? 0.9 : 0.65)
                }
            }
            .frame(width: w, height: w * 0.6)
            .background(GeometryReader { g in
                Color.clear.onAppear { let f = g.frame(in: .global); artAt = CGPoint(x: f.midX, y: f.midY) }
            })
            Group {
                if coins > 0 {
                    HStack(spacing: 4) {
                        Sprite("ico_gold").frame(width: 36, height: 36)
                        GameText("+" + fmt(coins), size: 22, color: Theme.ink, outline: Theme.cream)
                    }
                }
                if !boosters.isEmpty {
                    // Equal columns, never wider than the panel.
                    let cw = min(80, (w - 20) / CGFloat(max(1, boosters.count)))
                    HStack(spacing: 10) {
                        ForEach(boosters.keys.sorted(), id: \.self) { k in
                            HStack(spacing: 2) {
                                Sprite(Boosters.icon(k)).frame(width: min(36, cw * 0.48), height: min(36, cw * 0.48))
                                GameText("+\(boosters[k] ?? 0)", size: 17, color: Theme.ink, outline: Theme.cream)
                            }
                            .frame(width: cw)
                        }
                    }
                }
            }
            .opacity(opened ? 1 : 0)
            .scaleEffect(opened ? 1 : 0.6)
            // Greyed until the chest has opened: the prize is seen before it can be dismissed.
            ArtButton(art: "btn_green", title: L("great"), width: min(220, w), height: 62, enabled: opened, action: finish)
        }
        .onDisappear { life.over = true }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.5)) { pop = true }
            guard closedArt != nil, !Juice.muted else { reveal(); return }
            // Shake the shut chest (longer for the golden one), then burst it open.
            let wait = rare ? 1.05 : 0.7
            withAnimation(.easeInOut(duration: 0.09).repeatCount(Int(wait / 0.09), autoreverses: true).delay(0.25)) { shake = true }
            Haptic.tap()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25 + wait) { reveal() }
        }
    }

    private func reveal() {
        guard !life.over, !opened else { return }   // closed during the shake: no sound or buzz on the next screen
        withAnimation(.spring(response: rare ? 0.6 : 0.4, dampingFraction: 0.55)) { opened = true; shake = false }
        Sound.shared.play(.chest)
        if rare { Sound.shared.play(.reveal, volume: 0.7) }
        Haptic.win()
    }

    /// Coins fly to the coin counter as the popup closes.
    private func finish() {
        guard !life.over else { return }   // a second tap while the popup fades
        life.over = true
        let from = artAt
        close()
        if coins > 0 { Juice.shared.flock("ico_gold", count: 4 + min(6, coins / 250), from: from, to: "coins") }
    }
}

enum Boosters {
    static func icon(_ id: String) -> String {
        switch id {
        case "undo": return "act_undo"
        case "shuffle": return "act_shuffle"
        default: return "booster_lullaby"
        }
    }
}

// MARK: - daily reward

struct DailyPopup: View {
    let close: () -> Void
    @ObservedObject private var player = Player.shared
    @State private var claimed: Daily.Reward?

    var body: some View {
        if let r = claimed {
            // Day 7 is a chest: it arrives shut, shakes and opens like every other chest.
            RewardPopup(art: r.art.hasPrefix("chest_") ? r.art + "_open" : r.art, coins: r.coins, boosters: r.boosters, title: L("daily_got"), close: close)
        } else {
            PanelPopup(close: close) { w in
                GameText(L("daily"), size: 26, title: true)
                GameText(L("daily_sub"), size: 14, color: Theme.ink, outline: Theme.cream, lines: 2).frame(width: w)
                let cell = floor((w - 24) / 4)
                VStack(spacing: 8) {
                    HStack(spacing: 8) { ForEach(0..<4) { dayCell($0, size: cell) } }
                    HStack(spacing: 8) {
                        ForEach(4..<6) { dayCell($0, size: cell) }
                        dayCell(6, size: cell * 2 + 8)
                    }
                }
                ArtButton(art: "btn_gold", title: player.dailyReady ? L("claim") : L("come_tomorrow"),
                          width: min(260, w), height: 66, enabled: player.dailyReady) {
                    guard let r = player.claimDaily() else { return }
                    Track.log("daily_claim", ["day": player.save.dailyDay == 0 ? 7 : player.save.dailyDay])
                    Track.earn("coins", r.coins, from: "daily")
                    Sound.shared.play(.chest)
                    withAnimation(.easeInOut(duration: 0.25)) { claimed = r }
                }
                .pulse(0.04, active: player.dailyReady)
            }
        }
    }

    private func dayCell(_ i: Int, size: CGFloat) -> some View {
        let r = Daily.rewards[i]
        let day = player.save.dailyDay
        let done = i < day
        let now = i == day && player.dailyReady
        return ZStack {
            Sprite("glow_cell")
                .frame(width: size, height: 96)
                .opacity(now ? 1 : 0.35)
                .pulse(0.05, active: now)
            VStack(spacing: 0) {
                GameText(L("day_n", i + 1), size: 12).frame(width: size - 4)
                Sprite(r.art).frame(width: min(size, 90) * 0.7, height: 44)
                    .saturation(done ? 0 : 1).opacity(done ? 0.55 : 1)
                GameText(r.coins > 0 ? fmt(r.coins) : "+\(r.boosters.values.reduce(0, +))", size: 13)
            }
            if done { Sprite("seal_check").frame(width: 34, height: 34).offset(y: 6) }
        }
        .frame(width: size, height: 96)
    }
}

// MARK: - settings

struct SettingsPopup: View {
    let close: () -> Void
    @ObservedObject private var player = Player.shared

    var body: some View {
        PanelPopup(maxWidth: 340, close: close) { w in
            GameText(L("settings"), size: 26, title: true)
            toggle(L("sound"), on: player.save.sound, width: w) {
                player.update { $0.sound.toggle() }
                Sound.shared.play(.click)
            }
            toggle(L("music"), on: player.save.music, width: w) {
                player.update { $0.music.toggle() }
                if player.save.music { Sound.shared.music(.hall) } else { Sound.shared.stopMusic() }
            }
            toggle(L("vibration"), on: player.save.vibration, width: w) {
                player.update { $0.vibration.toggle() }
                Haptic.tap()
            }
            ArtButton(art: "btn_wood", title: L("leaderboards"), width: w, height: 54) { GC.showBoards() }
            ArtButton(art: "btn_wood", title: L("support"), width: w, height: 54) { Support.open() }
            ArtButton(art: "btn_wood", title: L("privacy_ads"), width: w, height: 54) { Ads.shared.showPrivacyOptions() }
            ArtButton(art: "btn_wood", title: L("restore_purchases"), width: w, height: 54) {
                Task { await Store.shared.restore() }
            }
            Text(L("credits"))
                .font(Theme.font(12)).foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: w)
            HStack(spacing: 14) {
                GameText("v" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                         + " (" + (Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1") + ")",
                         size: 12, color: Theme.ink, outline: Theme.cream)
                Button {
                    if let u = URL(string: "https://baturinigor.github.io/HushHoard/privacy.html") { UIApplication.shared.open(u) }
                } label: {
                    GameText(L("privacy_policy"), size: 12, color: Theme.ink, outline: Theme.cream)
                }
                .buttonStyle(PressStyle())
            }
        }
    }

    private func toggle(_ title: String, on: Bool, width: CGFloat, _ action: @escaping () -> Void) -> some View {
        HStack {
            GameText(title, size: 20, color: Theme.ink, outline: Theme.cream)
            Spacer(minLength: 0)
            ArtButton(art: on ? "btn_green" : "btn_red", title: L(on ? "on" : "off"), width: 110, height: 50, action: action)
        }
        .frame(width: width)
    }
}

// MARK: - chapter doors

struct ChaptersPopup: View {
    let close: () -> Void
    @ObservedObject private var player = Player.shared
    static let doorArt = ["cave": "door_0", "pirate": "door_2", "tomb": "door_3", "ice": "door_4",
                          "sky": "door_5", "ship": "door_6", "haunted": "door_7", "forge": "door_1"]

    var body: some View {
        PanelPopup(close: close) { w in
            GameText(L("chapters"), size: 26, title: true)
            let cell = floor((w - 24) / 4)
            VStack(spacing: 10) {
                ForEach(0..<2) { r in
                    HStack(spacing: 8) {
                        ForEach(0..<4) { c in door(Chapters.all[r * 4 + c], index: r * 4 + c, size: cell) }
                    }
                }
            }
            GameText(L("chapters_sub"), size: 13, color: Theme.ink, outline: Theme.cream, lines: 2)
                .frame(width: w)
        }
    }

    private func door(_ ch: Chapter, index: Int, size: CGFloat) -> some View {
        let first = index * Chapters.levelsPerChapter + 1
        let last = first + Chapters.levelsPerChapter - 1
        let lvl = player.save.level
        let open = lvl >= first
        let done = lvl > last
        return VStack(spacing: 2) {
            ZStack {
                Sprite(Self.doorArt[ch.id] ?? "door_0")
                    .frame(width: size, height: size * 1.2)
                    .saturation(open ? 1 : 0).opacity(open ? 1 : 0.55)
                if done {
                    // The chapter's boss trophy stands in front of a finished door.
                    Sprite("trophy_\(ch.id)").frame(width: size * 0.62, height: size * 0.62).offset(y: size * 0.3)
                } else if !open {
                    Sprite("seal_2").frame(width: size * 0.42, height: size * 0.42)
                }
            }
            GameText(L("door_\(ch.id)"), size: 12, color: Theme.ink, outline: Theme.cream)
                .frame(width: size, height: 18)
            // Digits are wider in the CJK fonts: the range keeps its natural width (it may reach into the gap
            // between doors) instead of being cut to "101–1…".
            GameText("\(first)–\(last)", size: 12, color: Theme.ink, outline: Theme.cream)
                .fixedSize(horizontal: true, vertical: false)
                .frame(width: size)
        }
    }
}
