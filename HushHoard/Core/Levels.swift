//
//  Levels.swift
//  Endless generated levels. Every level is checked by a careful bot before the player sees it:
//  the noise limit is set from the bot's loudest moment plus a margin, so every level can be won.
//

import Foundation

struct Chapter {
    let id: String          // background art: bg_<id>
    let prefix: String      // item art prefix
    let kinds: [String]
    let shelf: String
}

enum Chapters {
    static let levelsPerChapter = 20

    private static func set(_ p: String) -> [String] { (0..<16).map { String(format: "%@_%02d", p, $0) } }
    static let treasure = ["bracelet", "cat_statue", "chest_small", "crown", "goblet", "helmet", "jeweled_egg", "key_gold",
                           "music_box", "necklace", "pocket_watch", "ring", "scepter", "shield", "sword", "tiara"].map { "tr_" + $0 }
    static let legendary = ["amulet", "ancient_coin", "crystal_skull", "cursed_crown", "egg_blue", "egg_gold", "egg_red", "golden_harp",
                            "holy_grail", "kings_seal", "magic_lamp", "moon_pearl", "phoenix_feather", "rune_stone", "star_crystal", "wizard_ring"].map { "lg_" + $0 }

    static let all: [Chapter] = [
        Chapter(id: "cave", prefix: "tr", kinds: treasure, shelf: "shelf_wood"),
        Chapter(id: "pirate", prefix: "pi", kinds: set("pi"), shelf: "shelf_wood"),
        Chapter(id: "tomb", prefix: "eg", kinds: set("eg"), shelf: "shelf_stone"),
        Chapter(id: "ice", prefix: "ic", kinds: set("ic"), shelf: "shelf_stone"),
        Chapter(id: "sky", prefix: "sk", kinds: set("sk"), shelf: "shelf_gold"),
        Chapter(id: "ship", prefix: "sh", kinds: set("sh"), shelf: "shelf_wood"),
        Chapter(id: "haunted", prefix: "ha", kinds: set("ha"), shelf: "shelf_iron"),
        Chapter(id: "forge", prefix: "lg", kinds: legendary, shelf: "shelf_iron"),
    ]

    static func of(level n: Int) -> Chapter { all[((max(1, n) - 1) / levelsPerChapter) % all.count] }
    static func index(level n: Int) -> Int { ((max(1, n) - 1) / levelsPerChapter) % all.count }
}

struct LevelDef: Equatable {
    let number: Int
    let rows: Int
    let cols: Int
    let shelves: [Shelf]
    let noise: Int
    let chapter: Int
    var isBoss: Bool { number % Chapters.levelsPerChapter == 0 }
    /// Bosses from level 40 flick their tail every few moves (top row slides).
    var tail: Bool { isBoss && number >= 40 }
    /// "Light sleep" levels: busier boards with a tight limit (same list as LIGHT in tools/levelbot.py).
    static let lightSleepLevels: Set<Int> = [8, 13, 18, 23, 28, 33, 38]
    var lightSleep: Bool { Self.lightSleepLevels.contains(number) }
    var background: String { "bg_" + Chapters.all[chapter].id }
    /// Wooden chapters without back layers use the shallow cell, so items fill it instead of a third of it.
    var shelfArt: String {
        if isBoss { return "shelf_gold" }
        let art = Chapters.all[chapter].shelf
        let flat = shelves.allSatisfy { sh in sh.backs.allSatisfy { row in row.allSatisfy { $0 == nil } } }
        return art == "shelf_wood" && flat ? "shelf_low" : art
    }
}

enum LevelGen {
    static func isTriple(_ row: [Item?]) -> Bool { Rules.isTriple(row) }

    private static var cache: [Int: LevelDef] = [:]

    static func level(_ n: Int) -> LevelDef {
        if let d = cache[n] { return d }
        let d = fromFile(n) ?? make(n)
        cache[n] = d
        return d
    }

    // MARK: pre-generated levels (tools/gen_levels.py → Resources/levels.json)

    private struct FileShelf: Decodable { let f: [Int]; let b: [[Int]]; let i: Int; let ch: [Int]?; let l: Int?; let h: Int?
        let w: Int?; let g: Int?; let bm: Int? }
    private struct FileLevel: Decodable { let n: Int; let r: Int; let c: Int; let noise: Int; let s: [FileShelf] }

