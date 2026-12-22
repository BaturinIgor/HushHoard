//
//  HallView.swift
//  The treasure hall: the dragon sleeps on a hoard that grows, 8 objects are restored with stars
//  in 3 stages each. Big Play button below. One screen, no scroll.
//

import SwiftUI

/// Where each hall object stands, in fractions of hall_bg (756×1344): centre x, centre y, width.
enum HallLayout {
    static let spots: [String: (x: CGFloat, y: CGFloat, w: CGFloat)] = [
        "window": (0.135, 0.19, 0.20),
        "chandelier": (0.50, 0.15, 0.34),
        "banners": (0.50, 0.35, 0.44),
        "armor": (0.12, 0.50, 0.15),
        "showcase": (0.88, 0.50, 0.18),
        "throne": (0.50, 0.53, 0.25),
        "fountain": (0.17, 0.84, 0.30),
        "carpet": (0.50, 0.93, 0.56),
    ]
    static let hoard = (x: CGFloat(0.5), y: CGFloat(0.665), w: CGFloat(0.50))
    static let keeper = (x: CGFloat(0.5), y: CGFloat(0.60), w: CGFloat(0.46))
    /// Draw order back to front.
    static let order = ["window", "banners", "throne", "armor", "showcase", "chandelier", "carpet", "fountain"]
}

/// The dragon breathes only while the hall is in view (not under a popup's veil).
private struct BreatheUncovered: ViewModifier {
    @ObservedObject private var router = Router.shared
    func body(content: Content) -> some View { content.modifier(Breathe(active: router.popup == nil)) }
}

struct HallView: View {
    @ObservedObject private var player = Player.shared
    @State private var popped: String?
    @State private var poofFrame = 0

    var body: some View {
        ZStack {
            GeometryReader { g in
                art(size: g.size)
            }
            .ignoresSafeArea()
            GeometryReader { g in
                ui(width: g.size.width)
            }
        }
        .overlay {
            if let r = player.settled {
                PanelPopup(maxWidth: 340, close: { withAnimation(.easeInOut(duration: 0.25)) { player.settled = nil } }) { w in
                    GameText(L("live_settled"), size: 24, title: true)
                    GameText(L("live_settled_sub"), size: 14, color: Theme.ink, outline: Theme.cream, lines: 3).frame(width: w)
                    RewardLine(r: r).fixedSize().modifier(FitWidth(width: w, alignment: .center))
                    ArtButton(art: "btn_green", title: L("great"), width: min(w, 220), height: 54) {
                        withAnimation(.easeInOut(duration: 0.25)) { player.settled = nil }
                    }
                }
                .transition(.opacity)
            }
        }
        .onAppear { arrive() }
    }

    // MARK: art layer (full screen, mapped onto the background like scaledToFill)

