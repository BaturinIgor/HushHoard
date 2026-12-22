//
//  AlbumView.swift
//  Treasure album: one 16-card set per chapter. Cards come from star chests (3 cards each),
//  a finished set pays coins and boosters. Missing cards show as dark silhouettes of the art.
//

import SwiftUI

struct AlbumPopup: View {
    let close: () -> Void
    @ObservedObject private var player = Player.shared
    @State private var page = min(Chapters.all.count - 1, max(0, Player.shared.unlockedChapters - 1))
    @State private var opening: Album.Opening?
    @State private var odds: Bool

    init(showOdds: Bool = false, close: @escaping () -> Void) {
        self.close = close
        _odds = State(initialValue: showOdds)
    }

    var body: some View {
        if let o = opening {
            ChestReveal(opening: o) { withAnimation(.easeInOut(duration: 0.25)) { opening = nil } }
        } else if odds {
            // What a chest can hold, shown before any chest is opened.
            PanelPopup(maxWidth: 340, close: { withAnimation(.easeInOut(duration: 0.2)) { odds = false } }) { w in
                GameText(L("odds"), size: 26, title: true)
                Sprite("chest_gold").frame(width: w * 0.4, height: w * 0.3)
                ForEach([L("odds_1"), L("odds_2"), L("odds_3", Album.newestShare, 100 - Album.newestShare), L("odds_4", Album.dupeCoins)], id: \.self) { t in
                    GameText(t, size: 14, color: Theme.ink, outline: Theme.cream, lines: 4).frame(width: w)
                }
                ArtButton(art: "btn_green", title: L("got_it"), width: min(220, w), height: 60) {
                    withAnimation(.easeInOut(duration: 0.2)) { odds = false }
                }
            }
            .transition(.opacity)
        } else {
            PanelPopup(close: close) { w in
                let ch = Chapters.all[page]
                let open = page < player.unlockedChapters
                GameText(L("album"), size: 26, title: true)
                HStack(spacing: 8) {
                    arrow("album_left", enabled: page > 0) { page -= 1 }
                    VStack(spacing: 0) {
                        GameText(L("chapter_\(ch.id)"), size: 16, color: Theme.ink, outline: Theme.cream)
                        GameText(player.save.setsDone.contains(ch.id) ? "16/16" : "\(player.setCount(ch))/16", size: 13,
                                 color: Theme.ink, outline: Theme.cream)
                    }
                    .frame(width: w - 2 * 52 - 16)
                    arrow("album_right", enabled: page < Chapters.all.count - 1) { page += 1 }
                }
                let cw = floor((w - 18) / 4)
                VStack(spacing: 6) {
                    ForEach(0..<4) { r in
                        HStack(spacing: 6) {
                            ForEach(0..<4) { c in card(ch.kinds[r * 4 + c], legendary: ch.id == "forge", open: open, width: cw) }
                        }
                    }
                }
                if !open {
                    GameText(L("locked_chapter"), size: 13, color: Theme.ink, outline: Theme.cream)
                }
                let can = player.save.stars >= Album.chestCost
                let canCoins = player.save.coins >= Album.chestCoins
                let bw = min(w, 300)
                // "Open a chest" is itself a button: it shows what a chest holds and the odds, before any is opened.
                ArtButton(art: "btn_wood", title: L("open_chest"), subtitle: L("odds"), width: bw, height: 46) {
                    Sound.shared.play(.click)
                    Track.log("album_odds")
                    withAnimation(.easeInOut(duration: 0.2)) { odds = true }
                }
                HStack(spacing: 8) {
                    // Price IS the title: the icon plus a number always fits half the row.
                    ArtButton(art: "btn_gold", title: "\(Album.chestCost)",
                              icon: "ico_star", width: (bw - 8) / 2, height: 54, enabled: can) {
                        guard let o = player.openChest() else { return }
                        Track.spend("stars", Album.chestCost, on: "album_chest")
                        Track.log("album_chest", ["new": o.newCards.count, "sets": o.finishedSets.count, "pay": "stars"])
                        Sound.shared.play(.chest)
                        withAnimation(.easeInOut(duration: 0.25)) { opening = o }
                    }
                    .pulse(0.03, active: can)
                    // Same chest for coins (greyed, never hidden, when short).
                    ArtButton(art: "btn_wood", title: fmt(Album.chestCoins), icon: "ico_gold",
                              width: (bw - 8) / 2, height: 54, enabled: canCoins) {
                        guard let o = player.openChest(coins: true) else { return }
                        Track.spend("coins", Album.chestCoins, on: "album_chest")
                        Track.log("album_chest", ["new": o.newCards.count, "sets": o.finishedSets.count, "pay": "coins"])
                        Sound.shared.play(.chest)
                        withAnimation(.easeInOut(duration: 0.25)) { opening = o }
                    }
                    .saturation(canCoins ? 1 : 0).opacity(canCoins ? 1 : 0.6)
                }
            }
        }
    }

