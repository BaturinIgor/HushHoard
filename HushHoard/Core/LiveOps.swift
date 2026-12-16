//
//  LiveOps.swift
//  Three layers over the core sort, all fed by the same play:
//  - Expedition: a 14-day map. Every triple gives a moon pearl, pearls walk the dragon along 25 steps
//    with rewards and 4 story cards. "Golden path" (IAP) adds a second, retroactive reward line.
//    The main prize (explorer skin) is on the free line only and is never sold.
//  - Supplies: 3-day cycle, 3 small tasks + a chest for all three.
//  - Race: Fri–Sun, first to 20 triples against 4 rival dragons (seeded bots).
//

import Foundation

struct LiveSave: Codable, Equatable {
    var expId = -1, expPearls = 0, expStep = 0, expGold = -1, expGoldStep = 0, expStory = 0
    var supId = -1, supProg: [Int] = [0, 0, 0], supClaimed = 0, supChest = false
    var raceId = "", raceTriples = 0, raceDoneAt: Double = 0, raceClaimed = false
    var skins: [String] = []

    init() {}

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let z = LiveSave()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? def }
        expId = v(.expId, z.expId); expPearls = v(.expPearls, z.expPearls); expStep = v(.expStep, z.expStep)
        expGold = v(.expGold, z.expGold); expGoldStep = v(.expGoldStep, z.expGoldStep); expStory = v(.expStory, z.expStory)
        supId = v(.supId, z.supId); supProg = v(.supProg, z.supProg); supClaimed = v(.supClaimed, z.supClaimed); supChest = v(.supChest, z.supChest)
        raceId = v(.raceId, z.raceId); raceTriples = v(.raceTriples, z.raceTriples); raceDoneAt = v(.raceDoneAt, z.raceDoneAt)
        raceClaimed = v(.raceClaimed, z.raceClaimed); skins = v(.skins, z.skins)
        if supProg.count != 3 { supProg = [0, 0, 0] }
    }
}

struct LiveReward: Equatable {
    var coins = 0
    var boosters: [String: Int] = [:]
    var skin: String? = nil
}

enum LiveClock {
    static var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = .current; c.firstWeekday = 2; return c }
    /// Monday 2026-12-14, local midnight: day 0 of every cycle.
    static var epoch: Date { cal.date(from: DateComponents(year: 2026, month: 12, day: 14)) ?? Date(timeIntervalSince1970: 1_797_206_400) }
    static func day(_ d: Date) -> Int { max(0, cal.dateComponents([.day], from: epoch, to: cal.startOfDay(for: d)).day ?? 0) }
    static func start(ofDay n: Int) -> Date { cal.date(byAdding: .day, value: n, to: epoch) ?? epoch }
    /// "2d 5h" / "5h 12m" / "12m"
    static func left(until end: Date, now: Date = Date()) -> String {
        let s = max(0, Int(end.timeIntervalSince(now)))
        let d = s / 86_400, h = s % 86_400 / 3600, m = s % 3600 / 60
        if d > 0 { return L("time_dh", d, h) }
        if h > 0 { return L("time_hm", h, m) }
        return L("time_m", max(1, m))
    }
}

// MARK: Expedition

enum Expedition {
    static let minLevel = 10
    static let days = 14
    static let steps = 25
    static let storyAfter = [0, 8, 16, 24]   // story card when the step with this index is reached
    static let themes = ["ice", "pirate", "tomb"]
    static let skin = "explorer"

    static func id(_ d: Date = Date()) -> Int { LiveClock.day(d) / days }
    static func theme(_ d: Date = Date()) -> String { themes[id(d) % themes.count] }
    static func end(_ d: Date = Date()) -> Date { LiveClock.start(ofDay: (id(d) + 1) * days) }
    static func cost(_ step: Int) -> Int { 4 + step / 3 }
    /// Pearls needed in total to have claimed `n` steps.
    static func need(_ n: Int) -> Int { (0..<max(0, min(n, steps))).reduce(0) { $0 + cost($1) } }

    static func reward(_ step: Int) -> LiveReward {
        if step == steps - 1 { return LiveReward(coins: 1000, skin: skin) }
        if (step + 1) % 5 == 0 {
            let b = ["undo", "shuffle", "lullaby", "undo"][(step + 1) / 5 - 1]
            return LiveReward(coins: 40, boosters: [b: 1])
        }
        return LiveReward(coins: 20 + 2 * step)
    }

    static func goldReward(_ step: Int) -> LiveReward {
        if step == steps - 1 { return LiveReward(coins: 2000, boosters: ["undo": 3, "shuffle": 3, "lullaby": 3]) }
        if step % 3 == 2 { return LiveReward(coins: 60 + 4 * step, boosters: [["undo", "shuffle", "lullaby"][step / 3 % 3]: 1]) }
        return LiveReward(coins: 60 + 4 * step)
    }
}

