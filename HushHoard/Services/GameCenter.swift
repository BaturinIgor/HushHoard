//
//  GameCenter.swift
//  Game Center sign-in (quiet, never blocks play), 2 leaderboards and 8 achievements.
//  Ids live in tools/ci/store_catalog.json; create them with asc.yml `gamecenter`.
//

import Foundation
import GameKit
import UIKit

enum GC {
    static let prefix = "com.dawnwell.hushhoard."
    static let boardStars = prefix + "lb.stars"
    static let boardLevel = prefix + "lb.level"

    /// (id suffix, target) checked after every win / chest.
    static let achievements: [(String, (PlayerSave) -> Bool)] = [
        ("first_win", { $0.level > 1 }),
        ("levels_20", { $0.level > 20 }),
        ("levels_100", { $0.level > 100 }),
        ("levels_300", { $0.level > 300 }),
        ("hall_done", { s in Hall.objects.allSatisfy { (s.hall[$0] ?? 0) >= Hall.stages } }),
        ("first_set", { !$0.setsDone.isEmpty }),
        ("streak_10", { $0.bestStreak >= 10 }),
        ("stars_100", { $0.levelStars.values.reduce(0, +) >= 100 }),
    ]

    private static var reported: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "gc.reported") ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: "gc.reported") }
    }

    static var on: Bool { GKLocalPlayer.local.isAuthenticated }

    static func start() {
        GKLocalPlayer.local.authenticateHandler = { vc, _ in
            if let vc, let top = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first?.keyWindow?.rootViewController {
                top.present(vc, animated: true)
                return
            }
            if on { Task { @MainActor in report() } }
        }
    }

    @MainActor static func report() {
        guard on else { return }
        let s = Player.shared.save
        GKLeaderboard.submitScore(s.levelStars.values.reduce(0, +), context: 0, player: GKLocalPlayer.local,
                                  leaderboardIDs: [boardStars]) { _ in }
        GKLeaderboard.submitScore(s.level - 1, context: 0, player: GKLocalPlayer.local,
                                  leaderboardIDs: [boardLevel]) { _ in }
        var done = reported
        let fresh = achievements.filter { !done.contains($0.0) && $0.1(s) }.map { id, _ -> GKAchievement in
            let a = GKAchievement(identifier: prefix + "ach." + id)
            a.percentComplete = 100; a.showsCompletionBanner = true
            return a
        }
        guard !fresh.isEmpty else { return }
        GKAchievement.report(fresh) { err in
            guard err == nil else { return }
            DispatchQueue.main.async {
                fresh.forEach { done.insert(String($0.identifier.dropFirst(prefix.count + 4))) }
                reported = done
            }
        }
    }

    static func showBoards() {
        guard on else { start(); return }
        GKAccessPoint.shared.trigger(state: .leaderboards) {}
    }
}

/// iCloud key-value backup of the whole save: survives a reinstall and moves to a new iPhone.
/// Written with the local save; read once at launch and taken only when it is further ahead.
enum CloudSave {
    private static let key = "hush.save.v1"
    private static var kv: NSUbiquitousKeyValueStore { .default }

    /// iCloud had a newer save while a level was running: merge it when the player is back in the hall.
    static var pending = false
    /// Level of the iCloud save when it was last read and found ahead (0 = not ahead). Cheap check for write().
    static var aheadLevel = 0

    static func write(_ s: PlayerSave) {
        guard let d = try? JSONEncoder().encode(s) else { return }
        write(d, level: s.level)
    }

    /// Already encoded save (Player encodes once, off the main thread, for disk and iCloud).
    static func write(_ d: Data, level: Int) {
        guard d.count < 900_000 else { return }
        // Never overwrite a save that is further ahead (a reinstall whose first sync came mid-level).
        if aheadLevel > level { pending = true; return }
        kv.set(d, forKey: key)
    }