    private func art(size: CGSize) -> some View {
        let bw: CGFloat = 756, bh: CGFloat = 1344
        let s = max(size.width / bw, size.height / bh)
        let ox = (size.width - bw * s) / 2, oy = (size.height - bh * s) / 2
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * bw * s, y: oy + y * bh * s) }
        let w = bw * s
        return ZStack(alignment: .topLeading) {
            Sprite("hall_bg").frame(width: bw * s, height: bh * s).position(pt(0.5, 0.5))
            ForEach(HallLayout.order.filter { ["window", "banners", "throne", "armor", "showcase", "chandelier"].contains($0) }, id: \.self) { o in
                object(o, pt: pt, w: w)
            }
            Sprite(Hall.hoardImage(totalStages: player.hallStagesTotal, rank: player.save.hoardRank))
                .shine(true, every: 4...8)
                .frame(width: w * HallLayout.hoard.w * Hall.hoardScale(rank: player.save.hoardRank))
                .animation(.spring(response: 0.45, dampingFraction: 0.55), value: player.save.hoardRank)
                .position(pt(HallLayout.hoard.x, HallLayout.hoard.y))
            Sprite(player.save.live.skins.contains(Expedition.skin) ? "skin_explorer" : "keeper_sleep")
                .frame(width: w * HallLayout.keeper.w)
                .modifier(BreatheUncovered())
                .position(pt(HallLayout.keeper.x, HallLayout.keeper.y))
            ForEach(["carpet", "fountain"], id: \.self) { o in object(o, pt: pt, w: w) }
            Motes(rect: CGRect(x: 16, y: size.height * 0.3, width: size.width - 32, height: size.height * 0.4), count: 6)
                .frame(width: size.width, height: size.height)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    @ViewBuilder
    private func object(_ o: String, pt: (CGFloat, CGFloat) -> CGPoint, w: CGFloat) -> some View {
        let st = player.stage(o)
        if st > 0, let spot = HallLayout.spots[o] {
            ZStack {
                Sprite("hall_\(o)_\(st)")
                    .shine(st >= Hall.stages, every: 6...13)   // fully restored treasures glint now and then
                    .id("\(o)_\(st)")
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                if popped == o {
                    Sprite("vfx_poof_\(poofFrame + 1)").scaleEffect(1.3)
                }
            }
            .frame(width: w * spot.w)
            .position(pt(spot.x, spot.y))
        }
    }

    // MARK: UI layer (inside safe area)

    private func ui(width: CGFloat) -> some View {
        let ch = Chapters.of(level: player.save.level)
        let next = player.nextHallStep
        return VStack(spacing: 10) {
            HStack {
                Button { Sound.shared.play(.click); Router.shared.show(.shop) } label: {
                    CurrencyPill(icon: "ico_gold", value: fmt(player.save.coins), width: 104, amount: player.save.coins, key: "coins")
                }
                .buttonStyle(PressStyle())
                Spacer(minLength: 0)
                CurrencyPill(icon: "ico_star", value: fmt(player.save.stars), width: 104, amount: player.save.stars, key: "stars")
            }
            .frame(width: width - 32)
            HStack(spacing: 0) {
                IconButton(icon: "act_settings", label: L("lbl_settings"), size: iconSize(width), labelWidth: (width - 32) / 6, plaque: true) { Router.shared.show(.settings) }
                IconButton(icon: "act_map", label: L("lbl_map"), size: iconSize(width), labelWidth: (width - 32) / 6, plaque: true) { Router.shared.show(.chapters) }
                IconButton(icon: "act_album", label: L("lbl_album"), size: iconSize(width), labelWidth: (width - 32) / 6, plaque: true, dot: player.save.stars >= Album.chestCost && player.nextHallStep == nil) { Router.shared.show(.album) }
                IconButton(icon: "act_gift", label: L("lbl_gift"), size: iconSize(width), labelWidth: (width - 32) / 6, plaque: true, dot: player.dailyReady) { Router.shared.show(.daily) }
                IconButton(icon: "ico_trophy", label: L("lbl_event"), size: iconSize(width), labelWidth: (width - 32) / 6, plaque: true, dot: player.eventClaimable) { Router.shared.show(.event) }
                    .opacity(player.eventOn ? 1 : 0.5)
                IconButton(icon: "act_shop", label: L("lbl_shop"), size: iconSize(width), labelWidth: (width - 32) / 6, plaque: true, dot: player.save.piggy >= Piggy.open) { Router.shared.show(.shop) }
            }
            .frame(width: width - 32)
            ZStack {
                Stretch("plate", cap: 0.3)
                GameText(L("chapter_\(ch.id)"), size: 17).padding(.horizontal, 14)
            }
            .frame(width: min(width - 32, 260), height: 46)
            LiveTiles(width: width)
            Spacer(minLength: 0)
            hoardButton(width: width)
            if let n = next {
                let can = player.save.stars >= n.cost
                ArtButton(art: "btn_gold", title: L("restore"),
                          subtitle: can ? "\(n.cost)" : L("need_stars", n.cost - player.save.stars),
                          icon: "ico_star", width: min(width - 32, 300), height: 70, enabled: can) {
                    restore()
                }
                .pulse(0.03, active: can)
            } else {
                let can = player.save.stars >= Album.chestCost
                ArtButton(art: "btn_gold", title: L("open_chest"),
                          subtitle: can ? "\(Album.chestCost)" : L("need_stars", Album.chestCost - player.save.stars),
                          icon: "ico_star", width: min(width - 32, 300), height: 70, enabled: can) {
                    Router.shared.show(.album)
                }
                .pulse(0.03, active: can)
            }
            ArtButton(art: "btn_green", title: L("level_n", player.save.level), width: min(width - 32, 320), height: 84) {
                Router.shared.go(.level(player.save.level))
            }
            .pulse(0.04, active: player.nextHallStep.map { player.save.stars < $0.cost } ?? true)
            .padding(.bottom, 12)
        }
        .frame(width: width)
        .padding(.top, 8)
    }

    /// Dragon's hoard: coins buy ranks, the pile under the dragon grows. Greyed before its level and when complete.
    private func hoardButton(width: CGFloat) -> some View {
        let open = player.save.level >= Hall.hoardFromLevel
        let n = player.nextHoard
        let can = open && (n.map { player.save.coins >= $0.cost } ?? false)
        // One short line, so the plank hides as little of the pile as possible on a small phone.
        let title = !open ? "\(L("hoard_grow")) · \(L("level_short", Hall.hoardFromLevel))"
            : n.map { "\(L("hoard_grow")) \($0.rank)/\(Hall.hoardMax) · \(fmt($0.cost))" } ?? "\(L("hoard_grow")) \(Hall.hoardMax)/\(Hall.hoardMax)"
        return ArtButton(art: "btn_wood", title: title, icon: "ico_gold",
                         width: min(width - 32, 280), height: 40, enabled: can) {
            guard let r = player.growHoard(), let c = n?.cost else { return }
            Track.spend("coins", c, on: "hoard_\(r)")
            Haptic.win()
            Sound.shared.play(.coin)
            Sound.shared.play(.stamp, volume: 0.6)
            if !Hall.hoardGift(rank: r).isEmpty { Router.shared.say(L("hoard_gift")) }
        }
    }

    /// Six icons always fit inside the 16 pt margins.
    private func iconSize(_ width: CGFloat) -> CGFloat { min(48, (width - 32) / 6 - 12) }

    private func arrive() {
        Sound.shared.music(.hall)
        if !Services.isTesting { CloudSave.applyPending() }
        _ = player.settleLive()
        if player.settled != nil { Sound.shared.play(.coin); return }
        Router.shared.takeDeepLink()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            guard Router.shared.popup == nil, Router.shared.screen == .hall, !Services.isTesting else { return }
            if player.dailyReady && player.save.level >= 3 { Router.shared.show(.daily) }
            else if player.save.level >= max(4, player.save.notifyLater) && !player.save.notifyAsked { Router.shared.show(.notify) }
            else { Router.shared.maybeOffer() }
        }
    }

    private func restore() {
        guard let n = player.nextHallStep else { return }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) {
            guard let o = player.restoreNext() else { return }
            popped = o
        }
        Track.hall(n.obj, stage: n.stage, stars: n.cost)
        if n.stage + 1 >= Hall.stages { Review.happy("hall") }
        Track.spend("stars", n.cost, on: "hall_\(n.obj)")
        Haptic.win()
        Sound.shared.play(.stamp)
        Sound.shared.play(.reveal, volume: 0.7)
        poofFrame = 0
        for f in 1...3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.09 * Double(f)) {
                if f < 3 { poofFrame = f } else { popped = nil }
            }
        }
    }
}