// MARK: Supplies

enum Supplies {
    static let minLevel = 6
    static let days = 3
    enum Kind: String, CaseIterable { case triples, wins, stars3, clean }
    static func goal(_ k: Kind) -> Int {
        switch k { case .triples: return 40; case .wins: return 6; case .stars3: return 3; case .clean: return 3 }
    }
    static let taskCoins = 100
    static let chest = LiveReward(coins: 300, boosters: ["undo": 1, "shuffle": 1, "lullaby": 1])

    static func id(_ d: Date = Date()) -> Int { LiveClock.day(d) / days }
    static func end(_ d: Date = Date()) -> Date { LiveClock.start(ofDay: (id(d) + 1) * days) }
    /// Three of the four kinds, a different set each cycle.
    static func tasks(_ id: Int) -> [Kind] {
        var all = Kind.allCases
        all.remove(at: id % all.count)
        return all
    }
}

// MARK: Race

enum Race {
    static let minLevel = 12
    static let goal = 20
    static let rivals = ["Ember", "Moss", "Pip", "Saffron"]
    static let avatars = ["lg_egg_red", "piece_egg", "lg_egg_blue", "lg_egg_gold"]
    static let rewards: [LiveReward] = [
        LiveReward(coins: 500, boosters: ["lullaby": 2]), LiveReward(coins: 250, boosters: ["undo": 1]),
        LiveReward(coins: 120), LiveReward(coins: 50), LiveReward(coins: 50),
    ]

    /// Friday 00:00 of this weekend, when it is Fri, Sat or Sun; nil on weekdays.
    static func start(_ d: Date = Date()) -> Date? {
        let day = LiveClock.day(d), wd = day % 7          // 0 = Monday
        guard wd >= 4 else { return nil }
        return LiveClock.start(ofDay: day - wd + 4)
    }
    static func end(_ d: Date = Date()) -> Date? { start(d).map { $0.addingTimeInterval(72 * 3600) } }
    static func id(_ d: Date = Date()) -> String { start(d).map { "r\(LiveClock.day($0))" } ?? "" }
    /// Hours each rival needs for the whole goal, the same for everyone in a weekend.
    static func finishHours(_ id: String) -> [Double] {
        var rng = SplitMix(UInt64(stableHash(id)) + 1)
        return rivals.indices.map { _ in Double(Int.random(in: 20...60, using: &rng)) }
    }
    static func rivalProgress(_ id: String, start: Date, now: Date = Date()) -> [Int] {
        let h = max(0, now.timeIntervalSince(start) / 3600)
        return finishHours(id).map { min(goal, Int(Double(goal) * h / $0)) }
    }
    static func stableHash(_ s: String) -> Int { s.unicodeScalars.reduce(5381) { ($0 &* 33 &+ Int($1.value)) & 0x7fff_ffff } }
}

// MARK: Player

extension Player {
    var expOn: Bool { save.level >= Expedition.minLevel }
    var supOn: Bool { save.level >= Supplies.minLevel }
    var raceOn: Bool { save.level >= Race.minLevel && Race.start() != nil }

    /// The live save brought up to the current cycles (old cycles drop away).
    func live(_ now: Date = Date()) -> LiveSave {
        var l = save.live
        let e = Expedition.id(now)
        if l.expId != e { l.expId = e; l.expPearls = 0; l.expStep = 0; l.expGoldStep = 0; l.expStory = 0 }
        let s = Supplies.id(now)
        if l.supId != s { l.supId = s; l.supProg = [0, 0, 0]; l.supClaimed = 0; l.supChest = false }
        let r = Race.id(now)
        if l.raceId != r { l.raceId = r; l.raceTriples = 0; l.raceDoneAt = 0; l.raceClaimed = false }
        return l
    }

    private func updateLive(_ f: (inout LiveSave) -> Void) {
        var l = live()
        f(&l)
        update { $0.live = l }
    }

    var goldPath: Bool { live().expGold == Expedition.id() }

    // Hooks from the level screen

    func onTriple() {
        let exp = expOn, sup = supOn, race = raceOn, now = Date()
        guard exp || sup || race else { return }
        updateLive { l in
            if exp { l.expPearls += 1 }
            if sup, let i = Supplies.tasks(l.supId).firstIndex(of: .triples) { l.supProg[i] += 1 }
            if race, l.raceTriples < Race.goal {
                l.raceTriples += 1
                if l.raceTriples == Race.goal { l.raceDoneAt = now.timeIntervalSince1970 }
            }
        }
    }

    func onWin(stars: Int, boosters: Int) {
        guard supOn else { return }
        updateLive { l in
            for (i, k) in Supplies.tasks(l.supId).enumerated() {
                switch k {
                case .wins: l.supProg[i] += 1
                case .stars3: if stars >= 3 { l.supProg[i] += 1 }
                case .clean: if boosters == 0 { l.supProg[i] += 1 }
                case .triples: break
                }
            }
        }
    }

