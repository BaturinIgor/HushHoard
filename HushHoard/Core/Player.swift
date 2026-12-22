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
    var bestStreak = 0
    var vibration = true
    // weekly event + level backgrounds won there ("" = chapter background)
    var eventWeek = ""
    var eventPoints = 0
    var eventClaimed = 0
    var eventTheme = ""
    var backgrounds: [String] = []
    var background = ""
    /// Album: owned cards (item kinds) and finished sets (chapter ids).
    var cards: [String: Int] = [:]
    var setsDone: [String] = []
    var notifyAsked = false
    /// «Later» on the reminder ask: ask again from this level.
    var notifyLater = 0
    var levelStars: [String: Int] = [:]
    var seenIntros: [String] = []
    /// Golden egg piggy bank: coins saved from wins, opened by a purchase.
    var piggy = 0
    var live = LiveSave()
    /// Failed attempts in a row at one level (pity rule): the level and the count.
    var failLevel = 0
    var failCount = 0
    /// A level left in danger (dragon past three quarters): closing the app there counts as a loss at the next launch.
    var pendingLevel = 0
    /// Dragon's hoard: ranks bought with coins (0…Hall.hoardMax). The pile in the hall grows with it.
    var hoardRank = 0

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
        bestStreak = v(.bestStreak, z.bestStreak); vibration = v(.vibration, z.vibration)
        eventWeek = v(.eventWeek, z.eventWeek); eventPoints = v(.eventPoints, z.eventPoints); eventClaimed = v(.eventClaimed, z.eventClaimed); eventTheme = v(.eventTheme, z.eventTheme)
        backgrounds = v(.backgrounds, z.backgrounds); background = v(.background, z.background)
        cards = v(.cards, z.cards); setsDone = v(.setsDone, z.setsDone); notifyAsked = v(.notifyAsked, z.notifyAsked); notifyLater = v(.notifyLater, z.notifyLater)
        levelStars = v(.levelStars, z.levelStars); seenIntros = v(.seenIntros, z.seenIntros)
        piggy = v(.piggy, z.piggy); live = v(.live, z.live)
        failLevel = v(.failLevel, z.failLevel); failCount = v(.failCount, z.failCount)
        pendingLevel = v(.pendingLevel, z.pendingLevel)
        hoardRank = v(.hoardRank, z.hoardRank)
    }
}

/// Golden egg piggy bank: every win from level 6 drops coins into the egg; a purchase cracks it.
enum Piggy {
    static let minLevel = 5
    static let perWin = 60
    static let open = 2000   // can be bought from here
    static let cap = 4000    // full: wins stop adding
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
    static func cost(_ obj: String, stage: Int) -> Int { [3, 5, 7][min(2, stage)] }
    /// Hoard pile under the dragon grows with the whole hall and with the hoard ranks bought for coins.
    /// The picture follows the hall as it always did (it must never shrink for a player who updates);
    /// hoard ranks only add to it, and each rank also makes the pile a little wider (`hoardScale`).
    static func hoardImage(totalStages: Int, rank: Int = 0) -> String { "hoard_\(min(4, 1 + totalStages / 6) + min(4, max(0, rank) / 6))" }   // 1…4 from the hall, +1 for every 6 ranks (hoard_5…8)
    static func hoardScale(rank: Int) -> CGFloat { 1 + 0.008 * CGFloat(min(hoardMax, max(0, rank))) }
    /// Dragon's hoard: something to save coins for once the hall is on its way. Sizes live in Remote Config.
    static let hoardMax = 24
    static var hoardFromLevel: Int { RC.int("hoard_min_level") }
    /// Price of rank `r` (1…hoardMax): 550, 700 … 4 000 by default, 54 600 for all.
    static func hoardCost(rank r: Int) -> Int { RC.int("hoard_base") + RC.int("hoard_step") * r }
    /// Every sixth rank the dragon thanks the keeper with one of each booster.
    static func hoardGift(rank r: Int) -> [String: Int] { r % 6 == 0 ? ["undo": 1, "shuffle": 1, "lullaby": 1] : [:] }
}

final class Player: ObservableObject {
    static let shared = Player()

