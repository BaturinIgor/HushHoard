//
//  Player.swift
//  The save: level, coins, stars, boosters, the treasure hall. JSON in UserDefaults,
//  mirrored to Firestore by Cloud (players/{uid}) for future clans.
//

import Foundation
import Combine

struct PlayerSave: Codable, Equatable {
    var level = 1
    var coins = 100
    var stars = 0
    var boosters: [String: Int] = ["undo": 3, "shuffle": 2, "lullaby": 1]
    /// Treasure hall: stage 0…3 of each object (0 = ruined, not shown).
    var hall: [String: Int] = [:]
    var sound = true
    var music = true
    var firstWinSeen = false
    // shop
    var grantedTx: [String] = []
    var paidCount = 0
    var starterBought = false
    var firstPackBought = false
    var offerShownDay = ""
    // daily reward: day 0…6 of the 7-day calendar, last claim date "yyyy-MM-dd"
    var dailyDay = 0
    var dailyLast = ""
    // win streak (bonus coins), best combo
    var streak = 0
    var bestCombo = 0

    init() {}

    /// Missing keys keep their defaults, so old saves load after an update.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let z = PlayerSave()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? def }
        level = v(.level, z.level); coins = v(.coins, z.coins); stars = v(.stars, z.stars)
        boosters = v(.boosters, z.boosters); hall = v(.hall, z.hall); sound = v(.sound, z.sound)
        music = v(.music, z.music); firstWinSeen = v(.firstWinSeen, z.firstWinSeen)
        grantedTx = v(.grantedTx, z.grantedTx); paidCount = v(.paidCount, z.paidCount)
        starterBought = v(.starterBought, z.starterBought); firstPackBought = v(.firstPackBought, z.firstPackBought); offerShownDay = v(.offerShownDay, z.offerShownDay)
        dailyDay = v(.dailyDay, z.dailyDay); dailyLast = v(.dailyLast, z.dailyLast)
        streak = v(.streak, z.streak); bestCombo = v(.bestCombo, z.bestCombo)
    }
}

/// 7-day login calendar. Day 7 is a gold chest. Missing a day never resets progress (no punishment).
enum Daily {
    struct Reward { let coins: Int; let boosters: [String: Int]; let art: String }
    static let rewards: [Reward] = [
        Reward(coins: 50, boosters: [:], art: "shop_coin_packs_0"),
        Reward(coins: 0, boosters: ["undo": 1], art: "act_undo"),
        Reward(coins: 100, boosters: [:], art: "shop_coin_packs_1"),
        Reward(coins: 0, boosters: ["shuffle": 1], art: "act_shuffle"),
        Reward(coins: 150, boosters: [:], art: "shop_coin_packs_2"),
        Reward(coins: 0, boosters: ["lullaby": 1], art: "booster_lullaby"),
        Reward(coins: 300, boosters: ["undo": 1, "shuffle": 1, "lullaby": 1], art: "chest_gold"),
    ]
    static func today(_ date: Date = Date()) -> String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"; return f.string(from: date)
    }
}

/// The treasure hall meta: 8 objects × 3 stages, paid with stars from wins.
enum Hall {
    static let objects = ["carpet", "chandelier", "banners", "window", "armor", "showcase", "fountain", "throne"]
    static let stages = 3
    static func cost(_ obj: String, stage: Int) -> Int { [1, 2, 3][min(2, stage)] }
    /// Hoard pile under the dragon grows with the whole hall.
    static func hoardImage(totalStages: Int) -> String { "hoard_\(min(4, 1 + totalStages / 6))" }
}

final class Player: ObservableObject {
    static let shared = Player()

    @Published private(set) var save: PlayerSave
    private let key: String
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, key: String = "hush.save.v1") {
        self.defaults = defaults
        self.key = key
        if let d = defaults.data(forKey: key), let s = try? JSONDecoder().decode(PlayerSave.self, from: d) {
            save = s
        } else {
            save = PlayerSave()
        }
    }

    func update(_ f: (inout PlayerSave) -> Void) {
        var s = save
        f(&s)
        guard s != save else { return }
        save = s
        if let d = try? JSONEncoder().encode(s) { defaults.set(d, forKey: key) }
    }

    func replace(_ s: PlayerSave) { update { $0 = s } }

    // MARK: results

    static func winCoins(level: Int, noiseLeftFraction: Double) -> Int {
        10 + min(20, level / 5) + Int((noiseLeftFraction * 10).rounded())
    }

    func win(level: Int, coins: Int) {
        update { s in
            if level == s.level { s.level += 1 }
            s.stars += 1
            s.coins += coins
            s.streak += 1
        }
        Cloud.shared.push()
    }

    func booster(_ id: String) -> Int { save.boosters[id] ?? 0 }

    func useBooster(_ id: String) -> Bool {
        guard booster(id) > 0 else { return false }
        update { $0.boosters[id, default: 0] -= 1 }
        return true
    }

    /// Buy one booster for coins.
    func buyBooster(_ id: String, price: Int) -> Bool {
        guard save.coins >= price else { return false }
        update { s in s.coins -= price; s.boosters[id, default: 0] += 1 }
        return true
    }

    func lose() { update { $0.streak = 0 } }

    // MARK: daily

    var dailyReady: Bool { save.dailyLast != Daily.today() }

    @discardableResult
    func claimDaily() -> Daily.Reward? {
        guard dailyReady else { return nil }
        let r = Daily.rewards[save.dailyDay % 7]
        update { s in
            s.coins += r.coins
            for (k, n) in r.boosters { s.boosters[k, default: 0] += n }
            s.dailyDay = (s.dailyDay + 1) % 7
            s.dailyLast = Daily.today()
        }
        Cloud.shared.push()
        return r
    }

    // MARK: hall

    func stage(_ obj: String) -> Int { save.hall[obj] ?? 0 }
    var hallStagesTotal: Int { Hall.objects.reduce(0) { $0 + stage($1) } }

    /// The next object to restore (in the fixed order) and its cost, nil when the hall is done.
    var nextHallStep: (obj: String, stage: Int, cost: Int)? {
        for st in 0..<Hall.stages {
            for o in Hall.objects where stage(o) == st {
                return (o, st + 1, Hall.cost(o, stage: st))
            }
        }
        return nil
    }

    @discardableResult
    func restoreNext() -> String? {
        guard let n = nextHallStep, save.stars >= n.cost else { return nil }
        update { s in
            s.stars -= n.cost
            s.hall[n.obj] = n.stage
        }
        Cloud.shared.push()
        return n.obj
    }
}
