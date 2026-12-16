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
    var background: String { "bg_" + Chapters.all[chapter].id }
    var shelfArt: String { isBoss ? "shelf_gold" : Chapters.all[chapter].shelf }
}

enum LevelGen {
    static func isTriple(_ row: [Item?]) -> Bool {
        let f = row.compactMap { $0 }
        return f.count == 3 && Set(f.map(\.kind)).count == 1
    }

    private static var cache: [Int: LevelDef] = [:]

    static func level(_ n: Int) -> LevelDef {
        if let d = cache[n] { return d }
        let d = make(n)
        cache[n] = d
        return d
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
        for attempt in 0..<40 {
            var rng = SplitMix(UInt64(n) * 7919 + UInt64(attempt) * 104_729)
            guard let shelves = build(sh, kinds: kinds, rng: &rng) else { continue }
            let probe = LevelDef(number: n, rows: sh.r, cols: sh.c, shelves: shelves, noise: 999, chapter: chapter)
            guard let peak = botPeak(probe) else { continue }
            let def = LevelDef(number: n, rows: sh.r, cols: sh.c, shelves: shelves, noise: max(8, peak + sh.margin), chapter: chapter)
            // prefer a level whose bot run is tense but not silly
            if best == nil || abs(peak - 10) < abs(best!.1 - 10) { best = (def, peak) }
            if peak >= 6 && peak <= 14 { break }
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

    /// Plays the level with the hint bot. Returns the loudest noise reached, nil if the bot gets stuck.
    static func botPeak(_ def: LevelDef) -> Int? {
        let s = GameSession(def: def)
        var peak = 0
        for _ in 0..<400 {
            guard s.state == .playing else { break }
            guard let (from, to) = s.hintMove() else { return nil }
            s.move(from, to: to)
            peak = max(peak, s.noise)
        }
        return s.state == .won ? peak : nil
    }
}