    private static let file: [FileLevel] = {
        guard let url = Bundle(for: LevelToken.self).url(forResource: "levels", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([FileLevel].self, from: data) else { return [] }
        return list
    }()

    static var fileCount: Int { file.count }

    /// Level n from the file; past the end the file repeats (with the chapter art of level n).
    static func fromFile(_ n: Int) -> LevelDef? {
        guard !file.isEmpty, n >= 1 else { return nil }
        // Past the end, repeat the file from level 41 on (never the tutorial levels again).
        let skip = min(40, file.count - 1)
        let src = n <= file.count ? file[n - 1] : file[skip + (n - 1 - file.count) % (file.count - skip)]
        let chapter = Chapters.index(level: n)
        let kinds = Chapters.all[chapter].kinds
        var id = 0
        func row(_ r: [Int]) -> [Item?] {
            r.map { k in
                if k == -2 { id += 1; return Item(id: id, kind: Rules.key) }
                if k == -3 { id += 1; return Item(id: id, kind: Rules.rainbow) }
                guard k >= 0, k < kinds.count else { return nil }
                id += 1
                return Item(id: id, kind: kinds[k])
            }
        }
        let shelves = src.s.map { fs -> Shelf in
            var s = Shelf()
            s.front = row(fs.f)
            s.backs = fs.b.map(row)
            s.ice = fs.i
            s.chains = fs.ch ?? [0, 0, 0]
            s.locked = (fs.l ?? 0) > 0
            s.hidden = (fs.h ?? 0) > 0
            s.web = (fs.w ?? 0) > 0
            s.cage = (fs.g ?? 0) > 0
            s.fuse = fs.bm ?? 0
            return s
        }
        return LevelDef(number: n, rows: src.r, cols: src.c, shelves: shelves, noise: src.noise, chapter: chapter)
    }

    /// Shape of a level: (rows, cols, kinds, empty front slots, frozen shelves, noise margin).
    static func shape(_ n: Int) -> (r: Int, c: Int, kinds: Int, empty: Int, ice: Int, margin: Int) {
        let inChapter = (n - 1) % Chapters.levelsPerChapter + 1
        let boss = inChapter == Chapters.levelsPerChapter
        switch n {
        case 1: return (2, 3, 4, 6, 0, 6)
        case 2: return (2, 3, 6, 5, 0, 6)
        case 3: return (3, 3, 7, 5, 0, 5)
        case 4...6: return (3, 3, 8 + (n - 4), 4, 0, 5)
        default:
            let k = min(16, 9 + n / 6 + (boss ? 2 : 0))
            let ice = n < 8 ? 0 : (inChapter % 3 == 0 ? 1 : 0) + (n > 40 && inChapter % 4 == 0 ? 1 : 0)
            let margin = boss ? 2 : (n < 20 ? 4 : 3)
            return (4, 3, k, max(3, 5 - n / 25), ice, margin)
        }
    }

    static func make(_ n: Int) -> LevelDef {
        let sh = shape(n)
        let chapter = Chapters.index(level: n)
        let kinds = Chapters.all[chapter].kinds
        var best: (LevelDef, Int)?
        for attempt in 0..<12 {
            var rng = SplitMix(UInt64(n) * 7919 + UInt64(attempt) * 104_729)
            guard let shelves = build(sh, kinds: kinds, rng: &rng) else { continue }
            let probe = LevelDef(number: n, rows: sh.r, cols: sh.c, shelves: shelves, noise: 999, chapter: chapter)
            guard let peak = botPeak(probe, seed: UInt64(attempt)) else { continue }
            let def = LevelDef(number: n, rows: sh.r, cols: sh.c, shelves: shelves, noise: max(8, peak + sh.margin), chapter: chapter)
            // prefer a level whose bot run is tense but not silly
            if best == nil || abs(peak - 10) < abs(best!.1 - 10) { best = (def, peak) }
            if n <= 10 || (peak >= 5 && peak <= 14) { break }
        }
        if let b = best { return b.0 }
        // never expected: an easy fallback level
        var rng = SplitMix(UInt64(n))
        let shelves = build((2, 3, 4, 6, 0, 6), kinds: kinds, rng: &rng) ?? []
        return LevelDef(number: n, rows: 2, cols: 3, shelves: shelves, noise: 20, chapter: chapter)
    }

    private static func build(_ sh: (r: Int, c: Int, kinds: Int, empty: Int, ice: Int, margin: Int), kinds: [String], rng: inout SplitMix) -> [Shelf]? {
        let cells = sh.r * sh.c
        var pool = Array(kinds.shuffled(using: &rng).prefix(sh.kinds))
        // later levels: a few kinds come twice (6 pieces)
        if sh.kinds >= 10 { pool += pool.prefix(sh.kinds / 4) }
        var id = 0
        var bag: [Item] = []
        for k in pool { for _ in 0..<3 { bag.append(Item(id: id, kind: k)); id += 1 } }
        bag.shuffle(using: &rng)

        let frontCap = cells * 3 - sh.empty
        var shelves = Array(repeating: Shelf(), count: cells)
        // front slots to fill, spread so every shelf keeps at most one hole early on
        var slots: [(Int, Int)] = []
        for i in 0..<cells { for k in 0..<3 { slots.append((i, k)) } }
        slots.shuffle(using: &rng)
        let frontCount = min(frontCap, bag.count)
        for (i, k) in slots.prefix(frontCount) { shelves[i].front[k] = bag.removeLast() }
        // the rest goes into back layers of 2–3 pieces, round robin
        var i = Int.random(in: 0..<cells, using: &rng)
        while !bag.isEmpty {
            let take = min(bag.count, bag.count == 4 ? 2 : Int.random(in: 2...3, using: &rng))
            var layer: [Item?] = [nil, nil, nil]
            var pos = [0, 1, 2].shuffled(using: &rng)
            for _ in 0..<take { layer[pos.removeLast()] = bag.removeLast() }
            shelves[i].backs.append(layer)
            i = (i + 1 + Int.random(in: 0..<2, using: &rng)) % cells
        }
        // no ready triples anywhere
        for s in shelves where isTriple(s.front) || s.backs.contains(where: isTriple) { return nil }
        // a shelf with an empty front and layers behind steps forward at once
        for j in shelves.indices where shelves[j].isFrontEmpty && !shelves[j].backs.isEmpty {
            shelves[j].front = shelves[j].backs.removeFirst()
        }
        // ice on shelves that hold no back layers (so nothing is locked forever behind it)
        if sh.ice > 0 {
            let candidates = shelves.indices.filter { !shelves[$0].isFrontEmpty }.shuffled(using: &rng)
            for j in candidates.prefix(sh.ice) { shelves[j].ice = 2 + Int.random(in: 0...1, using: &rng) }
        }
        return shelves
    }

    /// Plays the level with a careful bot (4 tries). Returns the quietest loudest-noise of a won run, nil if never won.
    static func botPeak(_ def: LevelDef, seed: UInt64 = 1) -> Int? {
        var rng = SplitMix(seed &+ UInt64(def.number))
        var best: Int?
        for _ in 0..<4 {
            var sim = Sim(def.shelves, cols: def.cols, tail: def.tail)
            if let p = sim.play(&rng), best == nil || p < best! { best = p }
        }
        return best
    }
}

extension LevelGen {
    /// A winning move list for the level (tests, screenshots), or nil.
    static func solution(_ def: LevelDef) -> [(Int, Int, Int)]? {
        for seed in 0..<12 {
            var rng = SplitMix(UInt64(seed) &+ UInt64(def.number))
            var sim = Sim(def.shelves, cols: def.cols, tail: def.tail)
            if sim.play(&rng) != nil { return sim.path }
        }
        return nil
    }
}

private final class LevelToken {}

/// Light copy of the rules for the level bot (no UI, no history).
struct Sim {
    var shelves: [Shelf]
    var cols: Int
    var tail = false
    var moveCount = 0
    var noise = 0
    var path: [(Int, Int, Int)] = []
    var won: Bool { shelves.allSatisfy { $0.itemCount == 0 } || Rules.onlyRainbows(shelves) }