    @Published private(set) var save: PlayerSave
    /// Live rewards paid out from ended cycles, shown on the next hall visit.
    @Published var settled: LiveReward?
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
        if Services.isTesting {
            if let d = try? JSONEncoder().encode(s) { defaults.set(d, forKey: key) }
            return
        }
        // Encoding the whole save took a frame or more in the middle of a move, so it is encoded once
        // on its own queue and written (disk and iCloud) back on the main thread. Only the newest wins.
        generation += 1
        let g = generation, snapshot = s
        Self.disk.async { [weak self] in
            guard let d = try? JSONEncoder().encode(snapshot) else { return }
            DispatchQueue.main.async { self?.store(d, level: snapshot.level, generation: g) }
        }
    }

    private static let disk = DispatchQueue(label: "hush.save", qos: .userInitiated)
    private var generation = 0
    private var written = 0

    private func store(_ d: Data, level: Int, generation g: Int) {
        guard g > written else { return }
        written = g
        defaults.set(d, forKey: key)
        if defaults == .standard { CloudSave.write(d, level: level) }
    }

    /// Writes the newest save right now (app leaving the foreground). Never waits for the queue.
    func flush() {
        guard !Services.isTesting, written < generation, let d = try? JSONEncoder().encode(save) else { return }
        store(d, level: save.level, generation: generation)
    }

    func replace(_ s: PlayerSave) { update { $0 = s } }

    // MARK: results

    static func winCoins(level: Int, stars: Int) -> Int {
        15 + min(25, level / 4) + 5 * stars + RC.int("win_coins_bonus")
    }

    /// Streak chests: after 3, 5 and 10 wins in a row.
    static func streakReward(_ streak: Int) -> (coins: Int, boosters: [String: Int])? {
        switch streak {
        case 3: return (60, [:])
        case 5: return (100, ["undo": 1])
        case 10: return (200, ["shuffle": 1, "lullaby": 1])
        default: return streak > 10 && streak % 5 == 0 ? (150, ["undo": 1]) : nil
        }
    }

    /// Records a win. Stars count only the improvement over the best earlier result of this level.
    @discardableResult
    func win(level: Int, coins: Int, stars: Int = 1) -> (stars: Int, streakReward: (coins: Int, boosters: [String: Int])?) {
        let best = save.levelStars["\(level)"] ?? 0
        let gained = max(0, stars - best)
        let streak = save.streak + 1
        let reward = Self.streakReward(streak)
        let isNew = level == save.level
        update { s in
            if level == s.level { s.level += 1 }
            s.stars += gained
            s.levelStars["\(level)"] = max(best, stars)
            s.coins += coins + (reward?.coins ?? 0)
            for (k, n) in reward?.boosters ?? [:] { s.boosters[k, default: 0] += n }
            s.streak = streak
            s.bestStreak = max(s.bestStreak, streak)
            if isNew, level > Piggy.minLevel { s.piggy = min(Piggy.cap, s.piggy + Piggy.perWin) }
            if level == s.failLevel { s.failLevel = 0; s.failCount = 0 }
            s.pendingLevel = 0
        }
        Cloud.shared.push()
        return (gained, reward)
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

    /// A loss halves the streak (a step back, not to zero) and counts towards the pity rule of that level.
    func lose(level: Int = 0) {
        update { s in
            s.streak /= 2
            s.pendingLevel = 0
            guard level > 0 else { return }
            if s.failLevel == level { s.failCount = min(99, s.failCount + 1) } else { s.failLevel = level; s.failCount = 1 }
        }
    }

    /// The dragon is nearly awake in `level`: remembered, so swiping the app away is not a free escape.
    func markDanger(level: Int) {
        if save.pendingLevel != level { update { $0.pendingLevel = level } }
    }
    /// At launch: a level abandoned in danger by closing the app is a loss (streak halves, pity counts it).
    /// The noise went back down (lullaby, undo): leaving now is not an escape any more.
    func clearDanger() {
        if save.pendingLevel != 0 { update { $0.pendingLevel = 0 } }
    }
    func settlePending() {
        let l = save.pendingLevel
        guard l > 0 else { return }
        lose(level: l)
        Track.log("level_abandon", ["level": l])
    }

    /// Extra noise room for the next attempt at `level`: nothing for the first tries, then a little more each time.
    func pity(level: Int) -> Int {
        guard save.failLevel == level else { return 0 }
        return Self.pity(fails: save.failCount, from: RC.int("pity_from"), step: RC.int("pity_step"), cap: RC.int("pity_max"))
    }
    static func pity(fails: Int, from: Int, step: Int, cap: Int) -> Int {
        min(max(0, cap), max(0, step) * max(0, fails + 1 - from))
    }

    static func continuePrice(_ n: Int) -> Int { RC.int("continue_\(min(2, n) + 1)") }

    /// Next hoard rank and its price; nil when the hoard is complete.
    var nextHoard: (rank: Int, cost: Int)? {
        save.hoardRank < Hall.hoardMax ? (save.hoardRank + 1, Hall.hoardCost(rank: save.hoardRank + 1)) : nil
    }
    /// Buys the next hoard rank for coins. Returns the new rank, or nil when it can't be bought.
    func growHoard() -> Int? {
        guard save.level >= Hall.hoardFromLevel, let n = nextHoard, save.coins >= n.cost else { return nil }
        update { s in
            s.coins -= n.cost
            s.hoardRank = n.rank
            for (k, v) in Hall.hoardGift(rank: n.rank) { s.boosters[k, default: 0] += v }
        }
        return n.rank
    }

    func spend(_ coins: Int) -> Bool {
        guard save.coins >= coins else { return false }
        update { $0.coins -= coins }
        return true
    }

    // MARK: album

    var unlockedChapters: Int { min(Chapters.all.count, Chapters.index(level: max(1, save.level - 1)) + 1 + (save.level > 160 ? 8 : 0)) }

    func owned(_ kind: String) -> Bool { (save.cards[kind] ?? 0) > 0 }
    func setCount(_ ch: Chapter) -> Int { ch.kinds.filter(owned).count }

    /// Open a treasure chest for stars or coins: 3 cards from unlocked chapters. The rules are exactly the ones
    /// the album shows before opening (odds popup): the first card is new while any is missing (from the oldest
    /// unfinished open chapter); each other card is from the newest chapter with `Album.newestShare` %, else from a
    /// random open chapter, every card of a chapter equally likely. Duplicates give coins. A finished set pays once.
    func openChest(coins pay: Bool = false, seed: UInt64 = UInt64(Date().timeIntervalSince1970 * 1000)) -> Album.Opening? {
        guard pay ? save.coins >= Album.chestCoins : save.stars >= Album.chestCost else { return nil }
        var rng = SplitMix(seed)
        let chs = Array(Chapters.all.prefix(max(1, unlockedChapters)))
        var cards: [String] = []
        if let ch = chs.first(where: { !$0.kinds.allSatisfy(owned) }), let k = ch.kinds.filter({ !owned($0) }).randomElement(using: &rng) {
            cards.append(k)
        }
        while cards.count < 3 {
            let ch = Int.random(in: 0..<100, using: &rng) < Album.newestShare ? chs.last! : chs.randomElement(using: &rng)!
            cards.append(ch.kinds.randomElement(using: &rng)!)
        }
        var dupeCoins = 0
        var newCards: [String] = []
        var finished: [String] = []
        update { s in
            if pay { s.coins -= Album.chestCoins } else { s.stars -= Album.chestCost }
            for k in cards {
                if (s.cards[k] ?? 0) > 0 { dupeCoins += Album.dupeCoins } else { newCards.append(k) }
                s.cards[k, default: 0] += 1
            }
            s.coins += dupeCoins
            for ch in Chapters.all where !s.setsDone.contains(ch.id) && ch.kinds.allSatisfy({ (s.cards[$0] ?? 0) > 0 }) {
                s.setsDone.append(ch.id)
                s.coins += Album.setCoins
                for b in ["undo", "shuffle", "lullaby"] { s.boosters[b, default: 0] += 1 }
                finished.append(ch.id)
            }
        }
        Cloud.shared.push()
        return Album.Opening(cards: cards, newCards: newCards, dupeCoins: dupeCoins, finishedSets: finished)
    }

    // MARK: daily

    /// "yyyy-MM-dd" compares as text: only a LATER day gives the next gift, a clock set back gives nothing.
    var dailyReady: Bool { Daily.today() > save.dailyLast }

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

/// Treasure album: one 16-card set per chapter, cards come from star chests.
enum Album {
    static let chestCost = 8
    /// The same chest for coins: a sink for late-game coin piles (Remote Config album_chest_coins).
    static var chestCoins: Int { max(100, RC.int("album_chest_coins")) }
    static let dupeCoins = 15
    /// Share (%) of the cards after the first that come from the newest open chapter. Shown to the player as is.
    static let newestShare = 60
    static let setCoins = 400
    struct Opening: Equatable { let cards: [String]; let newCards: [String]; let dupeCoins: Int; let finishedSets: [String] }
}
