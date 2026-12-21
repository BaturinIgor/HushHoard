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
    var raceId = "", raceTriples = 0, raceDoneAt: Double = 0, raceClaimed = false, raceJoin: Double = 0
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
        raceClaimed = v(.raceClaimed, z.raceClaimed); skins = v(.skins, z.skins); raceJoin = v(.raceJoin, z.raceJoin)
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
    static var minLevel: Int { RC.int("exp_min_level") }
    static let days = 14
    static let steps = 25
    static let storyAfter = [0, 8, 16, 24]   // story card when the step with this index is reached
    static let themes = ["ice", "pirate", "tomb"]
    static let skin = "explorer"

    static func id(_ d: Date = Date()) -> Int { LiveClock.day(d) / days }
    static func theme(_ d: Date = Date()) -> String { themes[id(d) % themes.count] }
    static func end(_ d: Date = Date()) -> Date { LiveClock.start(ofDay: (id(d) + 1) * days) }
    static func cost(_ step: Int) -> Int { max(2, RC.int("exp_cost_base")) + step / 2 }
    /// Pearls needed in total to have claimed `n` steps.
    static func need(_ n: Int) -> Int { (0..<max(0, min(n, steps))).reduce(0) { $0 + cost($1) } }

    static func reward(_ step: Int) -> LiveReward {
        if step == steps - 1 { return LiveReward(coins: 1000, skin: skin) }
        if (step + 1) % 5 == 0 {
            let b = ["undo", "shuffle", "lullaby", "undo"][(step + 1) / 5 - 1]
            return LiveReward(coins: 40, boosters: [b: 1])
        }
        return LiveReward(coins: 15 + step)
    }

    /// Everything the golden path adds over a whole expedition (shown before buying).
    static var goldTotal: LiveReward {
        var r = LiveReward()
        for s in 0..<steps { let g = goldReward(s); r.coins += g.coins; for (k, v) in g.boosters { r.boosters[k, default: 0] += v } }
        return r
    }
    /// The golden path is not sold in the last two days (too little left to earn).
    static func goldOnSale(_ d: Date = Date()) -> Bool { end(d).timeIntervalSince(d) > 48 * 3600 }

    static func goldReward(_ step: Int) -> LiveReward {
        if step == steps - 1 { return LiveReward(coins: 2000, boosters: ["undo": 3, "shuffle": 3, "lullaby": 3]) }
        if step % 3 == 2 { return LiveReward(coins: 40 + 3 * step, boosters: [["undo", "shuffle", "lullaby"][step / 3 % 3]: 1]) }
        return LiveReward(coins: 40 + 3 * step)
    }
}

// MARK: Supplies

enum Supplies {
    static var minLevel: Int { RC.int("sup_min_level") }
    static let days = 3
    enum Kind: String, CaseIterable { case triples, wins, stars3, clean }
    static func goal(_ k: Kind) -> Int {
        max(1, RC.int("sup_goal_" + k.rawValue))
    }
    static var taskCoins: Int { RC.int("sup_task_coins") }
    static var chest: LiveReward { LiveReward(coins: RC.int("sup_chest_coins"), boosters: ["undo": 1, "shuffle": 1, "lullaby": 1]) }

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
    static var minLevel: Int { RC.int("race_min_level") }
    static var goal: Int { max(10, RC.int("race_goal")) }
    static let rivals = ["Ember", "Moss", "Pip", "Saffron"]
    static let avatars = ["race_0", "race_1", "race_2", "race_3"]
    static let rewards: [LiveReward] = [
        LiveReward(coins: 300, boosters: ["lullaby": 1]), LiveReward(coins: 150, boosters: ["undo": 1]),
        LiveReward(coins: 80), LiveReward(coins: 40), LiveReward(coins: 40),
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
        let lo = max(4, RC.int("race_bot_min_h")), hi = max(lo + 1, RC.int("race_bot_max_h"))
        // One rival is quick (0.8–2.5 h from the start), so first place takes a real sprint, not just showing up.
        let fLo = max(10, RC.int("race_fast_min_m")), fHi = max(fLo + 1, RC.int("race_fast_max_m"))
        let fast = Double(Int.random(in: fLo...fHi, using: &rng)) / 60
        return rivals.indices.map { i in i == 0 ? fast : Double(Int.random(in: lo...hi, using: &rng)) }
    }
    static func rivalProgress(_ id: String, start: Date, now: Date = Date()) -> [Int] {
        let h = max(0, now.timeIntervalSince(start) / 3600)
        return finishHours(id).map { min(goal, Int(Double(goal) * h / $0)) }
    }
    /// Day number of a race id ("r123" → 123), -1 for none.
    static func day(_ id: String) -> Int { Int(id.dropFirst()) ?? -1 }
    static func stableHash(_ s: String) -> Int { s.unicodeScalars.reduce(5381) { ($0 &* 33 &+ Int($1.value)) & 0x7fff_ffff } }
}

// MARK: Player

extension Player {
    var expOn: Bool { RC.int("exp_on") == 1 && save.level >= Expedition.minLevel }
    var supOn: Bool { RC.int("sup_on") == 1 && save.level >= Supplies.minLevel }
    var raceOn: Bool { RC.int("race_on") == 1 && save.level >= Race.minLevel && Race.start() != nil }