    init(_ s: [Shelf], cols: Int = 3, tail: Bool = false, moves: Int = 0) { shelves = s; self.cols = cols; self.tail = tail; moveCount = moves }

    func canDrop(_ i: Int) -> Bool { !shelves[i].blocked && shelves[i].freeSlot != nil }

    mutating func apply(_ m: (Int, Int, Int)) {
        let (a, k, t) = m
        path.append(m)
        let slot = shelves[t].freeSlot!
        shelves[t].front[slot] = shelves[a].front[k]
        shelves[a].front[k] = nil
        step(a)
        moveCount += 1
        var r = MoveResult()
        if Rules.isTriple(shelves[t].front) {
            let kind = Rules.tripleKind(shelves[t].front)
            let wild = shelves[t].front.contains { $0?.kind == Rules.rainbow }
            shelves[t].front = [nil, nil, nil]
            shelves[t].chains = [0, 0, 0]
            noise = max(0, noise - 2)
            Rules.afterTriple(&shelves, at: t, cols: cols, kind: kind, into: &r)
            if wild { _ = Rules.magnet(&shelves, kind: kind); for i in shelves.indices { step(i) } }
            step(t)
        } else {
            noise += 1
        }
        noise += Rules.tick(&shelves, into: &r)
        if tail && moveCount % Rules.tailEvery == 0 { Rules.sweep(&shelves, cols: cols) }
    }