    /// Called on arriving in the hall.
    static func applyPending() {
        guard pending else { return }
        pending = false
        if let c = newer(than: Player.shared.save) {
            Player.shared.replace(merge(c, into: Player.shared.save))
            Track.log("icloud_restore", ["level": Player.shared.save.level, "late": 1])
        }
    }

    /// Returns the iCloud save when it is ahead of the local one (more levels, or same level and more stars).
    static func newer(than local: PlayerSave) -> PlayerSave? {
        kv.synchronize()
        guard let d = kv.data(forKey: key), let s = try? JSONDecoder().decode(PlayerSave.self, from: d) else { return nil }
        let a = (s.level, s.levelStars.values.reduce(0, +)), b = (local.level, local.levelStars.values.reduce(0, +))
        aheadLevel = a > b ? s.level : 0
        return a > b ? s : nil
    }

    /// Progress from the save that is further ahead; purchases and currencies are never lost from either side.
    static func merge(_ cloud: PlayerSave, into local: PlayerSave) -> PlayerSave {
        var m = cloud
        m.coins = max(cloud.coins, local.coins)
        for (k, v) in local.boosters { m.boosters[k] = max(v, cloud.boosters[k] ?? 0) }
        m.grantedTx = Array(Set(cloud.grantedTx + local.grantedTx))
        m.starterBought = cloud.starterBought || local.starterBought
        m.firstPackBought = cloud.firstPackBought || local.firstPackBought
        m.paidCount = max(cloud.paidCount, local.paidCount)
        for (k, v) in local.levelStars { m.levelStars[k] = max(v, cloud.levelStars[k] ?? 0) }
        for (k, v) in local.cards { m.cards[k] = max(v, cloud.cards[k] ?? 0) }
        m.backgrounds = Array(Set(cloud.backgrounds + local.backgrounds)).sorted()
        if local.paidCount > cloud.paidCount { m.piggy = local.piggy }
        m.setsDone = Array(Set(cloud.setsDone + local.setsDone)).sorted()
        if local.dailyLast > cloud.dailyLast { m.dailyLast = local.dailyLast; m.dailyDay = local.dailyDay }
        m.seenIntros = Array(Set(cloud.seenIntros + local.seenIntros)).sorted()
        m.hoardRank = max(cloud.hoardRank, local.hoardRank)
        // Coins spent on the hoard must not come back from the other device, and coins earned or bought there must
        // not vanish: the side with fewer ranks pays for the missing ranks, then the richer wallet wins.
        if cloud.hoardRank != local.hoardRank {
            let (hi, lo) = cloud.hoardRank > local.hoardRank ? (cloud, local) : (local, cloud)
            let owed = (lo.hoardRank + 1...hi.hoardRank).reduce(0) { $0 + Hall.hoardCost(rank: $1) }
            m.coins = max(hi.coins, lo.coins - owed)
        }
        // Live events: keep the side further along in the current expedition; golden path and skins are never lost.
        let lc = cloud.live, ll = local.live
        if ll.expId > lc.expId || (ll.expId == lc.expId && (ll.expStep, ll.expPearls) > (lc.expStep, lc.expPearls)) { m.live = ll }
        if lc.expGold == m.live.expId || ll.expGold == m.live.expId { m.live.expGold = m.live.expId }
        m.live.skins = Array(Set(lc.skins + ll.skins)).sorted()
        m.sound = local.sound; m.music = local.music; m.vibration = local.vibration
        return m
    }

    static func start() {
        if let c = newer(than: Player.shared.save) {
            let s = merge(c, into: Player.shared.save)
            Player.shared.replace(s)
            Track.log("icloud_restore", ["level": s.level])
        }
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                               object: kv, queue: .main) { _ in
            // Never swap the save under a level in progress; the next launch or change picks it up.
            if case .level = Router.shared.screen { pending = true; _ = newer(than: Player.shared.save); return }
            if let c = newer(than: Player.shared.save) { Player.shared.replace(merge(c, into: Player.shared.save)) }
        }
    }
}