    private func arrow(_ t: String, enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button { Sound.shared.play(.click); withAnimation(.easeInOut(duration: 0.2)) { action() } } label: {
            Sprite(t).frame(width: 52, height: 44)
            .saturation(enabled ? 1 : 0).opacity(enabled ? 1 : 0.5)
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
    }

    private func card(_ kind: String, legendary: Bool, open: Bool, width: CGFloat) -> some View {
        let have = player.owned(kind)
        return ZStack {
            Sprite(legendary ? "card_legendary" : (player.save.cards[kind] ?? 0) > 1 ? "card_rare" : "card_common")
                .frame(width: width, height: width * 1.3)
                .saturation(have ? 1 : 0).opacity(have ? 1 : 0.6)
            Sprite(kind)
                .frame(width: width * 0.66, height: width * 0.66)
                .brightness(have ? 0 : -1)
                .opacity(have ? 1 : (open ? 0.45 : 0.2))
            if have, let n = player.save.cards[kind], n > 1 {
                GameText("×\(n)", size: 12).offset(x: width * 0.26, y: width * 0.48)
            }
        }
        .frame(width: width, height: width * 1.3)
    }
}

/// Three cards flip in one by one; new ones get a tag, a finished set gets a banner.
struct ChestReveal: View {
    let opening: Album.Opening
    let close: () -> Void
    @State private var shown = 0

    var body: some View {
        PanelPopup(maxWidth: 340, close: close) { w in
            GameText(L("chest"), size: 26, title: true)
            Sprite("chest_gold_open").frame(width: w * 0.5, height: w * 0.36)
            HStack(spacing: 8) {
                ForEach(0..<3) { k in
                    let kind = opening.cards[k]
                    let isNew = opening.newCards.contains(kind) && opening.cards.firstIndex(of: kind) == k
                    VStack(spacing: 2) {
                        ZStack {
                            Sprite("card_common").frame(width: (w - 16) / 3, height: (w - 16) / 3 * 1.3)
                            Sprite(kind).frame(width: (w - 16) / 3 * 0.66, height: (w - 16) / 3 * 0.66)
                        }
                        .rotation3DEffect(.degrees(k < shown ? 0 : 90), axis: (x: 0, y: 1, z: 0))
                        .opacity(k < shown ? 1 : 0)
                        GameText(isNew ? L("new_card") : L("dupe", Album.dupeCoins), size: 13,
                                 color: isNew ? Color(red: 1, green: 0.86, blue: 0.35) : Theme.cream)
                            .frame(width: (w - 16) / 3)
                            .opacity(k < shown ? 1 : 0)
                    }
                }
            }
            ForEach(opening.finishedSets, id: \.self) { id in
                VStack(spacing: 0) {   // chapter on its own line, never a dangling «· Пещера»
                    GameText(L("chapter_\(id)"), size: 13, color: Theme.ink, outline: Theme.cream)
                    GameText(L("set_done", Album.setCoins), size: 15, color: Theme.ink, outline: Theme.cream)
                }
                .frame(width: w)
            }
            ArtButton(art: "btn_green", title: L("great"), width: min(220, w), height: 60, action: close)
        }
        .onAppear {
            for k in 0..<3 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25 + Double(k) * 0.35) {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { shown = k + 1 }
                    let isNew = opening.newCards.contains(opening.cards[k])
                    Sound.shared.play(isNew ? .reveal : .step, volume: 0.8, pitch: 1 + Float(k) * 0.08)
                    Haptic.tap()
                }
            }
            if !opening.finishedSets.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { Sound.shared.duck(3); Sound.shared.play(.fanfare) }
            }
        }
    }
}