    /// The live save brought up to the current cycles (old cycles drop away).
    func live(_ now: Date = Date()) -> LiveSave {
        var l = save.live
        let e = Expedition.id(now)
        if e > l.expId { l.expId = e; l.expPearls = 0; l.expStep = 0; l.expGoldStep = 0; l.expStory = 0 }
        let s = Supplies.id(now)
        if s > l.supId { l.supId = s; l.supProg = [0, 0, 0]; l.supClaimed = 0; l.supChest = false }
        // Weekdays get a "no race" marker with the day, so time only moves forward:
        // setting the clock back never reopens or wipes a race.
        let r = Race.id(now).isEmpty ? "n\(LiveClock.day(now))" : Race.id(now)
        if l.raceId != r, Race.day(r) > Race.day(l.raceId) {
            l.raceId = r; l.raceTriples = 0; l.raceDoneAt = 0; l.raceClaimed = false; l.raceJoin = 0
        }
        return l
    }

    private func updateLive(_ f: (inout LiveSave) -> Void) {
        _ = settleLive()          // pay out an ended cycle before it is dropped
        var l = live()
        f(&l)
        update { $0.live = l }
    }

    var goldPath: Bool { live().expGold == Expedition.id() }

    // Hooks from the level screen

    /// Triples sorted in a level, credited once when the level ends (one save, not one per triple).
    func onTriples(_ n: Int) {
        let exp = expOn, sup = supOn, race = raceOn, now = Date()
        guard n > 0, exp || sup || race else { return }
        updateLive { l in
            if exp { l.expPearls += n }
            if sup, let i = Supplies.tasks(l.supId).firstIndex(of: .triples) { l.supProg[i] += n }
            if race, l.raceJoin == 0 { l.raceJoin = now.timeIntervalSince1970 }
            if race, l.raceTriples < Race.goal {
                l.raceTriples = min(Race.goal, l.raceTriples + n)
                if l.raceTriples == Race.goal { l.raceDoneAt = now.timeIntervalSince1970 }
            }
        }
    }

    /// Rewards that were earned in a cycle that has ended but never claimed: granted now, never lost.
    /// Call before `live()` drops the old cycle (on arriving in the hall). Returns what was granted.
    func settleLive(_ now: Date = Date()) -> LiveReward? {
        let old = save.live
        var r = LiveReward()
        var sDone = false, eDone = false, rDone = false
        func add(_ x: LiveReward) { r.coins += x.coins; for (k, v) in x.boosters { r.boosters[k, default: 0] += v }; if x.skin != nil { r.skin = x.skin } }
        // Supplies: finished tasks and a ready chest.
        if old.supId >= 0, Supplies.id(now) > old.supId {
            let tasks = Supplies.tasks(old.supId)
            var claimed = old.supClaimed
            for i in 0..<3 where claimed & (1 << i) == 0 && old.supProg[i] >= Supplies.goal(tasks[i]) {
                add(LiveReward(coins: Supplies.taskCoins)); claimed |= 1 << i
            }
            if claimed == 7 && !old.supChest { add(Supplies.chest) }
            sDone = true
        }
        // Expedition: steps the pearls already paid for.
        if old.expId >= 0, Expedition.id(now) > old.expId {
            var step = old.expStep
            while step < Expedition.steps && old.expPearls >= Expedition.need(step + 1) {
                add(Expedition.reward(step))
                if old.expGold == old.expId { add(Expedition.goldReward(step)) }
                step += 1
            }
            eDone = true
        }
        // Race: finished but not claimed.
        if !old.raceId.isEmpty, old.raceId != Race.id(now), old.raceTriples >= Race.goal, !old.raceClaimed,
           let day = Int(old.raceId.dropFirst()) {
            let st = old.raceJoin > 0 ? old.raceJoin : LiveClock.start(ofDay: day).timeIntervalSince1970
            let mine = max(0.05, (old.raceDoneAt - st) / 3600)
            let place = 1 + Race.finishHours(old.raceId).filter { $0 < mine }.count
            add(Race.rewards[min(place, 5) - 1])
            rDone = true
        }
        // Weekly event: steps of a past week that were reached but not claimed (bg goes straight to the hall).
        if let ev = settleEvent(now) { add(ev) }
        guard r.coins > 0 || !r.boosters.isEmpty || r.skin != nil else { return nil }
        // Cycle-end analytics: logged once, together with the payout (the cycles are marked paid below).
        if sDone { Track.log("sup_end", ["cycle": old.supId, "claimed": old.supClaimed, "chest": old.supChest ? 1 : 0]) }
        if eDone { Track.log("exp_end", ["cycle": old.expId, "step": old.expStep, "pearls": old.expPearls, "gold": old.expGold == old.expId ? 1 : 0]) }
        if rDone { Track.log("race_end", ["race": old.raceId, "triples": old.raceTriples]) }
        // Mark the old cycles as paid out, so a second call grants nothing.
        update { s in
            if sDone { s.live.supClaimed = 7; s.live.supChest = true }
            if rDone { s.live.raceClaimed = true }
            if eDone { s.live.expPearls = 0; s.live.expStep = Expedition.steps }
        }
        give(r)
        var all = settled ?? LiveReward()
        all.coins += r.coins; for (k, v) in r.boosters { all.boosters[k, default: 0] += v }; if r.skin != nil { all.skin = r.skin }
        settled = all
        Track.log("live_settle", ["coins": r.coins, "boosters": r.boosters.values.reduce(0, +)])
        return r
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
        guard Race.start(now) != nil else { return 5 }
        // Rivals start when the player does: joining on Saturday is as fair as on Friday.
        let st = Date(timeIntervalSince1970: l.raceJoin > 0 ? l.raceJoin : now.timeIntervalSince1970)
        let hours = Race.finishHours(l.raceId)
        if l.raceTriples >= Race.goal {
            // A clock set back must not turn into "finished before the start": at least 3 minutes of racing.
            let mine = max(0.05, (l.raceDoneAt - st.timeIntervalSince1970) / 3600)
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

    func give(_ r: LiveReward) {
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