    private mutating func step(_ i: Int) {
        while shelves[i].isFrontEmpty, !shelves[i].backs.isEmpty { shelves[i].front = shelves[i].backs.removeFirst(); shelves[i].chains = [0, 0, 0] }
    }

    func moves() -> [(Int, Int, Int)] {
        var out: [(Int, Int, Int)] = []
        let targets = shelves.indices.filter(canDrop)
        for a in shelves.indices where !shelves[a].pickBlocked {
            for k in 0..<3 where shelves[a].front[k] != nil && shelves[a].chains[k] == 0 {
                let kind = shelves[a].front[k]!.kind
                for t in targets where t != a && Rules.cageAccepts(shelves[t], kind: kind) { out.append((a, k, t)) }
            }
        }
        return out
    }

    /// How good a move looks to a careful player.
    func score(_ m: (Int, Int, Int)) -> Double {
        let (a, k, t) = m
        guard let kind = shelves[a].front[k]?.kind else { return -999 }
        let src = shelves[a].front.compactMap { $0?.kind }, dst = shelves[t].front.compactMap { $0?.kind }
        var sc = 0.0
        let wild = kind == Rules.rainbow || dst.contains(Rules.rainbow)
        if dst.count == 2 && (Set((dst + [kind]).filter { $0 != Rules.rainbow }).count <= 1) { sc += 100 }
        else if wild && dst.count == 1 { sc += 20 }
        else if dst.count == 1 && dst[0] == kind { sc += 25 }
        else if dst.isEmpty { sc += 4 }
        else { sc -= 12 }
        if src.count == 1 && !shelves[a].backs.isEmpty { sc += 18 }
        if src.filter({ $0 == kind }).count == 2 { sc -= 30 }
        if src.count == 3 && src.filter({ $0 == kind }).count == 1 && Set(src).count == 2 { sc += 20 }
        return sc
    }

    private var key: [Int] {
        var h: [Int] = []
        for s in shelves { h += s.front.map { $0.map { $0.kind.hashValue } ?? 0 }; h.append(s.backs.count); h.append(s.ice); h += s.chains; h.append(s.locked ? 1 : 0); h.append(s.web ? 1 : 0); h.append(s.cage ? 1 : 0); h.append(s.fuse) }
        return h
    }

    /// One run; returns the loudest noise if won.
    mutating func play(_ rng: inout SplitMix, limit: Int = 300) -> Int? {
        var peak = 0
        var seen = Set<[Int]>()
        for _ in 0..<limit {
            if won { return peak }
            let ms = moves()
            if ms.isEmpty { return nil }
            let ranked = ms.map { ($0, score($0) + Double(rng.next() % 3000) / 1000) }.sorted { $0.1 > $1.1 }
            var done = false
            for (m, _) in ranked.prefix(6) {
                var next = self
                next.apply(m)
                let k = next.key
                if !seen.contains(k) { seen.insert(k); self = next; done = true; break }
            }
            if !done { apply(ranked[0].0) }
            peak = max(peak, noise)
        }
        return won ? peak : nil
    }
}