    // Expedition

    var expReady: Bool {
        let l = live()
        return expOn && l.expStep < Expedition.steps && l.expPearls >= Expedition.need(l.expStep + 1)
    }
    var expGoldReady: Bool { goldPath && live().expGoldStep < live().expStep }

    /// Takes the next step; returns its reward (with the golden reward folded in when the path is bought).
    func expClaim() -> (step: Int, reward: LiveReward)? {
        guard expReady else { return nil }
        let l = live(), step = l.expStep
        var r = Expedition.reward(step)
        let gold = goldPath
        if gold { let g = Expedition.goldReward(step); r.coins += g.coins; for (k, v) in g.boosters { r.boosters[k, default: 0] += v } }
        updateLive { l in l.expStep += 1; if gold { l.expGoldStep = l.expStep } }
        give(r)
        Track.log("exp_step", ["step": step + 1, "theme": Expedition.theme(), "gold": gold ? 1 : 0, "pearls": l.expPearls])
        return (step, r)
    }

    /// After buying the golden path: everything it adds for steps already taken.
    func expGoldCatchUp() -> LiveReward? {
        guard expGoldReady else { return nil }
        let l = live()
        var r = LiveReward()
        for s in l.expGoldStep..<l.expStep {
            let g = Expedition.goldReward(s)
            r.coins += g.coins
            for (k, v) in g.boosters { r.boosters[k, default: 0] += v }
        }
        updateLive { $0.expGoldStep = $0.expStep }
        give(r)
        Track.log("exp_gold_catchup", ["steps": l.expStep - l.expGoldStep, "coins": r.coins])
        return r
    }

    /// The story card (0…3) that the player has reached but not seen yet.
    var expStoryDue: Int? {
        let l = live()
        guard expOn, l.expStory < Expedition.storyAfter.count, l.expStep >= Expedition.storyAfter[l.expStory] else { return nil }
        return l.expStory
    }
    func expStorySeen() { updateLive { $0.expStory += 1 } }

    // Supplies

    func supDone(_ i: Int) -> Bool {
        let l = live()
        return l.supProg[i] >= Supplies.goal(Supplies.tasks(l.supId)[i])
    }
    func supClaimed(_ i: Int) -> Bool { live().supClaimed & (1 << i) != 0 }
    var supReady: Bool {
        supOn && ((0..<3).contains { supDone($0) && !supClaimed($0) } || (live().supClaimed == 7 && !live().supChest))
    }
    func supClaim(_ i: Int) -> LiveReward? {
        guard supOn, supDone(i), !supClaimed(i) else { return nil }
        updateLive { $0.supClaimed |= 1 << i }
        let r = LiveReward(coins: Supplies.taskCoins)
        give(r)
        Track.log("sup_task", ["task": Supplies.tasks(live().supId)[i].rawValue])
        return r
    }
    func supChestClaim() -> LiveReward? {
        let l = live()
        guard supOn, l.supClaimed == 7, !l.supChest else { return nil }
        updateLive { $0.supChest = true }
        give(Supplies.chest)
        Track.log("sup_chest", ["cycle": l.supId])
        return Supplies.chest
    }

    // Race

    /// 1-based place: rivals that already finished before the player (or are ahead now) go first.
    func racePlace(_ now: Date = Date()) -> Int {
        let l = live(now)
        guard let st = Race.start(now) else { return 5 }
        let hours = Race.finishHours(l.raceId)
        if l.raceTriples >= Race.goal {
            let mine = (l.raceDoneAt - st.timeIntervalSince1970) / 3600
            return 1 + hours.filter { $0 < mine }.count
        }
        return 1 + Race.rivalProgress(l.raceId, start: st, now: now).filter { $0 >= l.raceTriples && $0 > 0 }.count
    }
    var raceReady: Bool { raceOn && live().raceTriples >= Race.goal && !live().raceClaimed }
    func raceClaim() -> (place: Int, reward: LiveReward)? {
        guard raceReady else { return nil }
        let p = racePlace(), r = Race.rewards[min(p, 5) - 1]
        updateLive { $0.raceClaimed = true }
        give(r)
        Track.log("race_claim", ["place": p, "race": live().raceId])
        return (p, r)
    }

    private func give(_ r: LiveReward) {
        update { s in
            s.coins += r.coins
            for (k, v) in r.boosters { s.boosters[k, default: 0] += v }
            if let k = r.skin {
                if s.live.skins.contains(k) { s.coins += 500 } else { s.live.skins.append(k) }
            }
        }
        if r.coins > 0 { Track.earn("coins", r.coins, from: "liveops") }
    }
}
