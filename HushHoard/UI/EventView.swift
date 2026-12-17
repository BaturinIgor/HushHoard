//
//  EventView.swift
//  Weekly event popup: theme, days left, 5-step star track with claims, and the level background picker.
//

import SwiftUI

struct EventPopup: View {
    let close: () -> Void
    @ObservedObject private var player = Player.shared
    @State private var got: Event.Step?
    @State private var bgOwnedBefore = false

    var body: some View {
        if let st = got {
            RewardPopup(art: st.bg ? "chest_gold_open" : (st.coins > 0 ? "chest_silver_open" : "chest_wood_open"),
                        coins: st.coins + (st.bg && bgOwnedBefore ? 500 : 0), boosters: st.boosters,
                        title: L(st.bg && !bgOwnedBefore ? "event_bg_got" : "thanks")) { got = nil }
        } else {
            PanelPopup(maxWidth: 360, close: close) { w in
                GameText(L("event_title"), size: 26, title: true)
                ZStack(alignment: .bottom) {
                    FillArt(Event.banner).frame(width: w, height: w * 0.36).clipped()
                    GameText(L(Event.theme()), size: 20).padding(.bottom, 6)
                }
                .frame(width: w, height: w * 0.36)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                if player.eventOn {
                    HStack {
                        GameText(L("event_days", Event.daysLeft()), size: 14, color: Theme.ink, outline: Theme.cream)
                        Spacer(minLength: 0)
                        HStack(spacing: 3) {
                            Sprite("ico_star").frame(width: 22, height: 22)
                            GameText("\(player.eventPoints)", size: 16, color: Theme.ink, outline: Theme.cream)
                                .frame(width: 44, alignment: .leading)
                        }
                    }
                    .frame(width: w)
                    VStack(spacing: 4) {
                        ForEach(Array(Event.steps.enumerated()), id: \.offset) { i, st in row(i, st, w) }
                    }
                    GameText(L("event_how"), size: 12, color: Theme.ink, outline: Theme.cream, lines: 2).frame(width: w)
                } else {
                    GameText(L("event_locked", Event.minLevel), size: 16, color: Theme.ink, outline: Theme.cream, lines: 2)
                        .frame(width: w)
                    GameText(L("event_prize"), size: 13, color: Theme.ink, outline: Theme.cream, lines: 2).frame(width: w)
                }
                if !player.save.backgrounds.isEmpty { picker(w) }
            }
        }
    }

    private func row(_ i: Int, _ st: Event.Step, _ w: CGFloat) -> some View {
        let claimed = i < player.eventClaimed
        let ready = i == player.eventClaimed && player.eventPoints >= st.need
        return HStack(spacing: 5) {
            Sprite(claimed ? "node_1" : (ready ? "node_0" : (st.bg ? "node_4" : "node_2"))).frame(width: 30, height: 30)
            HStack(spacing: 2) {
                Sprite("ico_star").frame(width: 18, height: 18)
                GameText("\(st.need)", size: 14, color: Theme.ink, outline: Theme.cream).frame(width: 26, alignment: .leading)
            }
            .frame(width: 46, alignment: .leading)
            // Rewards get a fixed column, so every claim button lines up on the right edge.
            let rw = w - 30 - 46 - 74 - 15
            let est = (st.coins > 0 ? 30 + CGFloat(fmt(st.coins).count) * 9 : 0)
                + CGFloat(st.boosters.count) * 28 + CGFloat(st.boosters.values.filter { $0 > 1 }.count) * 22 + (st.bg ? 30 : 0)
            let k = min(1, rw / max(1, est))
            HStack(spacing: 4) {
                if st.coins > 0 {
                    Sprite("ico_gold").frame(width: 22, height: 22)
                    GameText(fmt(st.coins), size: 14, color: Theme.ink, outline: Theme.cream).fixedSize()
                }
                ForEach(st.boosters.keys.sorted(), id: \.self) { k in
                    Sprite(Boosters.icon(k)).frame(width: 24, height: 24)
                    if (st.boosters[k] ?? 0) > 1 { GameText("×\(st.boosters[k] ?? 0)", size: 13, color: Theme.ink, outline: Theme.cream) }
                }
                if st.bg {
                    if player.save.backgrounds.contains(Event.theme()) {   // already owned: gold instead, said plainly
                        GameText("+500", size: 14, color: Theme.ink, outline: Theme.cream).fixedSize()
                    } else {   // the prize itself: this week's level background
                        FillArt("bg_" + Event.theme()).frame(width: 22, height: 36)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                }
            }
            .fixedSize()
            .scaleEffect(k, anchor: .leading)
            .frame(width: rw, alignment: .leading)
            if claimed {
                Sprite("seal_check").frame(width: 34, height: 34).frame(width: 74)
            } else {
                ArtButton(art: ready ? "btn_green" : "btn_wood", title: L("event_claim"),
                          width: 74, height: 36, enabled: ready) {
                    bgOwnedBefore = player.save.backgrounds.contains(Event.theme())
                    if let s = player.claimEvent() { Sound.shared.play(.chest); got = s }
                }
                .opacity(ready ? 1 : 0.5)
            }
        }
        .frame(width: w, height: 40)
    }

    private func picker(_ w: CGFloat) -> some View {
        VStack(spacing: 4) {
            GameText(L("backgrounds"), size: 14, color: Theme.ink, outline: Theme.cream)
            HStack(spacing: 6) {
                thumb("", w)
                ForEach(player.save.backgrounds.prefix(6), id: \.self) { b in thumb(b, w) }
            }
        }
    }

    private func thumb(_ b: String, _ w: CGFloat) -> some View {
        let on = player.save.background == b
        return Button { Sound.shared.play(.click); player.update { $0.background = b } } label: {
            FillArt(b.isEmpty ? "bg_cave" : "bg_" + b)
                .frame(width: 34, height: 52).clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(on ? Color(red: 1, green: 0.8, blue: 0.2) : Color.clear, lineWidth: 3))
        }
        .buttonStyle(PressStyle())
    }
}

/// Our own question before the system one, so a "no" doesn't close the door for good.
struct NotifyAsk: View {
    let close: () -> Void

    /// «Later» is really later: ask again 10 levels on, at most twice more.
    private func later() {
        Track.log("notify_later", ["level": Player.shared.save.level])
        Player.shared.update { s in
            if s.notifyLater >= 30 { s.notifyAsked = true } else { s.notifyLater = s.level + 10 }
        }
    }

    var body: some View {
        PanelPopup(maxWidth: 320, close: { later(); close() }) { w in
            GameText(L("notify_ask_title"), size: 22, title: true, lines: 2).frame(width: w)
            Sprite("keeper_sleep").frame(width: w * 0.8, height: w * 0.36)
            GameText(L("notify_ask_text"), size: 14, color: Theme.ink, outline: Theme.cream, lines: 3).frame(width: w)
            ArtButton(art: "btn_green", title: L("yes"), width: min(200, w), height: 58) { close(); Notify.ask() }
            Button { later(); close() } label: {
                GameText(L("later"), size: 15, color: Theme.ink, outline: Theme.cream).frame(height: 32)
            }
            .buttonStyle(PressStyle())
        }
    }
}
